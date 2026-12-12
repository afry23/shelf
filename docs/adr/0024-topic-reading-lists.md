# ADR 0024: Topic reading lists are a file of the library, not a field of a work

| | |
|---|---|
| **Status** | Accepted (M27) |
| **Date** | 2026-12 |
| **Scope** | PRD 6.11 (F-LST-*) |

## Context

The reading list (F-RLS) is a field of a work (`readingList` in `book.json`). Topic lists need more: a manual order, a name that can change, and a list that exists before it has a work.

## Decision

The topic lists are in `.shelf/lists.json`: `{"schema": 1, "lists": [{"id", "name", "works": [work IDs]}]}`. The file is the source of truth, written atomically, like `searches.json`. The index is not changed; titles and reading status are read from it by ID. The general reading list stays as it is.

## Consequences

- Reordering and renaming change one file, not many sidecars.
- A list is not part of the folder of a work: it must be in the backup (`docs/howto-backup.md`), and a work copied into another library is on no list there.
- A work ID that names no work is kept and not shown, so that a restore from the trash brings the entry back. `merge` replaces the ID of the merged work.
- As with saved searches, two processes that change the file at the same moment can lose one of the changes. Changes are made by one person, one at a time.
- No `shelf undo`, and no search filter `list:` for now.
