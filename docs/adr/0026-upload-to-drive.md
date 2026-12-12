# ADR 0026: Upload to Drive goes through rclone, from the web app

| | |
|---|---|
| **Status** | Accepted (M30) |
| **Date** | 2026-12 |
| **Scope** | PRD chapter 8 (F-APP-27) |

## Context

A person wants to copy a file of a work into a folder of Google Drive from its page. shelf already fetches from cloud folders with the person's own `rclone` (F-IMP-8).

## Decision

- The web app runs `rclone copyto` with a list of arguments (no shell) to a remote folder that is named in its settings (`drive.remote`). The Google Drive API was rejected: it needs an OAuth client of its own, token storage and more dependencies, and it serves one provider only.
- It is in the web app only, like Send to Kindle ([ADR 0025](0025-send-to-kindle.md)). shelf says where the file is (`files.resolve`). There is no CLI command, rpc method or MCP tool.
- The file keeps its path inside the library. Two works cannot overwrite each other, and a second upload replaces the same file.
- The image installs the `rclone` package of Debian (MIT, [ADR 0001](0001-dependency-licenses-and-maintenance.md)); it also makes `shelf import --from rclone:` work in the container.

## Consequences

- The app holds no cloud credentials; they stay in the config of rclone, which rclone must be able to write (renewed tokens).
- A file that is moved in the library (organize) goes to a new place on the next upload; the old copy stays on the remote.
- The image grows by the size of rclone, and its version follows Debian.
