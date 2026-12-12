# ADR 0025: Send to Kindle goes by e-mail, from the web app

| | |
|---|---|
| **Status** | Accepted (M28) |
| **Date** | 2026-12 |
| **Scope** | PRD chapter 8 (F-APP-25) |

## Context

A person wants to get a book of the library onto a Kindle with one click. Amazon has no programming interface for "Send to Kindle". The ways are the upload page in the browser, USB, and an e-mail from an approved sender to the address of the device (`…@kindle.com`).

## Decision

- The web app sends the file by e-mail over an SMTP server that is named in its settings (`[kindle]` in the app's `config.toml`). A download followed by a manual upload was rejected: two steps for every book.
- It is in the web app only. shelf says where the file is (`files.resolve`), the app reads and sends it, like the other files it serves. There is no CLI command, rpc method or MCP tool; a later one would move the sending into shelf.
- EPUB and PDF only. Amazon refuses MOBI and AZW3; articles (Markdown) would need a conversion first.
- [Swoosh](https://github.com/swoosh/swoosh) builds the message and [gen_smtp](https://github.com/gen-smtp/gen_smtp) talks SMTP. The certificate of the server is checked against the CA store of the system, for STARTTLS and for TLS.

## Licenses (policy of [ADR 0001](0001-dependency-licenses-and-maintenance.md))

| Package | Version | License | Last release |
|---|---|---|---|
| swoosh | 1.31.1 | MIT | 2026-12-11 |
| gen_smtp | 1.3.0 | BSD-2-Clause | 2025-05-30 (maintenance flag: none in 12 months) |
| ranch (of gen_smtp) | 2.5.0 | ISC | – |
| idna (of swoosh) | 8.0.0 | MIT | – |

All are compatible with GPL-3.0-or-later. `mix hex.audit` reports no advisory for them.

## Consequences

- shelf sends the file of a book to a server outside only when a person clicks the button (PRD 9.4).
- The SMTP password is in the settings of the app (file or environment); it is in no message and no log.
- The app does not learn whether Amazon takes the document: Amazon reports that by e-mail. It keeps no history, as it has no database.
