# `shelf rpc`: the protocol

`shelf rpc` is the library as a long-running process. The web app (`web/`, milestone M25) starts it once and sends it requests over standard input and output. It is not a public API: the version of the app and the version of shelf are released together. The protocol has a version anyway, so that a mismatch is seen at the start and not as a strange error later.

```
shelf rpc --library /library
```

## Framing

- One JSON object per line (NDJSON), UTF-8, `\n` at the end. A line break inside a text is escaped (`\n`), so a line is always one message.
- Standard output carries the answers and nothing else. Messages and log lines go to standard error.
- Empty lines are ignored.
- The server handles **one request at a time**, in the order they arrive, and answers each before it reads the next. A client that wants to work in parallel starts more processes (the app has a pool).
- The server ends with the exit code 0 when its input ends (EOF) or when it receives SIGTERM or SIGINT.

## Request and answer

```json
{"id": 1, "method": "works.get", "params": {"id": "01J9Z3K0000000000000000001"}}
```

| Field | Meaning |
|---|---|
| `id` | A number or a text. The answer carries it back. |
| `method` | The name of the method. |
| `params` | An object; it can be left out when a method needs nothing. |

The answer is one of:

```json
{"id": 1, "result": { ... }}
{"id": 1, "error": {"kind": "NotFound", "message": "no work matches 'x'"}}
```

A request that cannot be read at all (no JSON, no `method`) is answered with `"id": null` when its id is unknown.

### Error kinds

These are the kinds of `LibraryException` and of the index, the same that the web API answered with a status code before:

| Kind | Meaning | Was HTTP |
|---|---|---|
| `Invalid` | The request cannot be met as it is: a bad parameter, an unknown method. | 400 |
| `NotFound` | The work, the file or the text asked for does not exist. | 404 |
| `Conflict` | It exists, but not in the state the request needs. | 409 |
| `Failed` | An outside source (a catalog, the converter) failed, or something unexpected broke. | 502 |
| `Index` | The index cannot be read or written. | 500 |

## Methods

The calls go into `LibraryService`, so a rule of the CLI is a rule of rpc. Results are the same objects as the API had (camelCase). A number that comes as text (`"limit": "20"`) is accepted where a client reads it from an address.

**Rule for the app:** every write goes through rpc. The app reads only files and covers, and only at the paths that `files.*` names.

