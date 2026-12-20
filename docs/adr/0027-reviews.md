# ADR 0027: Reviews as a notes file

| | |
|---|---|
| **Status** | Accepted (M31) |
| **Date** | 2026-12 |
| **Scope** | PRD F-REV-1 to F-REV-4, F-APP-28, F-NOTEF-1 |
| **Inputs** | [ADR 0018](0018-annotations.md), [ADR 0021](0021-notes-files.md) |

## Context

A person wants to write a review of a work as a Markdown file. shelf has Markdown notes in `annotations.json` (quotes and notes at a place) and notes files (PDF, TXT) with the role `notes`.

## Decision

- The review is a notes file: `review.md` in the work folder, role `notes`. `.md` joins `.pdf` and `.txt` as an accepted notes file. No new store; organize, merge, split, move, trash, undo and `reindex` already carry it.
- At most one review per work. Writing goes through rpc (`reviews.get`, `reviews.save`) and `shelf notes review`; a replaced file goes to the trash, so `shelf undo` works.
- The CLI name is `shelf notes review`, because `shelf review` is the review queue (F-IMP-7).
- The web app edits it in a tab with a preview; the preview uses the scrubber of ADR 0023.
- A front matter is not searched. The star rating stays the field `rating` of the work; the two are not synced.

## Consequences

- A `.md` notes file of a person's own is a review only if it is named `review.md`; others are plain notes files.
- Rejected: a field in `book.json` (long text in the sidecar) and a section in `annotations.json` (its schema is for quotes).
