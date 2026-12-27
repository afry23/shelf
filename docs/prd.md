# Product Requirements Document: E-Book Manager

| | |
|---|---|
| **Working title** | `shelf` |
| **Status** | v1.0 |
| **Date** | 2026-10-12 |
| **Author** | Afry |
| **Platforms** | macOS (arm64), Linux (x64) |
| **Technology** | C# / .NET 10 |

---

## 1. Summary

`shelf` is a fast, lean e-book manager for a single library that is sorted in a human-readable way on the file system. It offers:

- Tags
- Fast full-text search
- Semantic search
- Duplicate detection
- Automatic organization by a fixed pattern

It is operated via a CLI, an MCP server for AI assistants, and an optional web interface with an integrated PDF and EPUB reader.

Multiple formats of the same book (e.g. EPUB and PDF) are managed as **one work**.

## 2. Problem

Calibre is too slow and too extensive for this use case:

- Conversion, device sync, news download, and plugins are not needed.
- The library is coupled to Calibre's own database.
- Semantic search and MCP access are missing.

Existing alternatives were evaluated and rejected. Reasons include unreadable hash-based folder structures, missing tags or missing duplicate detection, and many are pure readers without management features.

## 3. Goals and Non-Goals

### 3.1 Goals

| ID | Goal |
|---|---|
| G1 | All e-books live in **one** root folder, sorted in a readable way, with no dependency on the tool. |
| G2 | Multiple formats of a book are managed as one work. |
| G3 | Search over metadata and full text responds in < 100 ms with 10,000 works. |
| G4 | Semantic search runs entirely locally and offline, in German and English. |
| G5 | Duplicates are reliably detected and safely cleaned up. |
| G6 | Three equal access paths: CLI, MCP server, web UI. |
| G7 | One single-file binary per platform, without external services. |

### 3.2 Non-Goals

- Format conversion in shelf itself (EPUB ↔ PDF ↔ MOBI). The one exception is PDF → EPUB by an external tool the user installed (6.16); shelf brings no converter
- Plugin system
- Sync with e-readers (Kindle, Kobo, etc.)
- DRM removal
- Multi-user operation with permission management
- Cloud hosting or SaaS
- Reader functions beyond reading and annotating (highlights, notes), e.g. dictionary lookup or text-to-speech
- Sync of a library across multiple machines
- OCR for scanned or handwritten PDFs without a text layer (metadata only; a notes file without a text layer is kept but not searched, F-NOTEF-3)

## 4. Target Audience

**Primary:** a technically savvy individual user with a technical-book library (software, architecture, cloud). The collection comprises thousands of books, often in multiple formats, and is partly in German, partly in English. Work is done mostly in the terminal and with AI assistants.

## 5. Core Use Cases

| ID | As a user, I want to … |
|---|---|
| UC1 | … import an unsorted download folder so that the books are recognized, grouped, and filed. |
| UC2 | … find a book by title, author, tag, or content via the CLI in a fraction of a second. |
| UC3 | … search semantically, e.g. "books about event sourcing in distributed systems". |
| UC4 | … tag books, individually and in bulk. |
| UC5 | … find duplicates and clean them up with a preview. |
| UC6 | … let my AI assistant ask for suitable books or passages via MCP. |
| UC7 | … search and browse in the browser and read a PDF or EPUB directly. |
| UC8 | … re-sort the entire library by pattern, with preview and undo. |

## 6. Functional Requirements

Priority according to MoSCoW: **M** = Must, **S** = Should, **C** = Could.

### 6.1 Library and Data Model

| ID | Requirement | Prio |
|---|---|---|
| F-LIB-1 | One library = one root folder. Multiple libraries are possible via configuration. | M |
| F-LIB-2 | Supported formats: EPUB, PDF. | M |
| F-LIB-3 | Further formats (MOBI, AZW3, CBZ, TXT) are tracked as files but not indexed by content. Markdown is indexed as the text of an article (F-ART-7); a Markdown file outside a work is no book and is not taken in by `import` (without `--article`) or `scan`. A TXT or Markdown file attached as a notes file is indexed (F-NOTEF-3, F-REV-1). | S |
| F-LIB-4 | The data model separates **Work** and **File**. A work has 1..n files, or none if it has only an address (F-GRP-11). | M |
| F-LIB-5 | Each work has a sidecar file `book.json` in the work folder. It is the **source of truth** for metadata, tags, reading progress, and "not a duplicate" markings, and holds the work ID (ULID, generated once, never changed). | M |
| F-LIB-6 | The SQLite database is exclusively an index and cache. `shelf reindex` rebuilds it completely from the file system and sidecars. | M |
| F-LIB-7 | Incremental scan: only new or changed files are processed (check via mtime + size, SHA-256 when in doubt). | M |
| F-LIB-8 | Optional watch mode: file changes in the root folder are detected automatically. | C |

**Metadata per work:**

- Required fields: title, authors
- Optional fields: subtitle, language, publisher, publication year, ISBN-10/13, series + volume, edition, citation key (for BibTeX and the like), description, tags, rating (1–5), reading status (unread / currently reading / read), date added, cover path

**Metadata per file:**

- Format, relative path, size, SHA-256, page count (PDF), indexing status

### 6.2 Import and Metadata Extraction

| ID | Requirement | Prio |
|---|---|---|
| F-IMP-1 | `shelf import <path>` takes files from any folder into the library. Default is copy; `--move` moves. The kind of the files is named by one of `--book` (default), `--article` (Markdown from a web clipper, F-ART-2) or `--paper` (PDF files that are papers, F-PAP-2); the three exclude each other. | M |
| F-IMP-2 | Metadata is extracted from EPUB (OPF) and PDF (info dictionary, XMP). | M |
| F-IMP-3 | Fallback heuristic: if metadata is missing, it is parsed from the file name, e.g. `Author - Title (Year).pdf`. | M |
| F-IMP-4 | ISBN detection via regex in the first and last pages of the text. | S |
| F-IMP-5 | Cover extraction: the cover image for EPUB, a rendering of the first page for PDF. Stored as `cover.<ext>` in the work folder in the original image format of the source (no transcoding); for EPUB this is the format of the embedded cover, the PDF rendering is a JPEG (quality 85) of page 1 with the longest edge at 600 px, `cover.jpg` (decided 2026-10-17, ADR 0010). | S |
| F-IMP-6 | `shelf enrich <work>` looks a work up online: by ISBN, without one by title and author (only an exact normalized title with a shared author surname counts; several matches are listed for `--pick`). Open Library is asked first, Google Books if it knows nothing (`--source` limits it to one); the first answer wins, sources are not merged. A preview unless `--apply`; only empty fields are filled unless `--overwrite`. The cover is saved as `cover.<ext>` if the work has none (`--no-cover` skips it). **Off** by default, only on explicit command; no other command goes online. The work details of the web interface offer the same (preview, candidates, "Take over"; REST `POST /api/v1/works/{id}/enrich` and `…/enrich/apply`). | C |
| F-IMP-7 | Uncertain detections end up in a review queue (`shelf review`) instead of being filed incorrectly. The queue is persisted in `.shelf/review.json` and survives `shelf reindex`. | S |
| F-IMP-8 | `shelf import --from rclone:<remote>:<path>` fetches the EPUB and PDF files of a cloud folder (Google Drive, Dropbox, OneDrive, …) with the user's own `rclone` into a temporary folder and imports them like local files. Only on explicit command; `--move` is not allowed with `--from`. shelf holds no cloud credentials, they stay in the rclone config. | C |

### 6.3 Grouping Multiple Formats into One Work

| ID | Requirement | Prio |
|---|---|---|
| F-GRP-1 | On import, it is checked whether the file belongs to an existing work. The cascade stops at the first confident match: 1. same ISBN, 2. normalized title + author surname(s), 3. text fingerprint (SimHash over the first ~5,000 words of running text). | M |
| F-GRP-2 | Title normalization: lowercase, Unicode normalization (NFKD), removal of diacritics, punctuation, articles (der/die/das/the/a/an), and additions such as "2nd Edition" or "(German Edition)". | M |
| F-GRP-3 | Every grouping has a confidence score (0–1, see below). If it is below the auto-merge threshold, no automatic grouping takes place; a review entry is created instead. | M |
| F-GRP-4 | Manual correction via `shelf merge <work-a> <work-b>` and `shelf split <work> <file>`; the web interface merges works too (probable pairs, work details). | M |
| F-GRP-5 | Different **editions** are treated as different works but are marked as "related". | S |
| F-GRP-6 | All thresholds are configurable in `config.toml`. The start values below are calibrated against acceptance criterion 1 before M1 is completed. | M |
| F-GRP-7 | A file can be added to an existing work by hand: `shelf add <work> <file> [--replace <file>]` and the work details of the web interface (upload). Typical case: a new version of a book that is still being written (a Manning MEAP). With `--replace` the old file goes to `.shelf/trash/` and `shelf undo` brings it back; reading position and notes of the old file are carried over on request (`--carry-notes`). The same SHA-256 as a file already in the library is refused. | M |
| F-GRP-8 | A single file can be moved to another work or to a new work: `shelf move <work> <file> (--to <work> \| --new)` (dry run unless `--yes`) and the work details of the web interface. Reading position and notes go with the file. A work that loses its last file is removed like in F-DUP-7. `shelf undo` reverts the move. | M |
| F-GRP-9 | A work can be created by hand, without grouping: `shelf create <file> [--title ...]` and "New work" in the web interface (a dialog with the file, the type and the values). Given values replace the metadata read from the file. A work has at least one file unless it is online only (F-GRP-11), so it is created together with its first file (F-LIB-4). | M |
| F-GRP-10 | The kind of a work made by hand is chosen: `shelf create <file> --kind <book\|paper\|article>`, the field "Type" of "New work" in the web interface and `POST /api/v1/works?kind=`. Without it the file decides: a PDF with a DOI or arXiv ID becomes a `paper` (F-PAP-2), everything else a `book`. `paper` takes a PDF only; `article` takes a Markdown file that a web clipper saved (F-ART-2 to F-ART-4, no images) and reads title, authors and year from its front matter unless values are given; `book` takes no Markdown file. A file of another format, or any other value, is an error and nothing is created. An article whose canonical URL is in the library already creates nothing (F-ART-6) and is a conflict. | M |
| F-GRP-11 | A work can have **no file**, only an address, for a book that is online only (a Manning liveBook, say): `shelf create --url <address> --title <title> [--author ...] [--year ...] [--kind <book\|paper>]`, the field "Web address" of "New work" in the web interface and rpc `works.create` with `url` instead of `path`. The title is required, without an author the author is unknown. The address is kept in `sourceUrl` of `book.json` (without fragment and tracking parameters); a work may have `files: []` only if `sourceUrl` is set, otherwise F-LIB-4 holds. An address that is in the library already, a value that is no http(s) address, a file given with the address, `--move` and an article are errors and nothing is created. The work is found, tagged, rated and annotated like any other; reindex, doctor and undo keep it; a file can be added later with `shelf add` (F-GRP-7). | M |

