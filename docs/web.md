# The web app

The web interface of shelf is a separate program: a Phoenix LiveView app in `web/` (decision: [ADR 0023](adr/0023-web-ui-as-elixir-app.md), requirements: PRD chapter 8, `F-APP-*`). It has no database of its own. Everything it shows and changes goes through shelf: `shelf rpc` for the interactive calls ([rpc.md](rpc.md)), and processes of shelf for the long runs (jobs). The CLI, the MCP server and the app therefore follow the same rules, and `shelf undo` takes back what the app did.

The easiest way to run it is the container image ([howto-docker.md](howto-docker.md)). This page is for running it from the sources and for the settings.

## Run it from the sources

You need Erlang/OTP 29, Elixir 1.20 and Node.js (for `npm ci` of the reader libraries and for `mix test`), and a `shelf` binary.

```sh
cd web
mix setup                                   # deps, tailwind and esbuild, npm ci, the data of pdf.js, assets
SHELF_BINARY=/path/to/shelf SHELF_LIBRARY=/path/to/library mix phx.server
```

The app listens on `http://127.0.0.1:4000`. In development the assets are rebuilt when a file changes. `mix assets.deploy` builds the minified assets and `mix release` builds the release that the image runs.

## Settings

The app reads `config.toml` from `/config/shelf-web/config.toml`, or from the file named by `SHELF_WEB_CONFIG` (it must exist then). Every key has an environment variable, and the variable wins over the file. A wrong value stops the start and every problem is named with its key.

