using System.Text.Json.Serialization;
using Shelf.Core.Model;

namespace Shelf.Library;

// Every member is always written, null included, so the output schema that the SDK derives (all members required, nullable
// ones typed with "null") is true for what is sent (ADR 0006, pitfall 2).

/// <summary>A place in a file where something was found, as <c>read_passage</c> wants it as <c>location</c>.</summary>
public sealed record PassageRef(string File, string Format, string Location, string Where, string Snippet);

public sealed record BookSummary(
    string Id,
    string Title,
    string[] Authors,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Language,
    string[] Formats,
    double Score,
    PassageRef[] Passages);

public sealed record SearchBooksResult(string Query, int Total, BookSummary[] Results);

/// <summary>Where a person stopped reading a file (F-RDR-4): <c>page=N</c> for a PDF, an <c>epubcfi(...)</c> for an EPUB.</summary>
/// <param name="UpdatedAt">UTC, as <c>yyyy-MM-ddTHH:mm:ssZ</c>.</param>
public sealed record ReadingPosition(string Locator, string UpdatedAt);

/// <summary>The marked text of a highlight with some text before and after it.</summary>
public sealed record AnnotationQuoteView(
    string Exact,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Prefix,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Suffix);

/// <summary>A highlight or a note of a file (F-ANN-1, F-ANN-2). <c>File</c> is the ID of the file (see <c>FileIds</c>); times are UTC, <c>yyyy-MM-ddTHH:mm:ssZ</c>.</summary>
public sealed record AnnotationView(
    string Id,
    string File,
    string Kind,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Locator,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] AnnotationQuoteView? Quote,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Color,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note,
    string CreatedAt,
    string UpdatedAt,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] double[][]? Rects = null);

/// <summary>
/// A passage as a quote (F-ANN-8): <paramref name="Text"/> is the Markdown block quote with the citation, <paramref name="Place"/> the
/// place for people ("page 12") or null, <paramref name="Bibtex"/> the entry of the work.
/// </summary>
public sealed record PassageCitation(
    string Id,
    string CiteKey,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Place,
    string Text,
    string Bibtex);

public sealed record StatusCounts(int Unread, int Reading, int Read);

public sealed record FormatCount(string Format, int Files, long Bytes);

public sealed record LanguageCount(string Language, int Works);

/// <summary>The works set to read in a month, <c>2026-10</c> (F-STA-1).</summary>
public sealed record MonthCount(string Month, int Works);

/// <summary>A work and when a reader last moved in one of its files, <c>yyyy-MM-ddTHH:mm:ssZ</c>, or null.</summary>
public sealed record ReadingItem(
    string Id,
    string Title,
    string Status,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? LastReadAt);

/// <summary>
/// The library in numbers and what was read (F-STA-2). <paramref name="FinishedByMonth"/> is oldest first and holds only months in which
/// a work was set to read; <paramref name="ReadWithoutDate"/> counts works that are read but were set to read before shelf kept the
/// date. <paramref name="Reading"/> are the works being read, <paramref name="Recent"/> the works a reader moved in last, each newest
/// first and at most 10.
/// </summary>
public sealed record StatsResult(
    int Works,
    int Files,
    long Bytes,
    int Authors,
    int Tags,
    StatusCounts ReadStatus,
    FormatCount[] Formats,
    LanguageCount[] Languages,
    int ReadWithoutDate,
    MonthCount[] FinishedByMonth,
    ReadingItem[] Reading,
    ReadingItem[] Recent);

/// <summary>A value of the overview and the number of works that have it.</summary>
public sealed record ValueCount(string Value, int Count);

/// <summary>The works of the selection that lack a detail.</summary>
public sealed record MissingCounts(int Tags, int Year, int Author, int Language, int Publisher);

/// <summary>
/// The works that pass a filter, counted (F-STA-4). Every count is the number of works that the filter of its value finds.
/// Nothing is cut off. <paramref name="Tags"/> are all folders, each with the works in and below it.
/// </summary>
public sealed record OverviewResult(
    int Total,
    int Files,
    long Bytes,
    ValueCount[] Formats,
    ValueCount[] Years,
    ValueCount[] Authors,
    ValueCount[] Publishers,
    ValueCount[] Languages,
    ValueCount[] Statuses,
    ValueCount[] Types,
    ValueCount[] Tags,
    MissingCounts Without);

