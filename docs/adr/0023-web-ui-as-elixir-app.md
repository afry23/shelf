# ADR 0023: The web interface is a Phoenix LiveView app that talks to `shelf rpc`

| | |
|---|---|
| **Status** | Accepted: decided by the project owner for M25; implemented in slices S1 to S9 (see `docs/plan-m25-elixir-web.md`) |
| **Date** | 2026-11 |
| **Scope** | PRD 7.3 (rpc interface), chapter 8 (web app, F-APP-*), F-RPC-*, F-JOB-*, F-BLK-3, 9.2 (one image), 10.2, Q1 |
| **Supersedes** | [ADR 0007](0007-web-backend-aot.md), [0009](0009-frontend-toolchain-licenses-and-maintenance.md), [0015](0015-ui-tests-with-playwright.md), [0016](0016-reader-libraries.md) (the part about the Svelte bundle), [0017](0017-m4-web-measurements.md) |

## Context

shelf served its web interface itself: ASP.NET Core Minimal APIs inside the Native AOT binary, a Svelte single-page application embedded in it, a REST API in between (ADR 0007). That tied three things together that change at different speeds: the C# domain code, the JSON API with its DTOs and OpenAPI document, and a TypeScript application with its own toolchain (Node.js, Vite, Playwright; ADRs 0009 and 0015). A new view meant a new endpoint, a new DTO, a new TypeScript type and a browser scenario. Long runs (reindex, embeddings) had no place in the web interface at all, because a request is the wrong shape for a job that takes minutes and can be stopped. The page size and the other settings of the interface lived in shelf's config, though they are no concern of the command line.

## Decision

1. **The interface is a separate program in `web/`: Elixir, Phoenix 1.8 and LiveView 1.2.** One LiveView per view; the state of a page is in the address; the browser gets server-rendered HTML and a small amount of JavaScript.
2. **The app reads and writes the library only through shelf.** Interactive calls go through `shelf rpc`: one long-running process per worker of a pool, NDJSON on standard input and output, one request at a time, a protocol version in `status` (PRD 7.3, `docs/rpc.md`). Long runs (reindex, embeddings, scan, covers, import, model install) are processes of their own with `--progress ndjson` on standard error; the app starts them as jobs, shows the progress, can stop them (SIGTERM, then SIGKILL) and locks the writes while a reindex, a scan or an import runs.
3. **The app has its own config file** (`/config/shelf-web/config.toml`, environment variables win): port, bind, token, page size, pool size, timeouts. shelf keeps its own (`/config/shelf/config.toml`). The keys `web.*` of shelf are gone; they warn that they moved. MCP over HTTP keeps `mcp.port`, `mcp.bind` and `mcp.token`.
4. **shelf loses its web parts:** `shelf serve`, `Shelf.Web`, the Svelte UI, the REST API and OpenAPI, the Node.js build step. MCP over Streamable HTTP stays in a small project, `Shelf.Mcp.Http`.
5. **The readers (foliate-js, pdf.js) become a JS hook** (`web/assets/js/reader`), loaded as a script of its own when a book is opened. The notes panel, the progress, the bookmarks and the quotes are LiveView; the hook reports what a person does and draws what the server keeps.
6. **Tests:** the features of shelf stay Reqnroll (`tests/Shelf.Specs`); the features of the app are Gherkin files in `web/test/features`, run with Cabbage, PhoenixTest and `Phoenix.LiveViewTest`, with tags `@F-APP-n` and `@M25`. A fake `shelf rpc` (`web/test/support/fake_shelf.exs`) answers from a fixtures file so that what the app sends and does is checked without a library; scenarios tagged `@real_shelf` run against the real binary (CI sets `SHELF_BINARY`). The script of the reader is checked in a headless browser against a real library, not in the suite.
7. **One container image** holds shelf and the release of the app (PRD F-APP-22, `docs/howto-docker.md`).

## Options that were not taken

- **Keep Svelte, add rpc and jobs to the REST API.** Keeps the TypeScript toolchain and the DTO layer; long runs would still need a second mechanism.
- **ASP.NET Core with Blazor or htmx.** One language, but the interface stays inside the AOT binary and its release cycle; jobs and supervision are the strength of the BEAM, not of the AOT runtime.
- **Phoenix talking to the index database directly.** Fastest to read, but the app would copy the rules of the library (journal, sidecars, grouping) and break them. Everything goes through shelf so that the CLI, MCP and the app have one set of rules.

## Consequences

- Adding a function is a method in `Shelf.Rpc` with a feature in `tests/Shelf.Specs/Features/Rpc` and a LiveView with a feature in `web/test/features`; there is no DTO layer, no OpenAPI and no TypeScript.
- The app needs Erlang/OTP and Elixir to build; the image carries Node.js only for `npm ci` of the reader libraries.
- The browser scenarios (Playwright, 85 features) are gone. What they covered is covered by rpc features (the rules), Cabbage features (the pages) and the headless checks of the reader. The loss is the check of the real script in every build; a regression of the reader shows in a manual run.
- The Elixir dependency `earmark` has a published advisory about unescaped attribute values (EEF-CVE-2026-48591). Its output goes through the Markdown scrubber of `html_sanitize_ex`, and a test shows that a script in an article does not come through. Update `earmark` when a fixed version is out.
- A page closed within 30 seconds of the last save posts its last place in a request that survives the page (F-APP-18).
- The idle memory of the web side is the memory of the BEAM and of the pool of `shelf rpc` processes (each loads the index lazily); `rpc.pool_size` is the lever.