| Key | Environment | Default | Meaning |
|---|---|---|---|
| `server.port` | `SHELF_WEB_PORT`, `PORT` | `4000` | Port |
| `server.bind` | `SHELF_WEB_BIND` | `127.0.0.1` | Address; anything that is not loopback needs a token |
| `server.token` | `SHELF_WEB_TOKEN` | none | Access token |
| `server.public_url` | `SHELF_WEB_PUBLIC_URL` | none | The address of the site behind a proxy, e.g. `http://shelf.home.lindien.de` ([howto-docker.md](howto-docker.md)) |
| `server.secret_key_base` | `SECRET_KEY_BASE` | none | Signs the session cookie; required in a release (`openssl rand -base64 48`) |
| `shelf.binary` | `SHELF_BINARY` | `/app/shelf` | The shelf executable |
| `shelf.library` | `SHELF_LIBRARY` | `/library` | The library folder |
| `rpc.pool_size` | `SHELF_WEB_POOL_SIZE` | `2` | `shelf rpc` processes; each answers one request at a time |
| `rpc.timeout_ms` | `SHELF_WEB_RPC_TIMEOUT_MS` | `30000` | Time for one call; a process that does not answer is killed |
| `ui.page_size` | `SHELF_WEB_PAGE_SIZE` | `20` | Works per page in the library (1 to 100); the choice in the address and then the browser's choice win |
| `ui.page_sizes` | – | `[20, 40, 60, 80, 100]` | The sizes that the page offers |
| `jobs.history` | `SHELF_WEB_JOBS_HISTORY` | `50` | Finished jobs that are kept in memory |
| `kindle.address` | `SHELF_WEB_KINDLE_ADDRESS` | none | The address of the Kindle, `…@kindle.com` ([Send to Kindle](#send-to-kindle)) |
| `kindle.from` | `SHELF_WEB_KINDLE_FROM` | none | The sender; Amazon must know it |
| `kindle.smtp_host` | `SHELF_WEB_SMTP_HOST` | none | SMTP server |
| `kindle.smtp_port` | `SHELF_WEB_SMTP_PORT` | `587` | Port of the SMTP server |
| `kindle.smtp_security` | `SHELF_WEB_SMTP_SECURITY` | `starttls` | `starttls`, `tls` (from the start, mostly port 465) or `none` (local server only: the password crosses in clear text) |
| `kindle.smtp_username` | `SHELF_WEB_SMTP_USERNAME` | none | Login, together with the password |
| `kindle.smtp_password` | `SHELF_WEB_SMTP_PASSWORD` | none | Password, often an app password of the mail provider |
| `drive.remote` | `SHELF_WEB_DRIVE_REMOTE` | none | rclone folder for [Upload to Drive](#upload-to-drive), e.g. `gdrive:Books` |

shelf has its own `config.toml` (`~/.config/shelf/config.toml`, in the image `/config/shelf/config.toml`); the settings of the library, such as the organize pattern or `reader.preferred_format`, stay there. The keys `web.*` of earlier versions of shelf are gone; shelf warns when it finds one.

## Send to Kindle

With the `kindle.*` keys set, the page of a work has the button "Send to Kindle" (the EPUB, else the PDF), and the tab Files one for each EPUB and PDF. Without them there is no button. `address`, `from` and `smtp_host` go together.

```toml
[kindle]
address = "name_1234@kindle.com"
from = "me@example.org"
smtp_host = "smtp.example.org"
smtp_port = 587
smtp_username = "me@example.org"
# better from the environment: SHELF_WEB_SMTP_PASSWORD
smtp_password = "app password"
```

At Amazon, under "Manage Your Content and Devices" → "Preferences" → "Personal Document Settings": find the address of the Kindle, and add `from` to the "Approved Personal Document E-mail List". Otherwise Amazon drops the message.

A file may have 50 MB at most; many mail providers allow less (often 25 MB), and their answer is shown. That the mail server took the message does not mean that Amazon took the document: Amazon reports a problem by e-mail.

## Upload to Drive

With `drive.remote` set, the page of a work has the button "Upload to Drive" (the EPUB, else the PDF, else the first book file), and the tab Files one for every file. The app copies the file with `rclone copyto` to `<remote>/<path inside the library>`; a second upload replaces it. Of a Markdown article only the `.md` file goes, without its images.

```toml
[drive]
remote = "gdrive:Books"
```

Setup:

1. Install [rclone](https://rclone.org) where the app runs (the image has it) and make a Google Drive remote with `rclone config`. The scope `drive.file` is enough: rclone then sees only what it uploaded itself.
2. Check it: `rclone lsd gdrive:`.
3. In a container, copy the `rclone.conf` (`rclone config file` shows where it is) into a folder of its own and mount it as `/config/rclone`. The folder and the file must be writable for UID 10001, because rclone stores renewed tokens there. On a machine without a browser, make the remote on another one (`rclone authorize`).

The app holds no cloud credentials. An encrypted rclone config needs `RCLONE_CONFIG_PASS` in the environment of the app. Any other rclone remote (Dropbox, OneDrive, …) works the same way.

## Access

Without a token the app binds to loopback only. With a token, send `?token=…` once (it sets a session cookie, kept as a digest), send `Authorization: Bearer …`, or use the login form. The token is compared in constant time. Put a TLS reverse proxy in front for anything beyond a trusted LAN; the app speaks plain HTTP.

## What it does

- **Library, Search, a book:** the views of the old interface, with the state in the address. The tags are a folder tree beside the library (F-APP-23); the open folders are kept by the browser. Several books can be ticked and changed together with a preview.
- **Dashboard:** the library as charts (formats, years, authors, tags, languages, publishers, reading status, types). A bar filters the whole page, the works are listed below, and the filters are in the address (F-APP-26).
- **Reader:** EPUB (foliate-js), PDF (pdf.js) and articles (Markdown). The notes panel, the highlights, the bookmarks and the quotes are kept through shelf. The toolbar uses icon buttons (Heroicons, each with an accessible name and tooltip); the reader switches to full screen with the button at the right end of the toolbar (Esc leaves it). In an EPUB, Space, the arrow keys and the mouse wheel turn the pages, one page per gesture of the wheel (F-RDR-8). The text of an article has lines of about 100 characters; its tables, code and images use the whole width beside the notes.
- **Review tab (F-APP-28):** the page of a work has the tab "Review": a Markdown field with a preview, saved with `reviews.save` as the file `review.md` of the work. An empty text removes it.
- **Review, Duplicates, Organize, Tags, Reading list, Highlights, Dashboard, Doctor.** The page "Reading list" also has the topic lists (F-APP-24).
- **Tools and Jobs:** reindex, scan, covers, embeddings, import and the install of the model run as jobs with progress and a stop button; reindex, scan and import lock the writes while they run. The trash, the cite keys, a BibTeX file and the download of all notes are on the Tools page.
- **Keys:** `/` goes to the search field, `j` and `k` move through the books, `Enter` opens, `Escape` leaves.

## Differences to the old interface

- The tab of a book is `?tab=…` in the address, not `#…`.
- The page size does not follow the number of columns of the grid.
- Selecting several books, the Doctor page, the Tools page and the Jobs page are new.
- There is no REST API and no OpenAPI document. The interface for programs is `shelf rpc` and MCP.

## Tests

The features of the app are Gherkin files in `web/test/features`, run with Cabbage:

```sh
cd web
mix test                                    # the scenarios, with a fake `shelf rpc`
SHELF_BINARY=/path/to/shelf mix test        # also the scenarios tagged @real_shelf
mix format --check-formatted && mix compile --warnings-as-errors
```

Tags are the requirement and the milestone, for example `@F-APP-7 @M25`. Every scenario starts with a `Given`, because the Gherkin parser of Cabbage drops a first `When`; Cabbage also ignores `Background`, so a background is repeated in each scenario; a line that begins with `#` inside a doc string is read as a comment. The fake (`web/test/support/fake_shelf.exs`) answers from a fixtures file and keeps works and annotations in memory; it is also the program of the jobs in the tests. The script of the reader is not part of the suite: it is checked in a headless browser against a real library. The exception is its rules for turning pages (`assets/js/reader/turning.mjs`), which `reader-turning.feature` runs in Node.js; `mix test` therefore needs `node` in the `PATH`.