/// <summary>The work in the library that a reference points to.</summary>
public sealed record ReferencedWorkView(string Id, string Title);

/// <summary>An entry of the reference list of a paper (F-PAP-11); <paramref name="Work"/> is the work of the library with this DOI, or null.</summary>
public sealed record ReferenceItem(
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Doi,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Title,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Author,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Unstructured,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] ReferencedWorkView? Work);

/// <summary>A work of the library that lists the paper in its references (F-PAP-12).</summary>
public sealed record CitedByItem(
    string Id,
    string Title,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year);

/// <summary>
/// The references of a work as they were loaded, with the works of the library they point to, and the works of the library that cite
/// the work (F-PAP-11, F-PAP-12). <paramref name="Doi"/> is the DOI of the work: without one a list cannot be loaded. <paramref name="Source"/> and <paramref name="FetchedAt"/> are null until a list was loaded.
/// </summary>
public sealed record ReferencesResult(
    string Id,
    string Title,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Doi,
    int Total,
    int InLibrary,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Source,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? FetchedAt,
    ReferenceItem[] References,
    CitedByItem[] CitedBy);

/// <summary>What the source lists for a paper and whether it was stored (F-PAP-11).</summary>
public sealed record ReferencesFetchResult(string Id, string Title, string Source, int Total, int WithDoi, int InLibrary, bool Applied);

/// <summary>A work as a Markdown file: the name (the cite key) and the text.</summary>
public sealed record MarkdownExport(string FileName, string Content);

/// <summary>
/// The citations of works (F-PAP-5): the format (<c>bibtex</c>, <c>csl-json</c> or <c>ris</c>), the text, how many works it holds,
/// the titles of the works left out because they have no cite key, and the file name for a download.
/// </summary>
public sealed record CitationsExport(string Format, string Content, int Works, string[] Skipped, string FileName);

/// <summary>One field that a bulk edit changes: the value before and after, null for none (F-BLK-3).</summary>
public sealed record BulkEditField(
    string Field,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? From,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? To);

/// <summary>A work that a bulk edit changes.</summary>
public sealed record BulkEditWork(string Id, string Title, BulkEditField[] Changes);

/// <summary>What a bulk edit did (<paramref name="Applied"/>) or would do: the works found and the works that change.</summary>
public sealed record BulkEditResult(bool Applied, int Matched, int Changed, BulkEditWork[] Works);

/// <summary>A saved search (F-SRC-8): its name and its query.</summary>
public sealed record SavedSearchItem(string Name, string Query);

/// <summary>The saved searches of the library, in the order they were saved.</summary>
public sealed record SavedSearchList(SavedSearchItem[] Searches);

/// <summary>One file of a bulk export of highlights and notes (F-ANN-9).</summary>
public sealed record NotesExportFile(string FileName, string Content);

/// <summary>
/// The highlights and notes of many works (F-ANN-9): <c>markdown</c> has one file per work, <c>readwise-csv</c> one file.
/// <paramref name="Skipped"/> names the works left out because they have no cite key.
/// </summary>
public sealed record NotesBulkExport(string Format, int Works, string[] Skipped, NotesExportFile[] Files);

/// <summary>A highlight that comes back (F-ANN-10), with its work and its place.</summary>
public sealed record ResurfacedHighlight(
    string Id,
    string Work,
    string Title,
    string[] Authors,
    string File,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Locator,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Place,
    string Quote,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Color,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note,
    string CreatedAt);

/// <summary>The highlights of a day (<c>yyyy-MM-dd</c>).</summary>
public sealed record ResurfaceResult(string Date, ResurfacedHighlight[] Highlights);

/// <summary>The highlights and notes of a work.</summary>
public sealed record AnnotationList(string Id, string Title, AnnotationView[] Annotations);

/// <summary>What a person gives for a new annotation; the service checks it.</summary>
public sealed record AnnotationDraft(string? Kind, string? Locator, string? QuoteExact, string? QuotePrefix, string? QuoteSuffix, string? Color, string? Note, double[][]? Rects = null);

/// <summary>A change of the note or the color of an annotation; a field that was not given stays as it is (null clears the note).</summary>
public sealed record AnnotationChanges(bool NoteGiven, string? Note, bool ColorGiven, string? Color);

public sealed record BookFile(
    string Name,
    string Format,
    long SizeBytes,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Pages,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] ReadingPosition? Progress = null,
    string Role = "book");

