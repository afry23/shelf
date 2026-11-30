# Plan M25: Web UI moves from shelf to an Elixir app

| | |
|---|---|
| **Milestone** | M25 – Elixir web app |
| **Status** | done (see the result in the roadmap) |
| **Date** | 2026-11-28 |
| **Roadmap** | [roadmap.md, M25](roadmap.md#m25--elixir-web-app) |

## 1. Context and Goal

Today `shelf serve` hosts an ASP.NET Minimal API (about 65 endpoints in `src/Shelf.Web/Api.cs`) and an embedded Svelte SPA (`src/Shelf.Web.Ui`). This milestone changes that.

**shelf no longer offers a web interface.** These are deleted:
- `serve` and everything that belongs to it: `Shelf.Web`, `Shelf.Web.Ui`, their tests, the Node toolchain in the build, and the docs.

**A new Phoenix LiveView app** in `web/` does everything the UI does today, plus:
- every function the CLI offers (import, scan, covers, model install, trash empty, citekeys, import-bib, doctor, notes export, …);
- reindex, also with embeddings, as **async jobs**: their progress is visible and they can be cancelled;
- **multi-edit** of selected works;
- a **page size** that can be set in the config and in the UI.

**Deployment:** one Docker image with shelf and the Elixir release. Each gets its own `config.toml` through a volume.

### Decisions

| Question | Decision |
|---|---|
| How the app talks to shelf | `shelf rpc`: a long-running process that speaks JSON-RPC over stdin/stdout, for interactive calls. Long jobs run as their own CLI process. |
| Where the app lives | in this repo, folder `web/` |
| UI technology | Phoenix LiveView; the readers (foliate-js, pdf.js) become JS hooks |
| BDD for the app | Gherkin feature files in `web/test/features`, run with Cabbage and PhoenixTest. Same tags (`@F-…`, `@M25`). Reqnroll stays for shelf-side features. |

## 2. Architecture

```
Phoenix app (web/)
 ├─ ShelfWeb.Rpc.Pool ── Port ──> shelf rpc --library /library
 │                                (interactive calls, N workers)
 ├─ ShelfWeb.Jobs     ── Port ──> shelf reindex --embeddings --json --progress ndjson
 │                                (one OS process per job, cancel = SIGTERM)
 └─ FileController    ── reads /library read-only, by the paths shelf returns
                         (files with HTTP ranges, covers, article assets)
```

**Rule:** every write goes through shelf. The app reads only files and covers, and only at paths that shelf names.

## 3. Slices

### S1 `m25-rpc`: `shelf rpc`

Write the Reqnroll features first: `tests/Shelf.Specs/Features/Rpc/*.feature`, tagged `@F-RPC-n @M25`.

- **New project `src/Shelf.Rpc`.** `RpcServer` reads NDJSON lines:
  - request: `{"id","method","params"}`
  - answer: `{"id","result"}` or `{"id","error":{"kind","message"}}`
  - It handles one request at a time and ends on stdin EOF or SIGTERM.
- **Error kinds:** the same as `Api.Problem` today (NotFound, Conflict, Failed, Invalid, Index).
- **Methods:** the mapping moves from `src/Shelf.Web/Api.cs` into Shelf.Rpc. The transport changes; the calls into `LibraryService` stay the same. Methods: `status`, `works.browse`, `works.get`, `works.patch`, `works.bulkEdit`, `search`, `annotations.*`, `files.resolve`, `files.progress`, `duplicates.*`, `tags.*`, `review.*`, `organize.*`, `undo`, `stats`, `doctor`, …
- **Code that moves along:**
  - `LibraryHandle.cs` (how `LibraryService` is built)
  - the DTOs in `ApiTypes.cs`
  - the source-generated context in `WebJson.cs`
- **Uploads:** `works.create` and `works.addFile` take a file path (the app's temp file) instead of a stream.
- **Command:** `src/Shelf.Cli/Commands/RpcCommand.cs`, registered in `ShelfApp.cs`.
- **Protocol doc:** `docs/rpc.md`. `status` returns `protocol: 1`.

### S2 `m25-jobs-cli`: progress and cancellation for long commands

- **New global option `--progress ndjson`.** It writes progress lines `{"phase","done","total"}` to stderr.
- **Embeddings:** the `EmbeddingProgress` callback already exists (`src/Shelf.Semantic/EmbeddingIndexer.cs`). `EmbeddingsRunner.cs` only gets a second output format.
- **Plain reindex:** `LibraryReindexer.Rebuild` (`src/Shelf.Index/LibraryReindexer.cs`) gets a progress callback and a `CancellationToken`. When cancelled, it:
  - rolls the transaction back, so the old index is kept;
  - exits with a non-zero code;
  - returns JSON with `interrupted: true`.
- **Also:** `scan`, `covers`, `import` and `model install` (download progress).
- **Cancellation:** through the existing `environment.Cancellation` (SIGTERM, `Program.cs`).

### S3 `m25-multi-edit`: bulk edit by ID

- `LibraryBulkEdit.Select` (`src/Shelf.Index/LibraryBulkEdit.cs`) accepts a list of IDs next to the queries.
- CLI: `shelf edit --id a --id b … [--apply]`.
- rpc: `works.bulkEdit {ids | queries, set, addTags, removeTags, apply}`.
- The rules that refuse fields are the same as today (`EditCommand.cs`). The change can be undone with `shelf undo`.

### S4 `m25-web-app`: Phoenix skeleton

- **Create the app:** `mix phx.new web --app shelf_web --no-ecto --no-mailer`.
- **`ShelfWeb.Rpc`:**
  - one GenServer per Port, pooled with NimblePool (`rpc.pool_size`);
  - requests are matched to answers by `id`, with a timeout;
  - a Port that crashes is restarted.
- **`ShelfWeb.Config`:** reads `config.toml` with the hex package `toml` in `config/runtime.exs`. The path is `$SHELF_WEB_CONFIG`, default `/config/shelf-web/config.toml`. Environment variables win over the file.

  ```toml
  [server]
  port = 4000
  bind = "0.0.0.0"
  token = "…"              # required when bind is not loopback
  secret_key_base = "…"

  [shelf]
  binary = "/app/shelf"
  library = "/library"

  [rpc]
  pool_size = 2
  timeout_ms = 30000

  [ui]
  page_size = 20
  page_sizes = [20, 40, 60, 80, 100]

  [jobs]
  history = 50
  ```
- **Auth:** a token, the same model as today. `?token=` or a login form sets a cookie; the token is compared in constant time.
- **`FileController`:**
  - serves files with HTTP ranges (206, 416) and an ETag;
  - serves covers with 304;
  - serves article assets;
  - takes paths only from rpc.

### S5 `m25-web-views`: views in LiveView

The sources for the port are in `src/Shelf.Web.Ui/src/views/` and `reader/`. There is one LiveView per view.

| View | Content |
|---|---|
| Library | grid and list views, facets, sort, paging. The page size comes from `[ui]`, and a selector in the UI can change it (kept in the address and in localStorage). **Checkbox multi-select and an "Edit selection" dialog** (S3). Saved searches, upload, add paper. |
| Search | full text, semantic or hybrid; work or passage level |
| Work | tabs, edit, tags, files, links, manage, enrich, convert |
| Reading list, Highlights, Tags, Review, Organize/Undo, Duplicates (identical and probable), Stats | the same features as today |
| Doctor (new) | integrity report |
| Tools (new) | import from a path on the server, scan, covers, model install, trash empty, citekeys, import-bib upload, notes export |
| Reader | foliate-js and pdfjs-dist as LiveView JS hooks (`assets/js/reader/`). Annotations and reading progress go through LiveView events to rpc. |

The keyboard shortcuts `/`, `j`, `k`, `Enter` and `Esc` become one global hook.

### S6 `m25-web-jobs`: async jobs

- **Processes:**
  - `ShelfWeb.Jobs.Supervisor` is a DynamicSupervisor.
  - `ShelfWeb.Jobs.Job` is a GenServer. It starts `shelf <cmd> --json --progress ndjson` as a Port, parses the progress on stderr and the result on stdout, and publishes progress through `Phoenix.PubSub`.
- **Job types:** reindex, reindex metadata-only, embeddings, scan, covers, import, model install.
- **Cancel:** SIGTERM to the Port's `os_pid`, then SIGKILL after a timeout.
- **Locks:** reindex, scan and import are exclusive. While one runs, rpc write calls get a clear error in the UI ("reindex running"). Embeddings may run alongside.
- **`JobsLive`:** one row per job with phase, progress bar, ETA, cancel button, and result or errors. The history is kept in memory (`jobs.history`). The header shows a badge for running jobs.

### S7 `m25-remove-web`: remove shelf's web parts

- **MCP over HTTP stays.**
  - `McpHttpHost.cs`, `AccessToken.cs`, `BindRules.cs` and `HostCheck.cs` move to a new `src/Shelf.Mcp.Http`.
  - Their tests move from `tests/Shelf.Web.Tests` to `tests/Shelf.Mcp.Http.Tests`.
  - `McpCommand.cs` points to the new project.
- **Config:**
  - `web.bind` and `web.token` become `mcp.bind`, `mcp.token` and `mcp.port`.
  - Any `web.*` key gives the warning "moved to the web app config" (`ShelfSettings.cs`).
  - `WebSettings.feature` becomes `McpSettings.feature`.
- **Delete:**
  - code: `src/Shelf.Web`, `src/Shelf.Web.Ui`, and `ServeCommand.cs` with its registration and its completion;
  - tests: `tests/Shelf.Web.Tests`, `tests/Shelf.Specs/Features/Web/**`, `WebSteps.cs`, `BrowserSteps.cs`;
  - Node: `.node-version`;
  - packages: Playwright, `Microsoft.AspNetCore.OpenApi` and `Microsoft.Extensions.FileProviders.Embedded` in `Directory.Packages.props`.
- **Clean up:**
  - the M4 section of `tests/e2e/native.sh`;
  - `measure.py --web` and the Node step in `perf.yml`;
  - the Node steps in `build.yml` and `release.yml`;
  - the entries in `shelf.slnx`.
- **Check:** is the AOT feature switch in `Shelf.Cli.csproj` still needed? ASP.NET Core stays, for MCP over HTTP only.

### S8 `m25-docker`: one image

**`Dockerfile`, multi-stage:**
1. **shelf:** `dotnet/sdk:10.0` builds the Native AOT binary, without Node.
2. **App:** `hexpm/elixir` (1.20, OTP 29, Debian) plus Node, only to run `npm ci` for the reader libraries. Then `mix assets.deploy && mix release`.
3. **Runtime:** `debian:trixie-slim` with `libfontconfig1`, `libstdc++6`, `openssl`, `libncurses6` and `ca-certificates`. It runs as user 10001.

**Runtime layout:**
- Binaries: `/app/shelf` and the release in `/app/web`.
- Volumes: `/library` and `/config`.
- `XDG_CONFIG_HOME=/config`, so shelf reads `/config/shelf/config.toml` (`ConfigPaths.cs`) and the app reads `/config/shelf-web/config.toml`.
- `EXPOSE 4000`. The entrypoint is `/app/web/bin/shelf_web start`.
- The one-time init stays the same: `docker run --entrypoint /app/shelf … init /library`.

**`compose.yaml`:**

```yaml
services:
  shelf:
    build: .
    ports: ["127.0.0.1:${SHELF_PORT:-4000}:4000"]
    environment:
      SHELF_WEB_TOKEN: ${SHELF_WEB_TOKEN:?}
      SECRET_KEY_BASE: ${SECRET_KEY_BASE:?}
    volumes:
      - ${SHELF_LIBRARY:-./library}:/library
      - ./config/shelf.toml:/config/shelf/config.toml:ro
      - ./config/shelf-web.toml:/config/shelf-web/config.toml:ro   # optional
```

**CI:**
- A new `web` job runs `mix format --check-formatted`, `mix compile --warnings-as-errors` and `mix test` (including the Cabbage features) against the shelf binary from the build job.
- An image smoke test runs `docker build`, then `curl /healthz`.

### S9 `m25-docs`

- **PRD:** F-WEB-1..9 are replaced by `F-APP-*` (the web app, including the page size), `F-RPC-*`, `F-JOB-*` and `F-BLK-3` (multi-edit by ID).
- **ADR:** new `0023-web-ui-as-elixir-app.md`. ADRs 0007, 0009, 0015, 0016 and 0017 are marked superseded.
- **Roadmap:** M25.
- **README:** the serve and config sections.
- **How-tos:** new `docs/howto-docker.md`. Update the how-tos that mention serve.
- **CLAUDE.md:** a BDD rule for the Elixir app: Gherkin in `web/test/features`, Cabbage, the same tags, and `mix test` must be green.

## 4. Roadmap

Order: build first, delete last, so there is never a time without a UI.

```mermaid
flowchart LR
    S1[S1 rpc] --> S4[S4 app skeleton]
    S2[S2 progress/cancel] --> S6[S6 jobs]
    S3[S3 multi-edit] --> S5[S5 views]
    S4 --> S5
    S4 --> S6
    S5 --> S7[S7 remove web]
    S6 --> S7
    S7 --> S8[S8 docker]
    S8 --> S9[S9 docs + close]
```

| Phase | Slices | Result | Exit criteria |
|---|---|---|---|
| **A – shelf foundation** | S1, S2, S3 (in parallel) | `shelf rpc`; jobs that report progress and can be cancelled; bulk edit by ID | Reqnroll features for F-RPC, F-JOB, F-BLK-3 green; `native.sh` has an rpc section |
| **B – app skeleton** | S4 | Phoenix app with an rpc pool, config.toml, auth and file serving | Cabbage features for config, auth and ranges green |
| **C – parity** | S5 | every view of the Svelte UI in LiveView, plus Doctor, Tools and multi-edit | every UI feature of `Features/Web/Ui*` has a counterpart in `web/test/features` and is green |
| **D – jobs** | S6 | jobs page with progress and cancel | the job features green, including cancel and resume of embeddings |
| **E – cleanup** | S7 | shelf without `serve`, Shelf.Web or Node | full BDD suite green; `grep -ri "Shelf.Web\|serve" src tests .github` finds only MCP HTTP |
| **F – deployment** | S8, S9 | one image, compose, docs | `docker compose up` passes the smoke test; docs and ADR merged |

## 5. Verification

1. `dotnet test` runs every Reqnroll scenario, and all are green. `tests/e2e/native.sh` runs against the AOT binary and includes `echo '{"id":1,"method":"status"}' | shelf rpc`.
2. `cd web && mix test` runs the Cabbage features and the unit tests, and all are green.
3. `docker compose up --build` with a test library and both config files:
   - **Page size:** browse with page size 40 from the config, then change it in the UI.
   - **Reader:** EPUB and PDF, with range requests.
   - **Multi-edit:** select 3 works and change a field. `shelf undo` reverts the change.
   - **Embeddings job:** start it, watch the progress, cancel it. The result shows `remaining > 0`, and a new start resumes the run.
   - **Reindex job:** cancel it. The old index is intact.

## 6. Risks and Open Points

- **Size of the port:** the reader (`Work.svelte` alone is 1722 lines, plus foliate-js and pdf.js) is the biggest part. S5 can be split into smaller slices if needed.
- **rpc works one request at a time:** a slow call (semantic search) blocks one worker. The pool size is the lever; measure it in phase C.
- **SQLite during a reindex:** writes are refused while it runs (S6 locks). Check what reads see while the rebuild transaction is open.
- **Breaking change:** `web.*` moves out of the shelf config. The release notes need a migration note.
- **Image:** `linux-x64` only (PDFium and ONNX natives). `linux-arm64` is not supported (roadmap M0).