**Confidence per signal (start values):**

| Signal | Confidence |
|---|---|
| Same ISBN-13 | 1.0 |
| Normalized title + author surname(s) identical, year identical or missing | 0.95 |
| Normalized title + author surname(s) identical, year different | 0.6 (probably another edition, see F-GRP-5) |
| Text fingerprint (64 bit SimHash of word triples), Hamming distance ≤ 3 (`auto_hamming`) | 0.9 |
| Text fingerprint, Hamming distance 4–5 (`max_hamming`) | 0.6 |

Calibrated on the generated reference library (1000 works, 1500 files): the files of one work are at most 5 bits apart, different works at least 6. Two guards keep a wrong merge from happening: a title + author match is capped at 0.6 if both files carry an ISBN-13 and the two differ, or if both have a fingerprint and the distance is above `max_hamming` (see `docs/slices/m1-import-scan.md`). Both guards do not apply when the work has no file of the format of the new file yet (a PDF next to an EPUB): print and e-book carry different ISBNs, and the text of a PDF differs from the EPUB (measured on real books: usually more than `max_hamming` bits), so title, author and a year that does not contradict decide. Text cannot tell such a pair from two editions; an edition whose PDF has no year can therefore join the work of the other edition, and `shelf split` undoes it. The fingerprint ignores the first 1500 words (front matter), page numbers and the hyphens at line ends, and the PDF extractor removes running heads and page numbers.

Acceptance check (criterion 1, `Features/Grouping/Calibration.feature`): generated libraries of 389 works / 500 files (100 works as EPUB + PDF, plus exact copies, editions, same-title pairs and series), seeds 1, 2, 3, 42: with these start values 99-100 of 100 pairs are merged, no work holds files of different books, and the library has at most 4 works more than the ground truth. The values are final for M1.

**Thresholds (start values):**

| Confidence | Action |
|---|---|
| ≥ 0.9 | Merge automatically |
| ≥ 0.5 and < 0.9 | Create review entry |
| < 0.5 | Create new work |

### 6.4 Folder Structure and Organization

| ID | Requirement | Prio |
|---|---|---|
| F-ORG-1 | Default pattern: see below. | M |
| F-ORG-2 | The pattern is configurable with placeholders: `{author_sort}`, `{author}`, `{title}`, `{year}`, `{series}`, `{series_index}`, `{language}`, `{first_tag}`, `{ext}`. | M |
| F-ORG-3 | File names are sanitized in a platform-safe way: no forbidden characters, max. 120 characters per segment, Unicode NFC, no trailing dots or spaces. | M |
| F-ORG-4 | Multiple authors: only the first author appears in the folder name. From four authors on, `et al.` is appended. | M |
| F-ORG-5 | `shelf organize` is a **dry run** by default and shows a diff (old → new). Only `--apply` executes. | M |
| F-ORG-6 | Every run writes an undo log to `.shelf/journal/<timestamp>.json`. `shelf undo` reverts the last operation. | M |
| F-ORG-7 | Collisions (target path already exists) are never overwritten. They are reported and skipped. | M |
| F-ORG-8 | Empty folders are removed after moving. | S |

**Default pattern:**

```
<root>/
  Fowler, Martin/
    Patterns of Enterprise Application Architecture (2002)/
      Patterns of Enterprise Application Architecture.epub
      Patterns of Enterprise Application Architecture.pdf
      book.json
      cover.<ext>
  Kleppmann, Martin/
    Designing Data-Intensive Applications (2017)/
      ...
  .shelf/
    index.db
    review.json
    journal/
    models/
    trash/
```

**Rationale:** Two levels (author → work) remain navigable in Finder or the file manager. Works as their own folders keep all formats, the cover, and the metadata together. The year in the folder name separates editions.

### 6.5 Tags

| ID | Requirement | Prio |
|---|---|---|
| F-TAG-1 | Free, hierarchical tags with `/` as separator, e.g. `architektur/ddd` or `cloud/azure`. | M |
| F-TAG-2 | Tags are stored in `book.json` and mirrored in the index. | M |
| F-TAG-3 | Bulk tagging: `shelf tag add <tag> --query "<search>"`. | M |
| F-TAG-4 | Rename and merge tags library-wide: `shelf tag rename`, `shelf tag merge`. | M |
| F-TAG-5 | Tag overview with the number of works per tag. | M |
| F-TAG-6 | Tag suggestions based on semantic similarity to already tagged works: the tags of the 10 works most like a work, without the tags it has, each with the number of those works that carry it and their share of the similarity. Nothing is changed unless a person applies them. Available as `shelf tag suggest <work> [--limit] [--apply]`, `GET /api/v1/works/{id}/tag-suggestions`, the MCP tool `suggest_tags` (read-only) and as clickable suggestions on the work page. Needs the embeddings, not the model. | S |
| F-TAG-7 | A tag is deleted library-wide with the tags below it: `shelf tag delete <tag>`. The works stay; one `shelf undo` brings the tags back. | S |
| F-TAG-8 | Upper and lower case do not tell tags apart. A new tag takes, level by level, the spelling the library already uses; a rename may change the case only. Two spellings that are already there are shown as one tag until a rename unifies them. | S |
| F-TAG-9 | Tags are folders in a search: `tag:a/b` is that tag and everything below it, not a part of a path (`tag:b` does not find `a/b`); `tag:a/b*` is every path that starts so. `-has:tags` is the works without a tag. | S |

### 6.6 Search (Metadata and Full Text)

| ID | Requirement | Prio |
|---|---|---|
| F-SRC-1 | Full-text index over metadata and book content using SQLite FTS5. | M |
| F-SRC-2 | Ranking with BM25. Metadata fields (title, author) are weighted higher than content. | M |
| F-SRC-3 | Query language: free text, phrases `"..."`, field filters (`author:`, `title:`, `tag:`, `publisher:`, `lang:`, `year:>2015`, `format:pdf`, `status:unread`, `type:paper`, `series:"The Pragmatic Programmer"`), negation `-tag:x`, `has:tags` (also `has:year`, `has:author`, `has:language`, `has:publisher`, `has:links`), the whole name with `author-is:"John Smith"` and `publisher-is:` (without regard to case), prefix `kube*`. | M |
| F-SRC-4 | Fuzzy search for typos in title and author via trigrams. | S |
| F-SRC-5 | Content hits with snippet and location: page (PDF) or chapter + CFI (EPUB). | M |
| F-SRC-6 | Language-dependent stemming for German and English. | S |
| F-SRC-7 | Title scope: `--title-only` searches only title and subtitle (words, phrases, prefixes, stemming; filters still apply). | S |
| F-SRC-8 | **Saved searches:** a search can be kept under a name. `shelf searches add <name> <query…> [--replace]`, `shelf searches list [--json]`, `shelf searches rm <name>`. A name has letters, digits, `_`, `.` and `-` (at most 40, not case sensitive). The query is checked when it is saved; a saved search cannot use another one. They are stored in `.shelf/searches.json` (schema 1, source of truth like `review.json`; atomic writes; a reindex does not lose them). | S |
| F-SRC-9 | A word `@name` in a query (outside quotation marks) stands for the saved query, together with the other words and filters of the query: `shelf search @ddd year:>=2020`. It works wherever a query is accepted: `shelf search`, `export`, `tag --query`, `notes export --query`, the library list over REST, `search_books`. A name that is not saved is an error. | S |
| F-SRC-10 | rpc: `savedSearches.list`, `savedSearches.save` with `name` and `query` (saves or replaces), `savedSearches.remove` with `name`. The sidebar of the library view lists the saved searches as links to the library with their query, offers to remove one and, while filters are set, to save them under a name. | S |
| F-SRC-11 | MCP: the read-only tool `list_saved_searches`; `search_books` takes `@name`. | S |

### 6.7 Semantic Search

| ID | Requirement | Prio |
|---|---|---|
| F-SEM-1 | Local embeddings with a multilingual model via ONNX Runtime, default `multilingual-e5-small`. No network access at runtime. | M |
| F-SEM-2 | Content is split into chunks of approx. 400–600 tokens with overlap. Each chunk stores its location (page or CFI). | M |
| F-SEM-3 | Additionally, there is one embedding per work built from title, description, abstract (papers, F-PAP-7), table of contents, and tags for work-level searches. | M |
| F-SEM-4 | Vector storage in SQLite via the `sqlite-vec` extension, i.e. no additional database. | M |
| F-SEM-5 | Hybrid search: FTS and vector results are combined via Reciprocal Rank Fusion. | S |
| F-SEM-6 | "Similar books" for a given work. | S |
| F-SEM-7 | Indexing runs in the background, can be interrupted, and resumes where it left off. Progress is displayed. | M |
| F-SEM-8 | The model is replaceable. Changing the model triggers a re-indexing of the embeddings. | S |
| F-SEM-9 | Text that is no prose is not embedded: table of contents, front matter (preface, foreword, acknowledgments, copyright), index, bibliography, glossary and source code. It stays in the full-text index. | S |
| F-SEM-10 | Title scope for semantic and hybrid search: one extra embedding per work from title and subtitle only; `--title-only` compares the query with it (works only, no passages). | S |
| F-SEM-11 | **Passages for a question** through MCP: the tool `find_passages(question, limit, id, maxChars)` returns, in one call, the passages that fit a question: for each the text of the place (cut at `maxChars`, default 1500, with `truncated`), the work (ID, title, authors, year), the file, the location (`location`, `where`), the score and, if the work has a cite key, the cite key and a Pandoc citation with the place (`[@key, p. 12]`). It searches by full text and meaning together (`mode` `hybrid`); a question that hybrid cannot take (filters, exclusions) is searched by meaning only (`mode` `semantic`). `id` restricts the search to one work, `limit` is 1 to 20 (default 5). Needs the embeddings for meaning (the `note` says if they are missing or incomplete). Read-only; nothing is stored. | S |