| Method | Parameters | Result |
|---|---|---|
| `status` | | `protocol`, `version`, `works`, `files` |
| `works.browse` | `q`, `sort`, `order`, `offset`, `limit`, `facetSort` | `total`, `offset`, `limit`, `items`, `facets` |
| `works.get` | `id` | the work with files, tags and table of contents |
| `works.patch` | `id`, `patch` (a merge patch) | the work |
| `works.setTags` | `id`, `tags` | `id`, `tags`, `added`, `removed` |
| `works.bulkEdit` | `ids` and/or `queries`, `set`, `addTags`, `removeTags`, `apply` | `applied`, `matched`, `changed`, `works` |
| `works.create` | `path` or `url` (not both), `title`, `authors`, `year`, `kind` | `work`, `file`, `folder`; with `url`: `work`, `url`, `folder` (F-GRP-11) |
| `works.addFile` | `id`, `path`, `replace`, `carryNotes`, `role` | `work`, `file`, `replaced` |
| `works.fetch` | `paper` (DOI or arXiv ID) | the work that was made |
| `works.delete` | `id` | `work`, `trashed`, `files`, `workRemoved` |
| `works.merge` | `id`, `from` | `id`, `merged`, `movedFiles` |
| `works.links`, `works.link`, `works.unlink` | `id`, `other`, `note`, `otherNote`; or `id`, `url`, `note` for a web link | the links and web links of the work |
| `works.similar`, `works.tagSuggestions` | `id`, `limit` | the works or tags most like it |
| `works.citeKeySuggest` | `id` | a suggestion |
| `works.references`, `works.referencesFetch` | `id`, `apply` | the references |
| `works.enrich`, `works.enrichApply` | `id`, `source`, `overwrite`, `pick`, `cover` | the preview, or what was written |
| `works.convert` | `id`, `file`, `replace` | the outcome |
| `works.export`, `works.citation` | `id`, `format` | `fileName`, `content` (and `format`, `works`, `skipped` for a citation) |
| `readingList.list`, `readingList.add`, `readingList.remove` | `id` | the list, or the work |
| `lists.list` | | `total`, `lists` (`id`, `name`, `total`, `read`) |
| `lists.get` | `list` (ID or name) | the list with its `works` in order |
| `lists.create`, `lists.rename`, `lists.delete` | `name`; `list`, `name`; `list` | the list with its progress |
| `lists.add`, `lists.remove` | `list`, `ids` | the list with its progress and `changed` |
| `lists.move` | `list`, `id`, `position` (from 1) | the list with its `works` |
| `reviews.get`, `reviews.save` | `id` (a work ID); `content` | `content`, `updatedAt` (the file `review.md` of the work; an empty text removes it, F-REV-2) |
| `files.resolve` | `id` (a file ID) | `path`, `name`, `format`, `contentType`, `size`, `lastWriteUtc` |
| `files.resolveAsset` | `id`, `name` | the same, for an image of an article |
| `files.cover` | `id` (a work ID) | the same, for the cover |
| `files.progress` | `id`, `locator` | `locator`, `updatedAt` |
| `files.move`, `files.split`, `files.delete`, `files.quote` | `id`, … | the outcome |
| `annotations.list` | `work` or `file` | the annotations |
| `annotations.add` | `file`, `kind`, `locator`, `quote`, `color`, `note`, `rects` | the annotation, with `created` |
| `annotations.update`, `annotations.delete` | `file`, `annotation`, `patch` | the annotation, or `{}` |
| `annotations.export`, `annotations.resurface` | `format`, `q`; `count`, `date` | files with `content`; highlights |
| `citations.export` | `format`, `query` | `fileName`, `content`, `works`, `skipped` |
| `duplicates.list`, `.keep`, `.trash`, `.ignore`, `.probable`, `.ignoreProbable` | `fileId`; `a`, `b` | the groups, or the outcome |
| `tags.list`, `tags.rename`, `tags.merge`, `tags.delete` | `from`, `to`, `into`, `tag` | the tree with the number of untagged works, or the count |
| `savedSearches.list`, `.save`, `.remove` | `name`, `query` | the searches |
| `review.list`, `review.accept`, `review.dismiss` | `id`, `into` | the queue, or the outcome |
| `organize.preview`, `organize.apply` | `pattern` | the moves |
| `undo` | | what was reverted |
| `trash.list` | | `runs` (`id`, `label`, `at`, `files`, `bytes`, `restorable`), newest first, `files`, `bytes` |
| `trash.restore` | `id` (of a run) | what was reverted, like `undo`; `NotFound` if the run is not in the trash or cannot be restored |
| `search` | `q`, `mode` (`fulltext`, `semantic`, `hybrid`), `level`, `scope`, `limit` | `total`, `results` |
| `stats`, `doctor` | | the counts, the integrity report |
| `stats.overview` | `q` (filters only, as `works.browse`) | the works of the selection counted: `total`, `files`, `bytes`; `formats`, `years`, `authors`, `publishers`, `languages`, `statuses`, `types`, `tags` as `{value, count}`, none cut off; `without` `{tags, year, author, language, publisher}` (F-STA-4) |

### Files and uploads

The app never gets file contents through rpc. `files.resolve` answers where a file is, and the app serves it itself (with HTTP ranges and an ETag). A path comes only from rpc, never from the browser.

An upload is the other direction: the app saves it in a temp file and passes its **absolute path** to `works.create` or `works.addFile`. shelf copies the file into the library; the app deletes its temp file.

## Version

`status` returns `protocol: 1`. A change that a client would notice (a field that goes, a meaning that changes) raises it; a new method or a new field does not.