public sealed record TocItem(
    string Title,
    int Level,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Location);

public sealed record BookDetails(
    string Id,
    string Title,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Subtitle,
    string[] Authors,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Language,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Isbn13,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Publisher,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Series,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] double? SeriesIndex,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Edition,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? CiteKey,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Description,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Rating,
    string[] Tags,
    string ReadStatus,
    bool OnReadingList,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? ReadingListAt,
    BookFile[] Files,
    TocItem[] Toc,
    string? SourceUrl = null);

/// <summary>What putting a work on the reading list or taking it off did. <paramref name="Changed"/> is false when the work was in that state already (F-RLS-1).</summary>
/// <param name="ReadingListAt">When the work was put on the list, <c>yyyy-MM-ddTHH:mm:ssZ</c>; null when it is not on the list.</param>
public sealed record ReadingListChange(
    string Id,
    string Title,
    bool OnReadingList,
    bool Changed,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? ReadingListAt,
    string? List = null);

/// <summary>A work on the reading list.</summary>
public sealed record ReadingListItem(
    string Id,
    string Title,
    string[] Authors,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    string[] Formats,
    string ReadStatus,
    string ReadingListAt);

/// <summary>The reading list, the work put on it first at the top (F-RLS-6), or a topic list in its order (F-LST-8).</summary>
/// <param name="List">The name of the topic list; null for the general reading list.</param>
/// <param name="Read">How many works of a topic list are read.</param>
public sealed record ReadingListResult(int Total, ReadingListItem[] Works, string? List = null, int? Read = null);

/// <summary>A topic list with its progress (F-LST-4).</summary>
public sealed record TopicListSummary(string Id, string Name, int Total, int Read);

public sealed record TopicListsResult(int Total, TopicListSummary[] Lists);

/// <param name="Changed">How many works were put on the list or taken off.</param>
public sealed record TopicListChange(string Id, string Name, int Total, int Read, int Changed);

/// <summary>A topic list a work is on.</summary>
public sealed record TopicListRef(string Id, string Name);

public sealed record PassageText(string Id, string File, string Location, string Where, string Text, int Offset, int TotalChars, bool Truncated);

/// <summary>A work, or a passage of a work (<paramref name="Passage"/>), found by meaning. <paramref name="Score"/>: 1 is the same, higher is nearer.</summary>
public sealed record SemanticItem(
    string Id,
    string Title,
    string[] Authors,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Language,
    string[] Formats,
    double Score,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] PassageRef? Passage);

public sealed record SemanticSearchResult(
    string Query,
    string Level,
    string Mode,
    int Total,
    int PendingFiles,
    int WorksWithoutEmbedding,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note,
    SemanticItem[] Results);

/// <summary>A passage that fits a question (F-SEM-11): its text, its work, its place and, with a cite key, the citation.</summary>
public sealed record FoundPassage(
    string WorkId,
    string Title,
    string[] Authors,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? CiteKey,
    string File,
    string Location,
    string Where,
    string Text,
    bool Truncated,
    double Score,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Citation);

/// <summary>The passages for a question, best first. <paramref name="Mode"/> is <c>hybrid</c> or <c>semantic</c>.</summary>
public sealed record FindPassagesResult(
    string Query,
    string Mode,
    int Total,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note,
    FoundPassage[] Passages);

/// <summary>The works most like the work <paramref name="Id"/> (F-SEM-6), best first, without the work itself.</summary>
public sealed record SimilarBooksResult(
    string Id,
    string Title,
    int Total,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note,
    SemanticItem[] Results);

/// <summary>A tag that the works most like a work carry (F-TAG-6): in how many of them, and their share of the similarity (0 to 1).</summary>
public sealed record TagSuggestionItem(string Tag, int Works, double Score);

/// <summary>The tags that the works most like the work <paramref name="Id"/> carry and the work does not, best first (F-TAG-6).</summary>
public sealed record TagSuggestionsResult(
    string Id,
    string Title,
    int Total,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note,
    TagSuggestionItem[] Suggestions);