### 6.8 Duplicate Detection

| ID | Requirement | Prio |
|---|---|---|
| F-DUP-1 | **Exact duplicates:** same SHA-256 → suggestion to remove all but one file. | M |
| F-DUP-2 | **Same work, same format, different file** (e.g. two EPUBs from different sources) → suggestion with a comparison of size, page count, and metadata completeness. | M |
| F-DUP-3 | **Probable duplicates** across work boundaries, via MinHash/SimHash of the text or high embedding similarity → for manual review only. Start values (configurable, see F-GRP-6): SimHash Hamming distance ≤ 3, or work-level cosine similarity ≥ 0.95. The cosine threshold must be calibrated on the test library, since e5 models also score unrelated texts at 0.7–0.85. | S |
| F-DUP-4 | Deleting always means: move to `.shelf/trash/`. Permanent deletion only via `shelf trash empty`. | M |
| F-DUP-5 | Interactive mode in the CLI and comparison view in the web UI. | M |
| F-DUP-6 | Pairs can be marked as "not a duplicate". They are then not suggested again. The marking is stored in `book.json` (across works: on both sides as the other work's ID; within a work: as a file pair). | S |
| F-DUP-7 | A single file or a whole work can be deleted on purpose: `shelf delete <work> [file]` (dry run unless `--yes`) and the work details in the web interface. It goes to `.shelf/trash/` like every deletion (F-DUP-4) and `shelf undo` brings it back. The last file of a work takes the work along (sidecar, cover, notes). Not offered via MCP. | M |
| F-DUP-8 | What is in the trash can be seen and one deletion can be taken back, whatever came after it: `shelf trash list` (the newest deletion first, with its files) and `shelf trash restore <number>`; the web interface has a Trash page (F-APP-20). Restoring reverts the journal of that run, so no file is overwritten (a taken place is reported and kept) and the index follows. A deletion whose journal is gone (older than the last 50 runs, F-ORG-6) is listed but cannot be restored. Not offered via MCP. | S |

### 6.9 Scientific Papers

A work is a **book** (default) or a **paper**. Papers are identified by DOI or arXiv ID instead of ISBN and are cited through BibTeX. Everything else (files, tags, annotations, search) works as for books.

| ID | Requirement | Prio |
|---|---|---|
| F-PAP-1 | `book.json` has an optional field `kind` (`book` or `paper`; a missing field means `book`, `schema` stays 1). Papers add the optional fields DOI, arXiv ID, PMID, venue, volume, issue, pages, abstract and keywords; the authors stay a list of names. | M |
| F-PAP-2 | On import, the DOI is detected by regex in the PDF info dictionary, XMP and the first page, the arXiv ID in the file name (`2301.12345v2.pdf`, `hep-th/9901001.pdf`) and the first page. A work with a DOI or arXiv ID gets `kind: paper`. With `shelf import --paper` every imported PDF becomes a paper, with or without DOI or arXiv ID; `--paper` with a file that is no PDF is an error for that file. | M |
| F-PAP-3 | `shelf enrich` also works for papers: by DOI Crossref is asked, by arXiv ID the arXiv API, without either by title and author (same exact-match rule as F-IMP-6). Preview unless `--apply`, only empty fields are filled unless `--overwrite`, only on explicit command. Title, authors, venue, year and abstract are taken over. | M |
| F-PAP-4 | A cite key is generated as `<first author surname><year><first significant title word>` in lower case, ASCII only (`vaswani2017attention`), with a letter suffix on a clash. Existing cite keys are never changed. | M |
| F-PAP-5 | Export as BibTeX, CSL-JSON and RIS for one work or for the result of a query: `shelf export --format bibtex [query]`; in the web interface a download on the work page ("Cite as", `GET /api/v1/works/{id}/citation?format=`) and in the library view ("Export citations" for the filter shown, `GET /api/v1/citations?format=&query=`); MCP tool `export_citations` (`query`, `format`, `id`; always offered, it only reads). `shelf export` gives a work without a cite key one first; the web interface and MCP write nothing and leave such a work out (response headers `X-Shelf-Works` and `X-Shelf-Skipped`, field `skipped`), `shelf citekeys` gives the keys. | M |
| F-PAP-6 | `shelf import-bib <file>` reads BibTeX (entries in braces or parentheses, values in braces, quotes, numbers or `@string` macros, LaTeX accents) and assigns the entries to existing works by DOI, then arXiv ID, then exact normalized title + author surname. A preview unless `--apply`. It fills empty fields (authors, year, venue, publisher, volume, issue, pages, DOI, arXiv ID, ISBN, abstract, keywords) and the cite key; a differing value stays unless `--overwrite` (with `--apply`). The title is never changed. A cite key that is not valid or belongs to another work is not used and reported. Entries without a work, or with several, are listed. Nothing goes online. | S |
| F-PAP-7 | Search filters `type:paper`, `doi:`, `arxiv:`, `venue:`; the abstract is part of the full-text index and of the work-level embedding. | M |
| F-PAP-8 | `shelf fetch <doi or arXiv ID>` and "Add paper" in the library view of the web app (rpc `works.fetch`) load the metadata (F-PAP-3) and the open-access PDF and create the work. All usual spellings are accepted (`1706.03762`, `arXiv:1706.03762v5`, `https://arxiv.org/abs/…`, `10.48550/arXiv.…`, `doi:…`, `https://doi.org/…`). The PDF comes from arXiv first; for a DOI, [Unpaywall](https://unpaywall.org) is asked next for a legal free copy (the best location first, at most three tries, only a file that really is a PDF counts). Unpaywall asks for an e-mail address with every request, so it is used only if `fetch.unpaywall_email` is set (global or library config); without it the error names the key. A paper without a free PDF creates nothing. A paper that is in the library already (same DOI or arXiv ID) is not loaded again. Only on explicit command. (`shelf add` stays what it is, F-GRP-7.) | S |
| F-PAP-9 | In the grouping cascade (F-GRP-1) DOI and arXiv ID (without the version) come first. Versions of an arXiv paper are one work; a preprint and its published version are two works marked "related" (F-GRP-5). | S |
| F-PAP-10 | `shelf organize` names a paper by its own pattern, `organize.paper_pattern` in the config or `--paper-pattern` (default `papers/{year}/{cite_key}/{cite_key}.{ext}`); `organize.pattern` and `--pattern` stay the pattern of books. The new placeholder `{cite_key}` is the cite key of the work, the title if there is none; it works in both patterns. A paper without a year goes straight to `papers/<cite key>`. | S |
| F-PAP-11 | `shelf refs fetch <work> [--apply]` and "Load references from Crossref" on the work page (rpc `works.referencesFetch`) ask Crossref for the **reference list** of a paper by its DOI. Without `--apply` nothing is written; with it the list replaces the old one in `references.json` next to `book.json` (source of truth, ADR 0019; `schema` of `book.json` stays 1) and is mirrored in the index. An entry has a DOI, a title, a year, an author or the text of the citation. Only on this command: import, scan and reindex never ask. | S |
| F-PAP-12 | The references of a paper show which of the cited works are in the library (matched by DOI, whatever its case), and a paper shows the works of the library that cite it. Available as `shelf refs list <work>`, `GET /api/v1/works/{id}/references`, the tab "References" on the work page and the read-only MCP tool `get_references`. Nobody is asked. | S |

### 6.10 Web Articles

A work is a **book** (default), a **paper** or an **article**. An article is a blog post or a news story kept as a Markdown file with the images that belong to it. Everything else (tags, annotations, search) works as for books. Articles come in through a web clipper that saved the page as Markdown in the user's own browser (also behind a paywall); shelf never loads a page and never handles cookies or passwords.

| ID | Requirement | Prio |
|---|---|---|
| F-ART-1 | `book.json` accepts `kind: article` (`schema` stays 1). Articles add the optional fields source URL, site, published date and capture date; the authors stay a list of names. | M |
| F-ART-2 | `shelf import --article <file or folder>` takes an article that a web clipper (for example the Obsidian Web Clipper) saved as Markdown: one `.md` file, or a folder with the `.md` file and the images it links. The page is never loaded by shelf (cookie banners, paywalls and scripts are the browser's business). Import, scan and reindex never go online. A folder with several `.md` files makes one article per file. | M |
| F-ART-3 | The title, authors, source URL, site and published date come from the YAML front matter of the file (`title`, `source`, `author`, `published`; `author` as text, list or `[[wikilink]]`). Without front matter or without a field: the first `# heading`, then the file name for the title; no author means the site, else the unknown author. | M |
| F-ART-4 | The Markdown text is kept as it is (front matter removed). `import --article` writes it as `article.md`. | M |
| F-ART-5 | Images the text links with a relative path (`![caption](attachments/a.png)`) or as an Obsidian embed (`![[a.png]]`) are copied to `images/` next to `article.md` and linked relative (`![caption](images/01-3fa9c2d1.png)`), so the folder reads in any Markdown editor. Only files below the folder of the Markdown file count; a link that leaves it, a missing file, or a file that is no image stays unchanged and is reported. Links to `http(s)` addresses stay links. Identical images are saved once. | M |
| F-ART-6 | An article with the same canonical URL (fragment and tracking parameters such as `utm_*` ignored) is in the library already: nothing is created, the existing work is reported. | M |
| F-ART-7 | The text of an article is part of the full-text index and of the work embedding; the search filters `type:article` and `site:` work. | M |
| F-ART-8 | The web reader shows an article with its images (served from the library only, never from the source site). | S |
| F-ART-9 | An article folder is one unit: `shelf organize`, undo, trash and deletion move the Markdown file, `images/` and `book.json` together; `scan` and `reindex` do not take the images for works. | M |

### 6.11 Reading List

The reading list holds the works (books, papers and articles) a person wants to read next. It is a property of the work: `book.json` has the optional field `readingList`, the time the work was put on the list (`schema` stays 1). A work is on the list or it is not; the order is the order of adding, oldest first.

| ID | Requirement | Prio |
|---|---|---|
| F-RLS-1 | A work of any kind (book, paper, article) can be put on the reading list and taken off again. Putting a work on the list twice changes nothing (the first time stays). A work that is read already is refused with an error that says to mark it unread first. | M |
| F-RLS-2 | When the reading status of a work becomes `read`, the work leaves the reading list by itself, whatever the way the status was set (`shelf edit --status`, REST, MCP, web interface) and when a merge produces a read work. The status `reading` keeps the work on the list. Setting a work back to `unread` does not put it on the list again. | M |
| F-RLS-3 | `shelf readlist add <work>…`, `shelf readlist rm <work>…` and `shelf readlist show` (oldest first, `--json`). | M |
| F-RLS-4 | The search filter `readinglist:yes` / `readinglist:no` selects works on or off the list. The list is part of the index (mirrored from `book.json`) and `shelf reindex` restores it from the sidecars. | M |
| F-RLS-5 | rpc: `readingList.list`, `readingList.add` (put on the list), `readingList.remove` (take off). A work shows `readingListAt` in its details. | M |
| F-RLS-6 | MCP: the read-only tool `get_reading_list` and the write tools `add_to_reading_list` and `remove_from_reading_list`. With `mcp.read_only` the write tools are not offered. | M |
| F-RLS-7 | Web interface: the view "Reading list" (menu entry, `/reading-list`) lists the works oldest first with a button to take a work off and one to mark it as read (the work then leaves the list). The work page has a button to put the work on the list or take it off. | M |

#### Topic lists

Besides the reading list, a person keeps any number of lists for topics, such as "Go programming" or "Architecture". A topic list is a path through a subject: the works have an order, a work that is read stays on the list and counts as done. The lists are kept in `.shelf/lists.json` (schema 1, source of truth like `searches.json`, atomic writes); `book.json` and the index schema do not change. Changes to a list are not part of `shelf undo`.

| ID | Requirement | Prio |
|---|---|---|
| F-LST-1 | A topic list is created, renamed and deleted. Its name is one line of 1 to 60 characters, unique without regard to case; "Reading list" is reserved. It keeps its ID when it is renamed. Deleting a list leaves the works. | M |
| F-LST-2 | Works of any kind, read or not, are put on a list and taken off; a work can be on several lists. Adding a work twice changes nothing. A new work goes to the end. `reindex` keeps the lists. A damaged file, or one of a newer schema, is reported and not written. | M |
| F-LST-3 | A work is moved to a position of its list, counted from 1; a position beyond the end is the end. | M |
| F-LST-4 | A list shows how many of its works are read. A work that becomes read stays on the list. A work that is not in the library for now (in the trash) is not shown and not counted, and is back after a restore. | M |
| F-LST-5 | A merge puts the work that stays in the place of the merged one, on every list, once. | M |
| F-LST-6 | `shelf readlist add|rm|show --list <name>` and `shelf readlist lists|create|rename|delete|move` (`--json`). | M |
| F-LST-7 | rpc: `lists.list`, `lists.get`, `lists.create`, `lists.rename`, `lists.delete`, `lists.add`, `lists.remove`, `lists.move`. A work shows its `lists` in its details. | M |
| F-LST-8 | MCP: `get_reading_lists`, and `list` as an argument of `get_reading_list`, `add_to_reading_list` and `remove_from_reading_list`; `create_reading_list` and `reorder_reading_list`. With `mcp.read_only` the write tools are not offered. A list is renamed and deleted by a person, not over MCP. | S |

### 6.12 Notes Files

A **notes file** is a PDF, TXT or Markdown file that belongs to a work but is not a book: typically the notes and highlights a person exported from an e-reader (for example the Kindle notebook as a searchable PDF, or a TXT export). It is a file of the work with the role `notes` (the other files have the role `book`). Its text is searched together with the Markdown notes (F-ANN-5).

| ID | Requirement | Prio |
|---|---|---|
| F-NOTEF-1 | A notes file is added to an existing work by hand: `shelf add <work> <file> --notes`, and the work details of the web interface (upload, `POST /api/v1/works/{id}/files?role=notes`). Accepted are `.pdf`, `.txt` and `.md` (the review, F-REV-1); any other file is refused with an error. The same SHA-256 as a file already in the library is refused (F-GRP-7). A work can have any number of notes files. | S |
| F-NOTEF-2 | The role is kept in `book.json` (source of truth; `schema` stays 1) and mirrored in the index; `shelf reindex` restores it. A notes file is no book: it is not counted as a format of the work, is never the preferred format of the reader (F-RDR-5), takes no part in duplicate detection (F-DUP-*) and is not embedded for semantic search. | S |
| F-NOTEF-3 | The text of a notes file is indexed for full text search: the text layer of a PDF (page locators) and a TXT file (UTF-8 with or without BOM, else Latin-1). A PDF without a text layer, e.g. handwriting, is kept and can be downloaded, but is not searched; it is marked "no text" like any such file (Q7). No OCR. | S |
| F-NOTEF-4 | A search hit from a notes file says "notes file" with the place (the page of a PDF, the line of a TXT file) and the file name. The usual filters (`author:`, `tag:`, `type:` …) apply to it like to a hit of a book. | S |
| F-NOTEF-5 | A notes file moves with its work: `shelf organize`, undo, merge, split, `shelf move` (F-GRP-8), trash and deletion treat it like any other file of the work. | S |
| F-NOTEF-6 | `shelf notes files <work>` lists the notes files of a work (`--json`); A notes file is removed like any file of a work, with `shelf delete` and the work details (F-DUP-7). REST: the files of a work in `GET /api/v1/works/{id}` carry their `role`. MCP: `get_book` lists the files with their role and `search_books` finds the text of a notes file. | S |
| F-NOTEF-7 | The work page of the web interface lists the notes files in an own block "Notes files" with upload, download and removal; a hit in the search view opens the file (a PDF at the page). | S |

### 6.13 Bulk Edit

| ID | Requirement | Prio |
|---|---|---|
| F-BLK-1 | `shelf edit --query "<search>" [--query …] <options>` changes many works at once instead of one work. The query is the one of `shelf search` (also `@name`, F-SRC-9). Several `--query` are joined by **OR**: a work that any of them finds is changed, once; words and filters inside one query are joined by AND. Without `--apply` the change is only shown per work (`field: old -> new`; works that have the values already are left out); `--apply` writes it. `--json` gives the same. | S |
| F-BLK-2 | A bulk edit may set `--author`, `--year`, `--language`, `--publisher`, `--series`, `--edition`, `--rating`, `--status` (`""` removes an optional field) and add or remove tags with `--add-tag` and `--remove-tag`. What must be unique or personal per work is refused with `--query`: `--title`, `--subtitle`, `--isbn`, `--cite-key`, `--description`, `--series-index`, `--tag` (replace all) and the related-work options. Every new sidecar is checked first; one that is refused changes nothing. The change is one journal entry, so `shelf undo` takes back all of it. | S |
| F-BLK-3 | rpc `works.bulkEdit` takes `ids` (the works that a person ticked in the web app), or `queries` (joined by OR), or both, with `set` (the field names of `book.json`, e.g. `readStatus`), `addTags`, `removeTags` and `apply` (default false: only the works found and the changes are answered: `applied`, `matched`, `changed`, `works[].changes[]` with `field`, `from`, `to`). Same rules as F-BLK-2, one journal entry. `shelf edit --id <work> [--id …]` does the same on the command line. Not offered via MCP. | S |

### 6.14 Health Check

| ID | Requirement | Prio |
|---|---|---|
| F-DOC-1 | `shelf doctor [--strict] [--json]` checks the library and changes nothing. Each check ends `ok`, `note` (could be better), `warning` (needs attention) or `error` (data is broken) and names the first five works or files concerned and the command that fixes it. Exit code 1 if there is an error, with `--strict` also for a warning. | S |
| F-DOC-2 | The checks: `index` (usable), `sidecars` (every `book.json` and `annotations.json` valid), `files` (every file named in a sidecar exists), `index-sync` (the works in the folders and in the index are the same), `metadata` (works without year or language), `covers`, `cite-keys` (papers), `links` (links to works that do not exist), `text` (files that cannot be read, have no text layer or are not read yet), `review` (entries in the review queue), `duplicates` (identical files), `embeddings` (only if semantic search is set up), `searches` (saved searches that do not parse). Without a usable index the checks that need it say so and the others still run. | S |
| F-DOC-3 | rpc `doctor` answers with the same report as JSON (`works`, `errors`, `warnings`, `notes`, `checks[]` with `id`, `status`, `summary`, `count`, `examples[]`, `hint`). A problem of the library is part of the report, not an error of the request. Not offered via MCP. | S |

### 6.15 Links Between Works

A person can link works by hand: same topic, a sequel, a rebuttal, the paper behind a book. A link is not a duplicate and not another edition (that is `related`, F-GRP-5); it is the person's own note that two works belong together. The automatic "Similar books" (F-SEM) stay what they are.

| ID | Requirement | Prio |
|---|---|---|
| F-LNK-1 | `book.json` has the optional field `links`, a list of `{ "work": "<ID>", "note": "<text>" }` (left out when empty, `schema` stays 1; `note` is optional, at most 200 characters, one line). A link is written on **both** works; each side has its own note ("sequel of" on one, "predecessor of" on the other). A work cannot link itself and links another work once. Works of any kind (book, paper, article) can be linked. | M |
| F-LNK-2 | `shelf link <work> <other> [--note <text>] [--other-note <text>]` creates the link (on an existing link it replaces the notes that are given), `shelf unlink <work> <other>` removes it from both works, `shelf links <work>` lists the links of a work with the note of its side (`--json`). Linking twice changes nothing but the notes. A reference that names no work or several works is an error. `shelf show` has a section "Links". | M |
| F-LNK-3 | The links are part of the index (mirrored from `book.json`) and `shelf reindex` restores them from the sidecars. The search filter `linked:<work>` (ID, start of an ID, or cite key) selects the works that are linked with that work; `has:links` / `-has:links` selects works with or without links. | M |
| F-LNK-4 | When works are merged, the links of the source move to the target (without a link to the target itself and without duplicates). When a work is deleted, the links to it are removed from the other works. A link to a work that does not exist (for example after a hand edit) is ignored when shown and reported by `shelf doctor` (check `links`). | M |
| F-LNK-5 | rpc: `works.links`, `works.link` with `id`, `other`, `note` and `otherNote` (creates the link or replaces the notes), `works.unlink`. A link shows the other work (ID, title, authors, year, kind) and the note of the side of `{id}`. | M |
| F-LNK-6 | MCP: the read-only tool `get_links` and the write tools `link_works` and `unlink_works`. With `mcp.read_only` the write tools are not offered. | S |
| F-LNK-7 | Web interface: the work page has the tab "Links" (always shown, right after "Similar books", or after "Files" without it): the linked works with their notes (a click opens the work), a button to remove a link, a field to edit the note, and a form that searches the library by title and links the chosen work with an optional note. | S |
| F-LNK-8 | A work also has **web links**: addresses that belong to it (the page of the publisher, the online version, a blog article the book refers to). `book.json` has the optional field `webLinks`, a list of `{ "url": "<address>", "note": "<text>" }` in the order they were added (left out when empty, `schema` stays 1). The address is an absolute `http` or `https` address and is kept as given (a fragment points to a place on the page); `note` is optional, at most 200 characters, one line. A web link belongs to its work only, and a work has an address once. | M |
| F-LNK-9 | `shelf link <work> <address> [--note <text>]` adds a web link when the second argument is an `http(s)` address (on an existing one it replaces the note if one is given; `--other-note` is an error), `shelf unlink <work> <address>` removes it, `shelf links <work>` lists the web links after the linked works (`--json`: `webLinks` with `url` and `note`), `shelf show` has a section "Web links". An address that is no `http(s)` address, a note that is too long and removing an address the work does not have are errors and nothing is written. When works are merged, the web links of the source move to the target (without duplicates); `reindex` and `doctor` keep them. | M |
| F-LNK-10 | rpc: `works.link` and `works.unlink` with `id` and `url` (instead of `other`) add, change or remove a web link; `works.links` answers with `webLinks` (`url`, `note`) next to `links`. The MCP tool `get_links` shows them as well. | M |

### 6.16 PDF to EPUB Conversion

A person reads a PDF on a Kindle, where a fixed page layout is hard to read. shelf calls a converter the person installed (a layout-aware tool such as docling, marker or MinerU, followed by pandoc) and keeps the reflowable EPUB as another file of the same work. shelf holds no converter and does not go online; like `rclone` (F-IMP-8) the tool is the person's own and is called only on explicit command. OCR stays a non-goal: a PDF without a text layer is refused.

| ID | Requirement | Prio |
|---|---|---|
| F-CNV-1 | `shelf convert <work> [--file <name>] [--replace]` converts the PDF of a work into a reflowable EPUB with the tool of `convert.command` (global or library config) and adds the result as a file of the same work, next to the PDF, with the role `book`. A work with several PDFs needs `--file`. A work that already has an EPUB is refused unless `--replace` is given. `--json` is supported. | C |
| F-CNV-2 | `convert.command` is a template with the placeholders `{input}` and `{output}`; shelf runs it in a temporary folder with a time limit (`convert.timeout`, default 600 s) and removes the folder afterwards. The result must be a valid EPUB (the OPF can be read) with at least one chapter of text, else nothing is added. Without the key the command fails with an error that names `convert.command`; a tool that is not installed or that fails is an error with its message and adds nothing. | C |
| F-CNV-3 | A PDF without a text layer (marked "no text", Q7) is refused before the tool is called, with a hint that shelf has no OCR. | C |
| F-CNV-4 | The new EPUB is a file of the work like any other: hashed, indexed (full text, chapter and CFI locators) and readable in the web interface, which also offers "Convert to EPUB" on the work page (REST `POST /api/v1/works/{id}/convert`, body `{"file": …, "replace": …}`; answers `{work, source, file, replaced}`). The status is 400 without a converter, a PDF or a text layer, 404 for an unknown work or file, 409 if the work has an EPUB and `replace` is not set (or the result is identical to it), 502 if the converter fails, runs too long or writes no usable EPUB. The button is shown only for a work with a PDF; the converter runs on the server. The conversion is a file operation and goes through the journal (9.3). | C |

### 6.17 Reviews

A **review** is the Markdown text a person writes about a work. It is the notes file `review.md` of the work (role `notes`, [ADR 0027](adr/0027-reviews.md)), so it moves with the work and is found by the full text search.

| ID | Requirement | Prio |
|---|---|---|
| F-REV-1 | A `.md` file is accepted as a notes file (`shelf add <work> <file> --notes`, upload with `?role=notes`). It is indexed as text; a YAML front matter is not part of the searched text. A work has at most one review, the file `review.md`; a `.md` file outside a work is still no book (F-LIB-3). | S |
| F-REV-2 | `shelf notes review <work>` prints the review; `--set <file>` creates or replaces it from a Markdown file (`-` reads standard input). rpc: `reviews.get` (`id` → `content`, `updatedAt`; empty without a review) and `reviews.save` (`id`, `content`). A replaced review goes to `.shelf/trash/`; `shelf undo` brings it back. An unknown work exits with 1. | S |
| F-REV-3 | The Markdown text of an empty `content` removes the review (to the trash). | C |
| F-REV-4 | A search hit in a review is a hit of a notes file (F-NOTEF-4). The Markdown export of a work (F-ANN-7) ends with the section "Review". | S |

## 7. Interfaces

### 7.1 CLI

Goal: cold start to first output < 150 ms (Native AOT, see chapter 9).

```
shelf init <root>                         Create library
shelf import <path> [--book|--article|--paper] [--move] [--dry-run]  Import files (--book is the default; --article: Markdown from a web clipper; --paper: PDF, kept as a paper)
shelf import --from rclone:<spec> [--dry-run]  Import files from a cloud folder via rclone
shelf scan                                Incremental scan
shelf reindex [--embeddings]              Rebuild index; --embeddings only makes the missing embeddings
shelf search <query> [--title-only] [--limit] [--json]   Metadata/full-text search
shelf semantic <text> [--chunks] [--hybrid] [--title-only] [--json]  Semantic search (--hybrid: combined with full text)
shelf model install [<folder>]            Install the embedding model (download, or offline from a folder)
shelf show <work-id|path>                 Details of a work
shelf edit <work-id> [--title ...]        Change metadata (also --add-related / --remove-related)
shelf edit --query <q> [--query <q>] ...  Change many works at once (dry run; --apply writes; F-BLK-1)
shelf doctor [--strict]                   Health check of the library (F-DOC-1)
shelf enrich <work-id> [--apply] [--overwrite] [--pick n] [--source s] [--no-cover]  Load metadata and cover online (preview unless --apply)
shelf fetch <doi or arXiv ID>                 Load a paper (metadata + open-access PDF) as a new work
shelf export [query] [--format bibtex|csl-json|ris] [--out file]  Citations of all works or of a search result
shelf import-bib <file> [--apply] [--overwrite]  Take over DOIs, venues and cite keys from a BibTeX file (preview unless --apply)
shelf tag add|rm|delete|list|rename|merge Manage tags
shelf readlist add|rm|show                Manage the reading list (F-RLS-3), with --list a topic list
shelf readlist lists|create|rename|delete|move   Topic lists (F-LST-6)
shelf link <work> <other> [--note ...]    Link two works by hand; shelf unlink / shelf links (F-LNK-2)
shelf dupes [--interactive]               Find and clean up duplicates
shelf trash list                          List what is in the trash, the newest deletion first
shelf trash restore <number>              Take one deletion back out of the trash
shelf trash empty [--yes]                 Delete the trash for good (dry run without --yes)
shelf merge <a> <b> / split <work> <file>
shelf add <work> <file> [--replace <file>] [--carry-notes] [--move]  Add a file to a work (new version); --replace trashes the old file
shelf convert <work> [--file <name>] [--replace]       Turn the PDF of a work into a reflowable EPUB with convert.command (F-CNV-1)
shelf create <file> [--title ...] [--author ...] [--year ...] [--move]  Create a work by hand from a file
shelf move <work> <file> (--to <work> | --new) [--yes]  Move a file to another or a new work (dry run without --yes)
shelf delete <work> [file] [--yes]      Move a file or a whole work to the trash (dry run without --yes)
shelf review                              Review uncertain assignments
shelf organize [--apply] [--pattern ...]  Organize by pattern
shelf undo                                Revert the last organize, tag or dupes run
shelf open <work-id> [--format pdf]       Open with default app
shelf rpc                                 NDJSON server for the web app (standard input and output)
shelf mcp [--http]                        MCP server (stdio, optionally HTTP)
shelf stats                               Statistics
```

Further requirements for the CLI:

- Every command supports `--json` for machine-readable output.
- Exit codes: 0 = success, 1 = error, 2 = usage error.
- Colored, tabular output in the terminal. `NO_COLOR` is respected.
- Shell completion for bash, zsh, and fish.

### 7.2 MCP Server

| Tool | Description |
|---|---|
| `search_books` | Metadata/full-text search with the same query language as the CLI |
| `semantic_search` | Semantic search at work or chunk level, with locations |
| `find_passages` | The passages that fit a question, with text, work, location and citation in one call (read-only) |
| `get_book` | Metadata, formats, tags, and table of contents of a work |
| `read_passage` | Text excerpt at a location (page/CFI). Parameter `maxChars`: default 4,000, hard maximum 20,000 (configurable) |
| `similar_books` | Similar works to a work |
| `list_tags` | Tag tree with counts |
| `add_tags` / `remove_tags` | Change tags (write) |
| `get_reading_list` | The reading list, oldest first (read-only) |
| `add_to_reading_list` / `remove_from_reading_list` | Put a work on the reading list or a topic list, or take it off (write) |
| `get_reading_lists` | The topic lists with their progress (read-only) |
| `create_reading_list` / `reorder_reading_list` | Create a topic list, move a work in it (write) |
| `find_duplicates` | List duplicate candidates (read-only) |
| `propose_organization` | Dry run of the organization pattern as a diff (read-only) |

Resources:

- `shelf://book/{id}` for metadata
- `shelf://book/{id}/toc` for the table of contents

Requirements for the MCP server:

- Transport: stdio (M), Streamable HTTP (S).
- Write tools can be disabled via configuration (`mcp.read_only = true`; the config keys use snake case). The hard maximum of `read_passage` is `mcp.max_chars`.
- Destructive operations (delete, move) are **not** offered via MCP.

### 7.3 rpc interface

- `shelf rpc` is a long-running process that speaks NDJSON on standard input and output: one request `{"id","method","params"}` per line, one answer `{"id","result"}` or `{"id","error":{"kind","message"}}` per line. It is the interface of the web app for every interactive call; `docs/rpc.md` lists the methods and the error kinds (`NotFound`, `Conflict`, `Failed`, `Invalid`, `Index`). `status` answers the protocol version.
- Feature parity with the CLI applies for reading, tagging, metadata editing, duplicate review, merging works, and adding, moving, creating and converting files (F-GRP-7 to F-GRP-9). An upload is not part of the protocol: the app keeps the file in a temp file and passes its absolute path to `works.create` or `works.addFile`; shelf copies it.
- Files are not sent over rpc. `files.resolve` answers a path inside the library, and the app serves the file itself, with HTTP range requests for large PDFs and an ETag. The images of an article come from `files.resolveAsset` (only from the `images/` folder next to the file).
- Writes go through one gate and keep their order; every write is a journal entry that `shelf undo` takes back, as on the command line.
- Long runs are not rpc calls (F-JOB-1): the app starts them as processes of their own.
- Until M25 shelf served a REST API under `/api/v1` and the web interface (`shelf serve`). Both are gone; the web app is a separate program (chapter 8). The MCP server stays in shelf, over stdio and over HTTP (7.2).

#### Progress of long runs

| ID | Requirement | Prio |
|---|---|---|
| F-RPC-1 | `shelf rpc [--library <dir>]` serves the protocol above on standard input and output, one request at a time, and ends when its input ends. Nothing but answers is written to standard output. | M |
| F-RPC-2 | Every method that reads or writes the library is an rpc method with the same rules as its CLI command (the table in `docs/rpc.md`). A request that cannot be met is an error with a kind and a message meant to be shown; the process goes on. | M |
| F-RPC-3 | The writes of the rpc server are journaled like the CLI's: `undo` reverts the last one. | M |
| F-JOB-1 | The global option `--progress ndjson` makes `reindex`, `reindex --embeddings`, `scan`, `covers`, `import` and `model install` write one JSON line `{"phase","done","total"}` to standard error (at most one per phase every 200 ms; the first and the last of a phase always come). Without it nothing is written. | M |
| F-JOB-2 | A reindex, a scan or an import that is stopped (SIGTERM, Ctrl-C) rolls its transaction back or keeps what is consistent, ends with a non-zero code and says `interrupted: true` in its JSON; the embeddings resume where they stopped. | M |
| F-JOB-3 | The web app starts these runs as jobs (chapter 8): one process per job, progress and a time left, a button to stop (SIGTERM, then SIGKILL), a history in memory, and locks: reindex, scan and import are exclusive and make the rpc writes answer "<job> running". | M |

## 8. Web App and Reader

The web interface is a Phoenix LiveView app in `web/` (ADR 0023). It reads the library only through `shelf rpc` and the long runs of shelf; it has no database of its own. `docs/web.md` describes how to run and configure it.

### 8.1 General

| ID | Requirement | Prio |
|---|---|---|
| F-APP-1 | The app reads its own `config.toml` (`/config/shelf-web/config.toml`, or the file named by `SHELF_WEB_CONFIG`); every key has an environment variable that wins over the file. It binds to `127.0.0.1:4000` by default. | M |
| F-APP-2 | An address that is not loopback needs a token (`server.token`, `SHELF_WEB_TOKEN`); the app refuses to start without one. The token comes as `?token=`, as a bearer token or from a login form, is kept as a digest in the session cookie and compared in constant time. | M |
| F-APP-3 | Files of the library (books, covers, article images) go out from the app with HTTP ranges (206, 416) and an ETag (304); the path comes from shelf and must lie inside the library. `?download=true` sends an attachment. | M |
| F-APP-4 | The app talks to shelf through a pool of `shelf rpc` processes (`rpc.pool_size`, `rpc.timeout_ms`); a process that hangs is killed and a new one starts; a mismatch of `protocol` is reported at the start. | M |
| F-APP-5 | The library view (grid or list, facets with their order, filter chips, sort, paging, page size) keeps its state in the address. The page size comes from `[ui] page_size` (1 to 100, default 20); the choice of a person (address, then the browser) wins. | M |
| F-APP-6 | Search (full text, semantic, hybrid; books or passages; everything or titles only) with the state in the address; a search field in every page. | M |
| F-APP-7 | The page of a book: details, status, rating, reading list, tags with suggestions, editing, and the tabs Description, Contents, Files, Similar books, Links, Highlights and notes, Manage. The open tab is in the address (`?tab=`). | M |
| F-APP-8 | Manage on the page of a book: links to other works, merging another work in, delete, export (Markdown, citations). | M |
| F-APP-9 | Files on the page of a book: add or replace a file (an upload goes through a temp file), move to another work or into a work of its own, delete, convert a PDF to EPUB, load details from the internet with a preview. | M |
| F-APP-10 | Reading list and Tags: the oldest first, mark as read, remove; the tag tree with rename, merge and delete. | S |
| F-APP-11 | Select books in the library and change them together with a preview (F-BLK-3); saved searches (F-SRC-8) in the filter panel. | S |
| F-APP-12 | New work from a file, with title, author, year and kind; add a paper by DOI or arXiv ID (F-PAP-8). | S |
| F-APP-13 | Review (merge into a book only after a second click) and Duplicates (identical files, different files of one book, probable pairs; keep, trash, split and merge only after a second click). | S |
| F-APP-14 | Organize with a preview and undo, the Dashboard (F-STA-3, F-APP-26), the health check Doctor (F-DOC-3). | S |
| F-APP-15 | Tools: start reindex, scan, covers, embeddings, import (a path on the server) and the install of the model as jobs; empty the trash after a second click; make cite keys; take over a BibTeX file with a preview; download the notes of all works. | S |
| F-APP-16 | The reader (8.3) and the notes panel next to it; the notes are kept through shelf. | M |
| F-APP-17 | The tab Highlights and notes on the page of a book and the page Highlights (F-ANN-10, F-ANN-9). | S |
| F-APP-18 | The place of the reader is also posted in a request that survives the page (CSRF token and access token), because the socket may be gone when a page is closed. | S |
| F-APP-19 | Responsive for desktop and tablet, light and dark mode. | M |
| F-APP-20 | Trash: the deletions in the trash, the newest first, each with its files; one click takes a deletion back (F-DUP-8). Emptying the trash for good stays on the Tools page (F-APP-15). | S |
| F-APP-20 | Keyboard control: `/` focuses the search, `j`/`k` moves through the books and results, `Enter` opens, `Escape` leaves. | S |
| F-APP-21 | The facets series and type, the year in the grid and the order of the facet values (F-SRC-6 and the filter `series:`) behave as before the app; they are part of the library view. | S |
| F-APP-22 | One container image holds shelf and the app; the library and the configuration are volumes (`docs/howto-docker.md`). | M |
| F-APP-23 | The tags are a folder tree in the sidebar of the library, in place of a flat facet: folders open and close, each has the number of works in and below it, a click shows one folder, "Untagged" the works without a tag. A folder is renamed (onto an existing name: merged after a second click) or deleted after a second click. | S |
| F-APP-24 | Topic lists (F-LST): the page "Reading list" shows the lists with their progress and makes new ones; a list has its own page (`/reading-list/{id}`) with the works in order, buttons to move them up and down, to mark them as read and to take them off, and to rename or delete the list (after a second click). The page of a work ticks its lists and makes a new one; the selected works of the library are added to a list together. | S |
| F-APP-25 | Send to Kindle: the page of a work sends its EPUB, else its PDF, and the tab Files a chosen one, by e-mail to the Kindle address over the SMTP server of the app's settings (`[kindle]`). Files up to 50 MB; no notes files, MOBI, AZW3 or articles. Without the settings there is no button; half a setup stops the start and names the keys. The server's certificate is checked. | C |
| F-APP-26 | Dashboard (`/stats`): the counts of F-STA-4 as bar and column charts; authors also by the number of their works (1, 2, 3–5, 6–10, 11 or more). Every bar is a link that adds a filter: the whole dashboard counts the works that pass, they are listed below with pages, and the selection opens in the library. Years zoom from the decade to the year, tags folder by folder. The filters are in the address and are taken off one by one or all at once. | S |
| F-APP-27 | Upload to Drive: the page of a work copies its preferred book file (EPUB, else PDF, else the first), and the tab Files any file, into a folder of a cloud remote with the person's own `rclone` (`drive.remote`, e.g. `gdrive:Books`). The file keeps its path inside the library; a second upload replaces it. The app holds no cloud credentials. Without the setting there is no button; a value that is no rclone remote stops the start and names the key. | C |
| F-APP-28 | Review: the page of a work has the tab "Review" with a text field for Markdown and a preview; "Save" stores it through `reviews.save`, an empty text removes it. The preview goes through the scrubber of the app (ADR 0023). | S |
| F-APP-29 | New work without a file: the dialog "New work" has the field "Web address" (F-GRP-11). With an address and no file the work is made through `works.create` with `url` (the title is needed); an address next to a file is refused by shelf. The page of a work that has a `sourceUrl` offers the link "Open online" (a new tab); a work without a file has no "Read" button. | M |
| F-APP-30 | Web links on the page of a work: the tab "Links" has the section "Web links" with the addresses of the work and their notes (F-LNK-8). An address opens in a new tab; a note is changed, a web link is removed, and a form adds an address with an optional note. The count in the name of the tab counts the linked works and the web links. | M |

### 8.2 Views

The views of the table below are the pages of the app (F-APP-5 to F-APP-17). Until M25 the requirements F-WEB-1 to F-WEB-9 described the old interface of `shelf serve`; the app has taken them over: F-WEB-6 is F-APP-5, F-WEB-7 to F-WEB-9 are F-APP-21, F-WEB-5 is F-APP-20, F-WEB-4 is F-APP-19.

| View | Content | Prio |
|---|---|---|
| **Library** | Grid (covers, with title, author and year; F-APP-21) or list; the tag tree (F-APP-23), faceted filters for author, publisher, language, year, format, reading status, series, type (F-APP-21); sorting; paging with page numbers and a page size (F-APP-5) | M |
| **Search** | One search field with a Full text / Semantic / Hybrid toggle and an Everything / Titles only scope toggle; hits with snippet and jump into the reader at the location | M |
| **Work details** | Metadata (editable), formats, tags, similar books, merge another work into this one (F-GRP-4), add a file or a new version (F-GRP-7), move a file to another work (F-GRP-8), delete a file or the work (F-DUP-7), load details from the internet with preview and "Take over" (F-IMP-6), "Read" and "Download" buttons | M |
| **Tags** | Tag tree, rename, merge and delete via UI | S |
| **Duplicates** | Side-by-side comparison of candidates with actions "keep", "move to trash", "not a duplicate"; for probable pairs also "merge the other into this one" (F-GRP-4); for different files of one book also "split into own work" (F-GRP-4) | M |
| **Review** | Confirm or correct uncertain assignments | S |
| **Organize** | Diff preview of the organization pattern, execute, undo | S |

### 8.3 Reader

| ID | Requirement | Prio |
|---|---|---|
| F-RDR-1 | PDF reader based on **PDF.js**: page navigation, zoom, text search, table of contents (outline). | M |
| F-RDR-2 | EPUB reader based on **foliate-js**: reflow, font size, theme, table of contents, text search. | M |
| F-RDR-3 | Deep links to locations (`/read/{fileId}#page=42` or `#cfi=...`). Search hits jump directly there. | M |
| F-RDR-4 | Reading progress is saved per file in `book.json` and resumed on opening. Writes are debounced (e.g. at most every 30 s and on closing the reader). | S |
| F-RDR-5 | If a work has multiple formats, the preferred format for the reader is configurable (default: EPUB). | S |
| F-RDR-6 | Bookmarks: a person sets a bookmark at the place of the reader (a PDF page or an EPUB position), with an optional label, and removes it again. A place has at most one bookmark. Bookmarks are kept in `annotations.json` as an annotation of the kind `bookmark`, are listed in the reader and on the work page, and are available as `shelf notes bookmark`, in the Markdown export and as the MCP tool `add_bookmark` (not with `mcp.read_only`). | S |
| F-RDR-7 | Page layout of the EPUB reader: a person chooses to read in pages or in one continuous scroll, with one page or two pages side by side, and the width of the text column (narrow, medium, wide). The choice applies at once, keeps the place in the book and does not change the book file. | S |
| F-RDR-8 | Turning pages of the EPUB reader without the buttons: Space and the arrow keys right and down turn to the next page, left and up to the previous one, and the mouse wheel turns one page per gesture (a gesture ends after 150 ms without a wheel event). In a book that runs from right to left the arrow keys left and right are swapped. In the continuous scroll Space, left and right move by one screen; up, down and the wheel scroll as usual. Text fields, focused buttons, keys with a modifier and the zoom (Ctrl and wheel) keep their meaning. | S |
| F-STA-1 | Setting a work to **read** (web app, `shelf edit --status read`, rpc, an edit by MCP-free paths alike) records the date in `book.json` as `finishedAt` (UTC, to the second; `schema` stays 1). A work that is read already keeps its date; leaving read takes the date away; a merge keeps the later date. Works that were read before this field have no date. | S |
| F-STA-2 | `shelf stats`, the rpc method `stats` and the read-only MCP tool `get_stats` also tell what was read: the works set to read per month, how many are read without a date, the works being read and the works a reader last moved in (each newest first, at most 10, with the day). Counted from the index; nothing is asked online. | S |
| F-STA-3 | The dashboard of the web app (`/stats`, in the main navigation, F-APP-26) also shows what was read while nothing is filtered: the works finished per month as bars (from the first to the last month with a work, months without one as 0, at most the latest 24), the works being read and the works read lately, each linking to the work, and a note on works read without a date. A library without anything read says what to do. | S |
| F-STA-4 | rpc `stats.overview` counts the works that pass a filter query: files and bytes; works per format, year, author, publisher, language (by its first part, as `lang:` finds them), reading status, type and tag folder (with what is below it); and the works without tags, year, author ("Unknown Author" is none), language or publisher. No list is cut off, and every count is the number of works that the filter of its value finds. | S |
| F-ANN-1 | In the reader a person selects text and creates a **highlight** with a color. Highlights are drawn again when the file is opened. EPUB first, PDF second. | S |
| F-ANN-2 | A highlight or a whole file can carry a **note in Markdown**. A note without a place in the text (a note for the file) is possible. | S |
| F-ANN-3 | Highlights and notes are stored in `annotations.json` next to `book.json` (source of truth, same atomic writes). The index mirrors them and `shelf reindex` restores the mirror. They move with the work on organize, merge and split. | S |
| F-ANN-4 | The web UI lists the highlights and notes in the reader and on the work page. Notes are shown as rendered Markdown and are edited in the reader and on the work page. | S |
| F-ANN-5 | Notes and highlighted text are searchable (full text); a hit links to the place in the reader. | S |
| F-ANN-6 | CLI `shelf notes list/add/rm/export` and MCP tools `get_annotations` (always) and `add_note` (not with `mcp.read_only`). | S |
| F-ANN-7 | A work can be exported as **one Markdown file** with its metadata (YAML front matter), highlights and notes. The file is named `<cite key>.md`; a work without a cite key is not exported. Available as `shelf notes export <work> [--out <folder>]` and as a download on the work page (`GET /api/v1/works/{id}/export.md`). | S |
| F-ANN-8 | A selected passage can be copied as a **quote with its citation**: a Markdown block quote followed by a Pandoc citation with the place, `[@alander2021event, p. 12]` (`sec. 3` for an EPUB section; no place for a locator that is none of both). The work needs a cite key. Available as the button "Copy as quote" in the reader (the text comes from `POST /api/v1/files/{id}/quote`, so that all surfaces quote alike), `shelf cite <work> <quote> [--locator] [--file] [--bibtex]` and the read-only MCP tool `cite_passage`. The result also holds the BibTeX entry of the work. Nothing is stored. | S |
| F-ANN-9 | The highlights and notes of **many works** are exported at once. `shelf notes export --all [--query "<search>"] [--format markdown\|readwise-csv] [--out <path>]`, REST `GET /api/v1/annotations/export?format=…[&q=…]`. `markdown` (default) writes one `<cite key>.md` per work as in F-ANN-7 (the files open as an Obsidian vault; `--out` is a folder and is required); works without a cite key are left out and named. `readwise-csv` is one CSV in the Readwise import layout (`Highlight,Title,Author,URL,Note,Location,Location Type,Date`) with one row per highlight and per note, no bookmarks; it needs no cite key and goes to standard output or `--out <file>`. Over REST, `markdown` is one file with the works one after the other (works without a cite key are left out and counted in the header `X-Shelf-Skipped`). Nothing is written when the format or the arguments are wrong. The view "Highlights" (`/highlights`) offers both downloads. | S |
| F-ANN-10 | **Resurface:** a few highlights of the library for a day. `shelf notes resurface [--count N] [--date YYYY-MM-DD]` (default 3 and today), REST `GET /api/v1/annotations/resurface`, read-only MCP tool `resurface_highlights`. Only highlights with a quote are picked (no bookmarks, no loose notes); each comes with its work, place and note. The pick is deterministic per date, so the same day gives the same highlights; a count below 1 or a date that is not a date is refused. The view "Highlights" (`/highlights`, main navigation) shows today's highlights with the rendered note, the work and a link to the place in the reader. | S |

## 9. Non-Functional Requirements

### 9.1 Performance

Reference: 10,000 works, approx. 15,000 files, Apple M-series or a current x64 laptop.

| Metric | Target value |
|---|---|
| CLI cold start to output | < 150 ms |
| Metadata/full-text search (p95) | < 100 ms |
| Semantic search, work level (p95) | < 300 ms incl. query embedding |
| Semantic search, chunk level (p95) | < 800 ms |
| Incremental scan without changes | < 3 s |
| Initial indexing of metadata + full text | < 15 min |
| Initial indexing of embeddings (CPU) | Background job; goal < 6 h, resumable at any time |
| Web app: load library view | < 500 ms (the first list is one rpc call, `works.browse`) |
| Idle RAM (`shelf rpc` of the web app) | < 200 MB per process |

### 9.2 Platform and Operation

- Self-contained single-file binaries for `osx-arm64` and `linux-x64`. `osx-x64` and `linux-arm64` are not supported.
- CLI, `shelf rpc`, and the MCP server (stdio and HTTP) ship as **one** binary (decision Q2); the web app is a second program that starts it (one container image holds both, F-APP-22). Native AOT is the goal; if a required library is not AOT-compatible, ReadyToRun is the fallback.
- No external services (no Python, no Docker, no vector DB) at runtime.
- The embedding model is downloaded once on first need and stored in `.shelf/models/`. Offline installation is possible via `shelf model install <path>`.
- Configuration: `~/.config/shelf/config.toml` (XDG) for global, `<root>/.shelf/config.toml` per library.
- Distribution via GitHub Releases and a Homebrew tap. Optionally also as a `dotnet tool`.

### 9.3 Data Safety and Robustness

- No file access outside the root folder, except during an explicit import.
- All file operations run transactionally via the journal so that recovery after a crash is possible.
- The library remains fully usable without `shelf`: readable folders and readable `book.json`.
- Write access to the SQLite database in WAL mode. CLI, web, and MCP can run in parallel.
- A library is used on one machine only (decision Q6). Sync via iCloud, Syncthing, or similar is not supported.

### 9.4 Privacy

- No telemetry.
- Network access only for the model download, the optional, explicitly triggered online metadata lookup (`shelf enrich`: ISBN, title and author of one work go to Open Library and Google Books), the explicitly triggered `rclone` call of `shelf import --from` (shelf itself opens no connection for it), the explicitly triggered "Send to Kindle" of the web app (the file and the title of one work go to the configured SMTP server and on to Amazon, F-APP-25) and the explicitly triggered "Upload to Drive" of the web app (one file, with its path inside the library, goes through `rclone` to the configured remote, F-APP-27).

## 10. Architecture

```
┌─────────────┐  ┌──────────────┐  ┌───────────────────┐
│  CLI        │  │  MCP server  │  │  Web (ASP.NET)    │
│  (Spectre)  │  │  (C# MCP SDK)│  │  API + SPA assets │
└──────┬──────┘  └──────┬───────┘  └─────────┬─────────┘
       └────────────────┼────────────────────┘
                 ┌──────▼──────┐
                 │ Shelf.Core  │  Use cases, domain model
                 └──────┬──────┘
   ┌──────────┬─────────┼──────────┬──────────────┐
   ▼          ▼         ▼          ▼              ▼
 Extract   Index      Vector     Organize      Dedupe
 (EPUB,    (SQLite    (ONNX +    (Pattern,     (Hash,
  PDF)      FTS5)     sqlite-vec) Journal)     SimHash)
```

### 10.1 Project Structure (Proposal)

```
src/
  Shelf.Core/          Domain, use cases, query language
  Shelf.Extraction/    EPUB/PDF parsing, metadata, text, cover
  Shelf.Index/         SQLite, FTS5, migrations
  Shelf.Semantic/      Tokenizer, ONNX embeddings, sqlite-vec, chunking
  Shelf.Organize/      Pattern engine, journal, undo
  Shelf.Cli/           Entry point, commands
  Shelf.Mcp/           MCP tools
  Shelf.Rpc/           `shelf rpc`: NDJSON methods for the web app
  Shelf.Mcp.Http/      MCP over Streamable HTTP (ASP.NET Core Minimal APIs)
web/                   The web app (Phoenix LiveView): lib/, assets/ (readers), test/features (Cabbage)
tests/
  Shelf.Specs/         BDD feature files (Reqnroll) and step definitions
  Shelf.*.Tests/       Unit tests
  fixtures/            Sample EPUBs/PDFs (public domain)
```

### 10.2 Technology Candidates

The candidates must be checked for license and maintenance status before the project starts.

| Area | Candidate |
|---|---|
| Runtime | .NET 10 (LTS) |
| CLI | Spectre.Console.Cli or System.CommandLine |
| EPUB | VersOne.Epub |
| PDF text/metadata | UglyToad.PdfPig |
| PDF cover rendering | PDFium binding (e.g. PDFtoImage) |
| Database | Microsoft.Data.Sqlite + FTS5 |
| Vector search | sqlite-vec (native extension, shipped per platform) |
| Embeddings | Microsoft.ML.OnnxRuntime + tokenizer (Microsoft.ML.Tokenizers) |
| MCP | Official ModelContextProtocol C# SDK |
| MCP over HTTP | ASP.NET Core Minimal APIs (`Shelf.Mcp.Http`, only `/mcp`) |
| rpc | NDJSON on standard input and output (`Shelf.Rpc`, `docs/rpc.md`) |
| Web app | Elixir, Phoenix 1.8 and LiveView 1.2 in `web/` (ADR 0023): one process pool of `shelf rpc`, jobs as ports; the readers are JS hooks (foliate-js, pdf.js); Tailwind and daisyUI. Node.js only for `npm ci` of the reader libraries at image build (F-APP-22) |
| PDF reader | PDF.js (Apache 2.0) |
| EPUB reader | foliate-js (MIT) |
| Logging | Microsoft.Extensions.Logging, output to stderr (important for MCP stdio) |
| BDD | Reqnroll (Gherkin feature files in English; process rules in `CLAUDE.md`) |

### 10.3 Database Schema (Core)

```
works(id, title, title_norm, subtitle, authors_json, author_sort, language,
      year, isbn13, publisher, series, series_index, edition, description,
      rating, read_status, cover_path, dir_path, added_at, finished_at, updated_at)
files(id, work_id, format, rel_path, size, sha256, mtime, page_count,
      simhash, text_status, embed_status)
tags(id, path)               -- hierarchical, e.g. "architektur/ddd"
work_tags(work_id, tag_id)
chunks(id, file_id, ordinal, locator, text)   -- locator = page or CFI
works_fts  (FTS5: title, subtitle, authors, description, tags)
chunks_fts (FTS5: text)
vec_works  (sqlite-vec: work_id, embedding)
vec_chunks (sqlite-vec: chunk_id, embedding)
dupe_ignores(a_id, b_id)                      -- mirrored from book.json
review_queue(id, kind, payload_json, created_at) -- mirrored from .shelf/review.json
reading_progress(file_id, locator, updated_at) -- mirrored from book.json
annotations(id, work_id, file_id, kind, locator, quote, color, note, created_at, updated_at) -- mirrored from annotations.json
annotations_fts (FTS5: quote, note)
work_refs(work_id, position, doi, title, year, author, unstructured) -- mirrored from references.json (F-PAP-11)
```

### 10.4 `book.json` (Sidecar)

```json
{
  "schema": 1,
  "id": "01J9Z3K…",
  "title": "Designing Data-Intensive Applications",
  "authors": ["Martin Kleppmann"],
  "language": "en",
  "year": 2017,
  "isbn13": "9781449373320",
  "publisher": "O'Reilly",
  "tags": ["architektur/verteilte-systeme", "datenbanken"],
  "rating": 5,
  "readStatus": "read",
  "finishedAt": "2026-10-12T19:04:00Z",
  "readingList": "2026-10-01T08:00:00Z",
  "files": [
    {
      "name": "Designing Data-Intensive Applications.epub",
      "progress": { "locator": "epubcfi(/6/14!/4/2/10)", "updatedAt": "2026-10-12T19:04:00Z" }
    },
    {
      "name": "Designing Data-Intensive Applications.pdf",
      "progress": { "locator": "page=212", "updatedAt": "2026-09-30T08:12:00Z" }
    }
  ],
  "notDuplicates": {
    "works": ["01J8XQ2…"],
    "files": [["Designing Data-Intensive Applications.epub",
               "Designing Data-Intensive Applications (1).epub"]]
  },
  "related": ["01J7AB1…"]
}
```

`related` (F-GRP-5, added in M2) lists the works that are another edition of this one. It is optional (left out when empty), written on both works, and `schema` stays 1: a shelf that does not know the field keeps it as an unknown field.

## 11. Milestones

| Phase | Content | Result |
|---|---|---|
| **M1 – Foundation** | Data model, sidecars, EPUB/PDF extraction, scan/import, grouping, FTS search, basic CLI commands | Usable CLI for import and search |
| **M2 – Order** | Pattern engine, `organize` with dry run/journal/undo, tags, exact duplicates | Library is sorted and tagged |
| **M3 – Semantics & MCP** | Chunking, embeddings, sqlite-vec, hybrid search, MCP server | AI assistant can use the library |
| **M4 – Web** | API, library/search/detail views, PDF and EPUB reader with deep links | Complete UI |
| **M5 – Polish** | Fuzzy duplicates, review queue in UI, similar books, reading progress, Homebrew release | Release 1.0 |

## 12. Acceptance Criteria (Selection)

1. A folder with 500 mixed files, including 100 works as EPUB + PDF, is imported. At least 95 % of the format pairs are correctly merged into one work, and there are **no** incorrect automatic merges.
2. `shelf organize --apply` followed by `shelf undo` restores the exact initial state (verified by hash comparison).
3. After deleting `.shelf/index.db`, `shelf reindex` restores all metadata and tags from the sidecars.
4. The semantic search "Bücher über Messaging zwischen Microservices" returns the expected technical books in the top 5 in a test library, even with a German query and an English book.
5. Clicking a search hit in the web UI opens the reader at the location (PDF page or EPUB CFI).
6. Claude Desktop can call `search_books`, `semantic_search`, and `read_passage` via MCP without log output disturbing the stdio protocol.
7. All performance targets from 9.1 are met on the reference hardware.

## 13. Open Questions and Decisions

### 13.1 Decisions

| # | Question | Decision |
|---|---|---|
| Q2 | One binary or two? | **One binary** for CLI, rpc server and MCP server. Since M25 the web host is not part of it: the web app is a separate program that starts this binary (ADR 0023). |
| Q3 | Embedding model | Start with **multilingual-e5-small**. The model stays replaceable (F-SEM-8); bge-m3 can be evaluated later. |
| Q4 | Work ID | **ULID**, generated once on import and stored in `book.json`. It never changes. |
| Q5 | Annotations/highlights | **Added after 1.0** (F-ANN-1 to F-ANN-6): a separate sidecar `annotations.json` per work, mirrored in the index; EPUB before PDF; notes in Markdown. See [ADR 0018](adr/0018-annotations.md). |
| Q6 | Sync scenario | **No sync.** A library is used on one machine only. |
| Q7 | Scanned PDFs without a text layer | **Ignore.** Such files are tracked with metadata only; no OCR. This holds for notes files (F-NOTEF-3) too: handwriting in a PDF without a text layer is kept and shown, not searched. |
| Q1 | Frontend technology | **Phoenix LiveView** since M25 (ADR 0023, decided 2026-11 by the project owner). Before: Svelte 5 + Vite + TypeScript against a REST API embedded in the binary (decided 2026-10-17; ADRs 0007, 0009, 0015, 0016 and 0017 describe that stack and are superseded). The app is a separate program in `web/`; shelf has no web server except MCP over HTTP. |

### 13.2 Open

| # | Topic | Question |
|---|---|---|
| Q8 | ONNX Runtime on `osx-x64` | **Obsolete.** `osx-x64` is not a supported platform (9.2), so the missing `osx-x64` native in `Microsoft.ML.OnnxRuntime` since 1.24.1 does not matter. See [ADR 0001](adr/0001-dependency-licenses-and-maintenance.md). |

## 14. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Poor metadata in PDFs | Incorrect grouping and sorting | Confidence scores, review queue, file-name heuristic, ISBN search in text |
| sqlite-vec as a native dependency | Build/distribution effort per platform | Prebuilt binaries in the package; fallback: brute-force cosine in C# (fast enough at 10k works) |
| Initial embedding indexing takes long | Poor first experience | Background job, work level first, chunks afterwards, resumable |
| Native AOT incompatible with libraries | Slower CLI start | Early AOT spike in M0 (incl. ASP.NET Core Minimal APIs, MCP SDK, ONNX Runtime); ReadyToRun if necessary |