/// <summary>The tags of a work after they were set, and how many were added and removed.</summary>
/// <summary>The cite key that author, year and title of a work suggest; null if the first author is not known.</summary>
public sealed record CiteKeySuggestion(string Id, [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? CiteKey);

public sealed record TagSetResult(string Id, string[] Tags, int Added, int Removed);

/// <summary>What a duplicate action did: files moved to the trash, and works that were left without a file and went along.</summary>
public sealed record DuplicateOutcome(int Trashed, string[] WorksRemoved);

/// <summary>A file that was split off its work: the work it came from, the work it became, its name and the folder of the new work (relative to the library).</summary>
public sealed record SplitOutcome(string Work, string NewWork, string File, string Folder);

/// <summary>A merge of two works: the work that stays, the work that went into it, the files that moved and the folder of the merged work when it still holds files that shelf does not know.</summary>
/// <summary>What deleting a file or a work did: the files moved to the trash, and whether the work went along.</summary>
public sealed record DeleteOutcome(string Work, int Trashed, string[] Files, bool WorkRemoved);

public sealed record MergeOutcome(string Id, string Merged, int MovedFiles, string? LeftoverFolder);

public sealed record TagChange(string Id, string Title, string[] Tags, int Changed);

public sealed record TagNode(string Name, string Path, int Works, int Direct, TagNode[] Children);

/// <param name="Untagged">The works without a tag (F-TAG-9).</param>
public sealed record TagTree(int Tags, int Untagged, TagNode[] Roots);

public sealed record DuplicateEntry(string Id, string Title, string Path, long SizeBytes, [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Pages);

public sealed record DuplicateSet(string Kind, string Format, DuplicateEntry[] Files, int Keep);

public sealed record DuplicatesResult(int Total, DuplicateSet[] Sets);

/// <param name="Folder">The folder of the work, library-relative.</param>
public sealed record ProbableEntry(string Id, string Title, string[] Authors, string Folder);

/// <param name="Hamming">Distance of the text fingerprints; null if the texts are not that close (or a work has no text).</param>
/// <param name="Cosine">Similarity of the vectors of the works; null if it is below the threshold or the library has no embeddings.</param>
public sealed record ProbablePair(
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Hamming,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] double? Cosine,
    ProbableEntry A,
    ProbableEntry B);

/// <param name="Note">What is missing for the comparison of the vectors (no embeddings yet), or null.</param>
public sealed record ProbablePairsResult(int Total, [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note, ProbablePair[] Pairs);

public sealed record PlannedMove(string Id, string From, string To);

public sealed record SkippedMove(string Id, string From, string To, string Reason);

public sealed record OrganizationProposal(string Pattern, int Files, int Works, int Unchanged, bool Truncated, PlannedMove[] Moves, SkippedMove[] Collisions);

/// <summary>A file of the library, found by its ID: where it is and what a server needs to send it.</summary>
/// <param name="Path">The full path.</param>
public sealed record FileLocation(Ulid Work, string Title, string Name, string Format, string Path, long Size, DateTime LastWriteUtc);

/// <summary>What renaming or merging a tag did: the names, and the number of works whose tags changed (F-TAG-4).</summary>
public sealed record TagMoveResult(string From, string To, int Changed);

/// <summary>What deleting a tag did (F-TAG-7).</summary>
public sealed record TagDeleteResult(string Tag, int Changed);

/// <summary>A work that an uncertain file may belong to; <paramref name="Title"/> is null when the index does not know the work.</summary>
public sealed record ReviewCandidateItem(
    string Work,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Title,
    double Confidence,
    string[] Signals);

/// <summary>One thing that needs a decision (F-IMP-7): <paramref name="Kind"/> is grouping, extraction-error or weak-metadata.</summary>
public sealed record ReviewItem(
    string Id,
    string Kind,
    string CreatedAt,
    string Message,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? File,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Work,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? WorkTitle,
    ReviewCandidateItem[] Candidates);

public sealed record ReviewList(int Total, ReviewItem[] Entries);

/// <summary>What deciding an entry did; <paramref name="Into"/> is the work that took the files, null when the entry was dismissed.</summary>
public sealed record ReviewOutcome(
    string Entry,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Into,
    int MovedFiles);

/// <summary>The dry run of <c>organize</c>; <paramref name="NextUndo"/> is the label of the run that <c>undo</c> would revert now.</summary>
public sealed record OrganizePreview(
    string Pattern,
    int Files,
    int Works,
    int Unchanged,
    bool Truncated,
    PlannedMove[] Moves,
    SkippedMove[] Collisions,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? NextUndo);

public sealed record OrganizeOutcome(string Pattern, int Files, int Works, int Unchanged, SkippedMove[] Collisions);

public sealed record UndoSkipped(string Path, string Reason);

public sealed record UndoOutcome(string Label, int Reverted, UndoSkipped[] Skipped);

/// <summary>One deletion in the trash (F-DUP-8). <paramref name="At"/> is ISO 8601; <paramref name="Files"/> are the library paths the files came from.</summary>
public sealed record TrashRunItem(string Id, string Label, string At, string[] Files, long Bytes, bool Restorable);

/// <summary>What is in the trash, the newest deletion first (F-DUP-8).</summary>
public sealed record TrashList(TrashRunItem[] Runs, int Files, long Bytes);

/// <summary>A field that an online source would write into a work: <c>action</c> is <c>fill</c> or <c>overwrite</c>.</summary>
public sealed record EnrichChange(string Field, string Action, string? Before, string After);

/// <summary>A field the work already has with another value, and which therefore stays.</summary>
public sealed record EnrichKept(string Field, string? Current, string Online);

/// <summary>A book that matches the title and author of a work; <c>number</c> is what <c>pick</c> takes.</summary>
public sealed record EnrichCandidate(int Number, string Title, string[] Authors, string? Publisher, int? Year, string? Isbn13);

/// <summary>
/// What an online source knows about a work. When several books match, <c>source</c> and <c>match</c> are absent, <c>candidates</c>
/// lists them and nothing is proposed. <c>warnings</c> name the sources that failed before one answered.
/// </summary>
public sealed record EnrichPreviewResult(
    string Id,
    string? Source,
    string? Match,
    EnrichChange[] Changes,
    EnrichKept[] Kept,
    EnrichCandidate[] Candidates,
    string[] Warnings);

/// <summary>What <c>enrich/apply</c> wrote: the fields, the name of the cover file when one was saved, and the warnings.</summary>
public sealed record EnrichApplyResult(string Id, string Source, string[] Fields, string? Cover, string[] Warnings);

/// <summary>What a conversion made (F-CNV-4): the work, the PDF it came from, the new EPUB and the EPUB it replaced.</summary>
public sealed record ConvertOutcome(string Work, string Source, string File, string? Replaced);

/// <summary>A file added to a work (F-GRP-7): the work, the name the file got in the work folder, and the file it replaced.</summary>
public sealed record AddFileOutcome(string Work, string File, string? Replaced);

/// <summary>A work made by hand from a file (F-GRP-9): its ID, the file name and the folder (relative to the library).</summary>
public sealed record CreateWorkOutcome(string Work, string File, string Folder);

/// <summary>What <see cref="LibraryService.CreateOnlineWork"/> made: a work with an address and no file (F-GRP-11).</summary>
public sealed record CreateOnlineWorkOutcome(string Work, string Url, string Folder);

/// <summary>A paper loaded from the internet by its DOI or arXiv ID (F-PAP-8): the work, its title, the file name, the folder, the source that knew it, and what went wrong on the way.</summary>
public sealed record FetchPaperOutcome(string Work, string Title, string File, string Folder, string Source, string[] Warnings);

/// <summary>A file moved to another work (F-GRP-8): the work it came from, the work that has it now, its name there, and whether the work it came from went along.</summary>
public sealed record MoveFileOutcome(string Work, string Target, string File, bool WorkRemoved);

/// <summary>A work that is linked with another one (F-LNK-5): the work, and the note of the side that was asked about.</summary>
public sealed record LinkItem(
    string Id,
    string Title,
    string[] Authors,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] int? Year,
    string Kind,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note);

/// <summary>An address that belongs to a work (F-LNK-10), with its note.</summary>
public sealed record WebLinkItem(string Url, [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] string? Note);

/// <summary>
/// The links a person made from one work (F-LNK-5, F-LNK-6) and its web links (F-LNK-10). <paramref name="Total"/> counts the
/// linked works.
/// </summary>
public sealed record LinksResult(string Id, string Title, int Total, LinkItem[] Links, WebLinkItem[] WebLinks);

/// <summary>What linking two works or unlinking them did. <paramref name="Changed"/> is false when nothing was different afterwards (F-LNK-2).</summary>
public sealed record LinkOutcome(string Id, string Other, bool Changed);

/// <summary>The review of a work (F-REV-2): Markdown text, empty without a review, and when the file was written.</summary>
public sealed record ReviewText(string Content, DateTime? UpdatedAt);
