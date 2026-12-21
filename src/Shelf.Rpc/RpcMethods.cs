using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization.Metadata;
using Shelf.Index;
using Shelf.Library;

namespace Shelf.Rpc;

/// <summary>
/// The methods of <c>shelf rpc</c>. Each one is a call into <see cref="LibraryService"/>, so the rules are those of the CLI and
/// of the MCP server; only the transport differs. A method that needs a file takes its path (the web app's temp file), not a stream.
/// </summary>
internal sealed class RpcMethods
{
    private const int DefaultSearchLimit = 50;
    private const int DefaultSimilarLimit = 10;

    private readonly LibraryHandle _library;
    private readonly RpcOptions _options;
    private readonly Dictionary<string, Func<LibraryService, RpcParams, CancellationToken, JsonNode?>> _table;

    public RpcMethods(LibraryHandle library, RpcOptions options)
    {
        _library = library;
        _options = options;
        _table = Build();
    }

    /// <summary>The names of the methods, sorted; <c>docs/rpc.md</c> lists the same.</summary>
    public IEnumerable<string> Names => _table.Keys.Order(StringComparer.Ordinal);

    public JsonNode? Call(string method, RpcParams parameters, CancellationToken cancellation)
    {
        if (method == "status")
        {
            return Status();
        }

        return _table.TryGetValue(method, out var call)
            ? call(_library.Service, parameters, cancellation)
            : throw new LibraryException($"unknown method '{method}'");
    }

    private JsonNode Status()
    {
        using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(_options.Root));
        var statistics = LibraryStatistics.Load(connection);
        return To(new StatusResponse(RpcServer.Protocol, _options.Version, statistics.Works, statistics.Files), RpcJsonContext.Default.StatusResponse)!;
    }

    private Dictionary<string, Func<LibraryService, RpcParams, CancellationToken, JsonNode?>> Build()
    {
        var t = new Dictionary<string, Func<LibraryService, RpcParams, CancellationToken, JsonNode?>>(StringComparer.Ordinal);
        var json = RpcJsonContext.Default;

        // ---- works ----
        t["works.browse"] = (s, p, _) =>
        {
            var from = p.WholeFromText("offset", "offset must not be negative.") ?? 0;
            var count = p.WholeFromText("limit", $"limit must be between 1 and {BrowseOptions.MaxLimit}.") ?? BrowseOptions.DefaultLimit;
            var page = s.Browse(p.Text("q"), p.Text("sort") ?? "title", p.Text("order") ?? "asc", from, count, p.Text("facetSort"));
            return To(new WorkList(page.Total, from, count, [.. page.Items.Select(Item)], Facets(page.Facets)), json.WorkList);
        };
        t["works.get"] = (s, p, _) => To(Detail(s, s.GetBook(p.WorkId())), json.WorkDetail);
        t["works.patch"] = (s, p, _) =>
            To(Detail(s, s.EditMetadata(p.WorkId(), p.Object("patch") ?? throw new LibraryException("patch is required: an object"))), json.WorkDetail);
        t["works.setTags"] = (s, p, _) => To(s.SetTags(p.WorkId(), p.TextArray("tags") ?? throw new LibraryException("tags must be a list of text")), json.TagSetResult);
        t["works.bulkEdit"] = (s, p, _) =>
            To(
                s.BulkEdit(
                    p.TextArray("queries"),
                    p.TextArray("ids"),
                    p.Object("set"),
                    p.TextArray("addTags"),
                    p.TextArray("removeTags"),
                    p.Flag("apply") ?? false),
                json.BulkEditResult);
        t["works.delete"] = (s, p, _) => To(s.DeleteWork(p.WorkId()), json.DeleteOutcome);
        t["works.merge"] = (s, p, _) => To(s.MergeWorks(p.WorkId(), p.WorkId("from")), json.MergeOutcome);
        t["works.links"] = (s, p, _) => To(s.GetLinks(p.WorkId()), json.LinksResult);
        t["works.link"] = (s, p, _) =>
        {
            var outcome = WebLinkUrl(p) is { } url
                ? s.AddWebLink(p.WorkId(), url, p.Has("otherNote") ? throw new LibraryException(OtherNoteOfWebLink) : p.Text("note"))
                : s.LinkWorks(p.WorkId(), p.WorkId("other"), p.Text("note"), p.Text("otherNote"));
            return To(s.GetLinks(outcome.Id), json.LinksResult);
        };
        t["works.unlink"] = (s, p, _) =>
        {
            var outcome = WebLinkUrl(p) is { } url
                ? s.RemoveWebLink(p.WorkId(), url)
                : s.UnlinkWorks(p.WorkId(), p.WorkId("other"));
            return To(s.GetLinks(outcome.Id), json.LinksResult);
        };
        t["works.similar"] = (s, p, _) =>
        {
            var similar = s.SimilarBooks(p.WorkId(), p.WholeFromText("limit", $"limit must be between 1 and {LibraryService.MaxLimit}.") ?? DefaultSimilarLimit);
            return To(
                new SimilarResponse(similar.Id, similar.Title, similar.Total, similar.Note, [.. similar.Results.Select(r => new SearchItem(r.Id, r.Title, r.Authors, r.Year, r.Language, r.Formats, r.Score, []))]),
                json.SimilarResponse);
        };
        t["works.tagSuggestions"] = (s, p, _) =>
        {
            var result = s.SuggestTags(p.WorkId(), p.WholeFromText("limit", $"limit must be between 1 and {LibraryService.MaxLimit}.") ?? DefaultSimilarLimit);
            return To(new TagSuggestionsResponse(result.Id, result.Title, result.Total, result.Note, result.Suggestions), json.TagSuggestionsResponse);
        };
        t["works.citeKeySuggest"] = (s, p, _) => To(s.SuggestCiteKey(p.WorkId()), json.CiteKeySuggestion);
        t["works.references"] = (s, p, _) => To(s.References(p.WorkId()), json.ReferencesResult);
        t["works.referencesFetch"] = (s, p, c) => To(s.FetchReferences(p.WorkId(), p.Flag("apply") ?? false, c), json.ReferencesFetchResult);
        t["works.enrich"] = (s, p, c) =>
            To(s.EnrichPreview(p.WorkId(), p.Text("source"), p.Flag("overwrite") ?? false, p.Whole("pick"), c), json.EnrichPreviewResult);
        t["works.enrichApply"] = (s, p, c) =>
            To(s.EnrichApply(p.WorkId(), p.Text("source"), p.Flag("overwrite") ?? false, p.Whole("pick"), p.Flag("cover") ?? true, c), json.EnrichApplyResult);
        t["works.convert"] = (s, p, c) => To(s.Convert(p.WorkId(), p.Text("file"), p.Flag("replace") ?? false, c), json.ConvertOutcome);
        t["works.fetch"] = (s, p, c) => To(s.FetchPaper(p.Text("paper") is { Length: > 0 } paper ? paper : throw new LibraryException("paper is required"), c), json.FetchPaperOutcome);
        t["works.export"] = (s, p, _) =>
        {
            var export = s.ExportMarkdown(p.WorkId());
            return new JsonObject { ["fileName"] = export.FileName, ["content"] = export.Content };
        };
        t["reviews.get"] = (s, p, _) => ReviewAnswer(s.GetReview(p.WorkId()));
        t["reviews.save"] = (s, p, _) => ReviewAnswer(s.SaveReview(p.WorkId(), p.Text("content") ?? string.Empty));
        t["works.citation"] = (s, p, _) => Citations(s.ExportCitations(null, p.Text("format") ?? "bibtex", p.WorkId()));

        // An upload is a path on disk: the web app has the temp file already, and it keeps and deletes it itself.
        t["works.create"] = (s, p, _) =>
        {
            var values = new WorkValues(
                p.Text("title") is { Length: > 0 } title ? title : null,
                p.TextArray("authors")?.Where(a => !string.IsNullOrWhiteSpace(a)).ToArray() is { Length: > 0 } authors ? authors : null,
                p.Whole("year"));

            // A work that is only online has an address instead of a file (F-GRP-11).
            if (p.Text("url") is { Length: > 0 } url)
            {
                if (p.Text("path") is { Length: > 0 })
                {
                    throw new LibraryException("give a path or a url, not both");
                }

                return To(s.CreateOnlineWork(url, values, p.Text("kind")), json.CreateOnlineWorkOutcome);
            }

            using var file = ReceivedFile.FromPath(p.RequiredText("path"));
            return To(s.CreateWork(file, values, p.Text("kind")), json.CreateWorkOutcome);
        };
        t["works.addFile"] = (s, p, _) =>
        {
            using var file = ReceivedFile.FromPath(p.RequiredText("path"));
            return To(s.AddFile(p.WorkId(), file, p.Text("replace") is { Length: > 0 } replace ? replace : null, p.Flag("carryNotes") ?? false, p.Text("role") is { Length: > 0 } role ? role : "book"), json.AddFileOutcome);
        };

        // ---- the reading list ----
        t["readingList.list"] = (s, _, _) =>
        {
            var page = s.Browse("readinglist:yes", "readinglist", "asc", 0, BrowseOptions.MaxLimit);
            return To(new ReadingListResponse(page.Total, [.. page.Items.Select(Item)]), json.ReadingListResponse);
        };
        t["readingList.add"] = (s, p, _) => To(Detail(s, s.GetBook(s.AddToReadingList(p.WorkId()).Id)), json.WorkDetail);
        t["readingList.remove"] = (s, p, _) => To(Detail(s, s.GetBook(s.RemoveFromReadingList(p.WorkId()).Id)), json.WorkDetail);

        // ---- topic lists ----
        t["lists.list"] = (s, _, _) => To(s.ListTopicLists(), json.TopicListsResult);
        t["lists.get"] = (s, p, _) => To(TopicList(s.GetTopicList(p.RequiredText("list"))), json.TopicListResponse);
        t["lists.create"] = (s, p, _) => To(s.CreateTopicList(p.RequiredText("name")), json.TopicListSummary);
        t["lists.rename"] = (s, p, _) => To(s.RenameTopicList(p.RequiredText("list"), p.RequiredText("name")), json.TopicListSummary);
        t["lists.delete"] = (s, p, _) => To(s.DeleteTopicList(p.RequiredText("list")), json.TopicListSummary);
        t["lists.add"] = (s, p, _) => To(s.AddToTopicList(p.RequiredText("list"), WorkIds(p)), json.TopicListChange);
        t["lists.remove"] = (s, p, _) => To(s.RemoveFromTopicList(p.RequiredText("list"), WorkIds(p)), json.TopicListChange);
        t["lists.move"] = (s, p, _) =>
            To(TopicList(s.MoveInTopicList(p.RequiredText("list"), p.WorkId(), p.Whole("position") ?? throw new LibraryException("position is required: a whole number from 1"))), json.TopicListResponse);

        // ---- files: the app reads them itself, at the paths named here ----
        t["files.resolve"] = (s, p, _) => Location(s.ResolveFile(p.RequiredText("id")), FileType);
        t["files.resolveAsset"] = (s, p, _) => Location(s.ResolveAsset(p.RequiredText("id"), p.RequiredText("name")), ImageType);
        t["files.cover"] = (s, p, _) => Location(s.ResolveCover(p.WorkId()), ImageType);
        t["files.progress"] = (s, p, _) =>
            To(s.SaveProgress(p.RequiredText("id"), p.Text("locator") is { Length: > 0 } locator ? locator : throw new LibraryException("locator is required: the place in the file, as text")), json.ReadingPosition);
        t["files.delete"] = (s, p, _) => To(s.DeleteFile(p.RequiredText("id")), json.DeleteOutcome);
        t["files.split"] = (s, p, _) => To(s.SplitFile(p.RequiredText("id")), json.SplitOutcome);
        t["files.move"] = (s, p, _) => To(MoveFile(s, p), json.MoveFileOutcome);
        t["files.quote"] = (s, p, _) => To(s.QuotePassage(p.RequiredText("id"), p.Text("quote") ?? string.Empty, p.Text("locator")), json.PassageCitation);

        // ---- annotations ----
        t["annotations.list"] = (s, p, _) =>
            To(p.Has("work") ? s.ListWorkAnnotations(p.WorkId("work")) : s.ListAnnotations(p.RequiredText("file")), json.AnnotationViewArray);
        t["annotations.add"] = (s, p, _) =>
        {
            var view = s.AddAnnotation(p.RequiredText("file"), Draft(p), out var created);
            var node = To(view, json.AnnotationView)!.AsObject();
            node["created"] = created;
            return node;
        };
        t["annotations.update"] = (s, p, _) => To(s.UpdateAnnotation(p.RequiredText("file"), p.RequiredText("annotation"), Changes(p)), json.AnnotationView);
        t["annotations.delete"] = (s, p, _) =>
        {
            s.DeleteAnnotation(p.RequiredText("file"), p.RequiredText("annotation"));
            return new JsonObject();
        };
        t["annotations.export"] = (s, p, _) =>
        {
            var export = s.ExportAllAnnotations(p.Text("q"), p.Text("format") ?? throw new LibraryException("format is required: markdown or readwise-csv"));
            return new JsonObject
            {
                ["format"] = export.Format,
                ["works"] = export.Works,
                ["skipped"] = new JsonArray([.. export.Skipped.Select(x => (JsonNode?)JsonValue.Create(x))]),
                ["files"] = new JsonArray([.. export.Files.Select(f => (JsonNode?)new JsonObject { ["fileName"] = f.FileName, ["content"] = f.Content })]),
            };
        };
        t["annotations.resurface"] = (s, p, _) => To(s.ResurfaceHighlights(p.Whole("count"), p.Text("date")), json.ResurfaceResult);
        t["citations.export"] = (s, p, _) => Citations(s.ExportCitations(p.Text("query"), p.Text("format") ?? "bibtex"));

        // ---- duplicates ----
        t["duplicates.list"] = (s, _, _) => To(DuplicateGroups(s), json.DuplicateList);
        t["duplicates.keep"] = (s, p, _) => To(s.KeepDuplicate(FileId(p)), json.DuplicateOutcome);
        t["duplicates.trash"] = (s, p, _) => To(s.TrashDuplicate(FileId(p)), json.DuplicateOutcome);
        t["duplicates.ignore"] = (s, p, _) => To(s.IgnoreDuplicates(FileId(p)), json.DuplicateOutcome);
        t["duplicates.probable"] = (s, _, _) => To(s.FindProbableDuplicates(), json.ProbablePairsResult);
        t["duplicates.ignoreProbable"] = (s, p, _) => To(s.IgnoreProbableDuplicates(p.WorkId("a"), p.WorkId("b")), json.DuplicateOutcome);

        // ---- tags, saved searches ----
        t["tags.list"] = (s, _, _) => To(s.ListTags(), json.TagTree);
        t["tags.rename"] = (s, p, _) => To(s.RenameTag(p.RequiredText("from"), p.RequiredText("to")), json.TagMoveResult);
        t["tags.merge"] = (s, p, _) => To(s.MergeTag(p.RequiredText("from"), p.RequiredText("into")), json.TagMoveResult);
        t["tags.delete"] = (s, p, _) => To(s.DeleteTag(p.RequiredText("tag")), json.TagDeleteResult);
        t["savedSearches.list"] = (s, _, _) => To(s.ListSavedSearches(), json.SavedSearchList);
        t["savedSearches.save"] = (s, p, _) => To(s.SaveSearch(p.RequiredText("name"), p.Text("query") ?? string.Empty), json.SavedSearchItem);
        t["savedSearches.remove"] = (s, p, _) =>
        {
            s.RemoveSavedSearch(p.RequiredText("name"));
            return new JsonObject();
        };

        // ---- the review queue, organize, undo ----
        t["review.list"] = (s, _, _) => To(s.ListReview(), json.ReviewList);
        t["review.accept"] = (s, p, _) => To(s.AcceptReview(p.RequiredText("id"), p.OptionalWorkId("into")), json.ReviewOutcome);
        t["review.dismiss"] = (s, p, _) => To(s.DismissReview(p.RequiredText("id")), json.ReviewOutcome);
        t["organize.preview"] = (s, p, _) => To(s.PreviewOrganize(p.Text("pattern")), json.OrganizePreview);
        t["organize.apply"] = (s, p, _) => To(s.ApplyOrganize(p.Has("pattern") ? p.RequiredText("pattern") : null), json.OrganizeOutcome);
        t["trash.list"] = (s, _, _) => To(s.ListTrash(), json.TrashList);
        t["trash.restore"] = (s, p, _) => To(s.RestoreTrash(p.RequiredText("id")), json.UndoOutcome);
        t["undo"] = (s, _, _) => To(s.UndoLast(), json.UndoOutcome);

        // ---- search, stats, doctor ----
        t["search"] = (s, p, _) => To(Search(s, p), json.SearchResponse);
        t["stats"] = (s, _, _) => To(s.Stats(), json.StatsResult);
        t["stats.overview"] = (s, p, _) => To(s.Overview(p.Text("q")), json.OverviewResult);
        t["doctor"] = (s, _, _) => To(s.Doctor(), json.DoctorReport);

        return t;
    }

    // ---- results ----

    private static JsonNode? To<T>(T value, JsonTypeInfo<T> info) => JsonSerializer.SerializeToNode(value, info);

    private const string OtherNoteOfWebLink = "only a work has the other note; a web link has one note";

    /// <summary>The address of <c>works.link</c> or <c>works.unlink</c> when it is about a web link (F-LNK-10), else null.</summary>
    private static string? WebLinkUrl(RpcParams p) =>
        !p.Has("url") ? null
        : p.Has("other") ? throw new LibraryException("give either other or url, not both")
        : p.RequiredText("url");

    private static JsonNode ReviewAnswer(ReviewText review) =>
        new JsonObject { ["content"] = review.Content, ["updatedAt"] = review.UpdatedAt?.ToString("o", System.Globalization.CultureInfo.InvariantCulture) };

    private static JsonNode Citations(CitationsExport export) =>
        new JsonObject
        {
            ["format"] = export.Format,
            ["works"] = export.Works,
            ["skipped"] = new JsonArray([.. export.Skipped.Select(x => (JsonNode?)JsonValue.Create(x))]),
            ["fileName"] = export.FileName,
            ["content"] = export.Content,
        };

    /// <summary>Where a file is and what it is: the app reads it from <c>path</c> (with ranges, ETag and so on) and sends <c>contentType</c>.</summary>
    private static JsonNode Location(FileLocation file, Func<string, string> typeOf) =>
        new JsonObject
        {
            ["path"] = file.Path,
            ["name"] = file.Name,
            ["format"] = file.Format,
            ["contentType"] = typeOf(file.Format),
            ["size"] = file.Size,
            ["lastWriteUtc"] = file.LastWriteUtc.ToString("O", System.Globalization.CultureInfo.InvariantCulture),
        };

    private static string FileType(string format) =>
        format switch
        {
            "epub" => "application/epub+zip",
            "pdf" => "application/pdf",
            "md" => "text/markdown; charset=utf-8",
            _ => "application/octet-stream",
        };

    private static string ImageType(string format) =>
        format switch
        {
            "jpg" or "jpeg" => "image/jpeg",
            "png" => "image/png",
            "gif" => "image/gif",
            "webp" => "image/webp",
            _ => "application/octet-stream",
        };

    private static WorkItem Item(WorkListEntry w) =>
        new(w.Id.ToString(), w.Title, w.Subtitle, [.. w.Authors], w.Year, w.Language, [.. w.Formats], [.. w.Tags], w.ReadStatus, w.HasCover, w.ReadingListAt);

    private static string[] WorkIds(RpcParams p) =>
        p.TextArray("ids") is { Length: > 0 } ids ? ids : throw new LibraryException("ids is required: a list of IDs of works");

    private static TopicListResponse TopicList(TopicListWorks l) =>
        new(l.List.Id.ToString(), l.List.Name, l.List.Total, l.List.Read, [.. l.Works.Select(Item)]);

    private static Facets Facets(BrowseFacets f) =>
        new(Values(f.Tags), Values(f.Authors), Values(f.Publishers), Values(f.Languages), Values(f.Years), Values(f.Formats), Values(f.Statuses), Values(f.Series), Values(f.Types));

    private static FacetValue[] Values(IReadOnlyList<FacetCount> counts) => [.. counts.Select(c => new FacetValue(c.Value, c.Count))];

    private static WorkDetail Detail(LibraryService service, BookDetails b) =>
        new(
            b.Id,
            b.Title,
            b.Subtitle,
            b.Authors,
            b.Language,
            b.Year,
            b.Isbn13,
            b.Publisher,
            b.Series,
            b.SeriesIndex,
            b.Edition,
            b.CiteKey,
            b.Description,
            b.Rating,
            b.Tags,
            b.ReadStatus,
            b.ReadingListAt,
            service.TopicListsOf(b.Id),
            service.HasCover(b.Id),
            [.. b.Files.Select(f => new WorkFile(FileIds.Make(b.Id, f.Name), f.Name, f.Format, f.SizeBytes, f.Pages, f.Progress, f.Role))],
            service.PreferredFile(b.Files) is { } preferred ? FileIds.Make(b.Id, preferred) : null,
            b.Toc,
            b.SourceUrl);

    private static DuplicateList DuplicateGroups(LibraryService service)
    {
        var groups = service.Duplicates();
        return new DuplicateList(
            groups.Count,
            [.. groups.Select(g => new DuplicateGroupItem(
                g.Kind == DuplicateKind.Identical ? "identical" : "same-format",
                g.Format,
                g.Keep,
                [.. g.Files.Select(f => new DuplicateFileItem(
                    FileIds.Make(f.Work.ToString(), f.Name),
                    f.Work.ToString(),
                    f.Title,
                    f.Name,
                    f.Path,
                    f.Size,
                    f.Pages,
                    f.Completeness))]))]);
    }

    private static string FileId(RpcParams p) =>
        p.Text("fileId") is { Length: > 0 } id ? id : throw new LibraryException("fileId is required: the ID of a file, as in the files of a work");

    private static SearchResponse Search(LibraryService service, RpcParams p)
    {
        var q = p.Text("q");
        var mode = p.Text("mode") ?? "fulltext";
        var level = p.Text("level") ?? "work";
        var scope = p.Text("scope") ?? "all";
        if (string.IsNullOrEmpty(q))
        {
            throw new LibraryException("q is required");
        }

        if (mode is not ("fulltext" or "semantic" or "hybrid"))
        {
            throw new LibraryException("mode must be fulltext, semantic or hybrid.");
        }

        if (scope is not ("all" or "title"))
        {
            throw new LibraryException("scope must be all or title.");
        }

        var titleOnly = scope == "title";
        var count = p.WholeFromText("limit", $"limit must be between 1 and {LibraryService.MaxLimit}.") ?? DefaultSearchLimit;
        if (mode == "fulltext")
        {
            var found = service.SearchBooks(q, count, titleOnly);
            return new SearchResponse(
                q,
                mode,
                "work",
                found.Total,
                0,
                0,
                null,
                [.. found.Results.Select(r => new SearchItem(r.Id, r.Title, r.Authors, r.Year, r.Language, r.Formats, r.Score, [.. r.Passages.Select(x => Passage(r.Id, x))]))]);
        }

        var semantic = service.SemanticSearch(q, level, hybrid: mode == "hybrid", count, titleOnly);

        // At the level of passages every hit is a passage, and one book can have several: one result per book, with all its passages.
        var books = new List<SearchItem>();
        foreach (var hit in semantic.Results)
        {
            var passages = hit.Passage is { } passage ? new[] { Passage(hit.Id, passage) } : [];
            var at = books.FindIndex(b => b.Id == hit.Id);
            if (at < 0)
            {
                books.Add(new SearchItem(hit.Id, hit.Title, hit.Authors, hit.Year, hit.Language, hit.Formats, hit.Score, passages));
            }
            else
            {
                books[at] = books[at] with { Passages = [.. books[at].Passages, .. passages] };
            }
        }

        return new SearchResponse(semantic.Query, mode, semantic.Level, books.Count, semantic.PendingFiles, semantic.WorksWithoutEmbedding, semantic.Note, [.. books]);
    }

    private static Passage Passage(string work, PassageRef p) =>
        new(FileIds.Make(work, Path.GetFileName(p.File)), p.File, p.Format, p.Location, p.Where, p.Snippet);

    private static AnnotationDraft Draft(RpcParams p)
    {
        string? exact = null, prefix = null, suffix = null;
        if (p.Has("quote"))
        {
            var quote = p.Object("quote") ?? throw new LibraryException("quote must be an object with the text in exact");
            var q = new RpcParams(quote);
            exact = q.Text("exact");
            prefix = q.Text("prefix");
            suffix = q.Text("suffix");
        }

        return new AnnotationDraft(p.Text("kind"), p.Text("locator"), exact, prefix, suffix, p.Text("color"), p.Text("note"), Rects(p.Node("rects")));
    }

    private static double[][]? Rects(JsonNode? node)
    {
        if (node is null)
        {
            return null;
        }

        const string Message = "rects must be a list of areas, each four numbers: x, y, width, height (fractions of the page)";
        if (node is not JsonArray array)
        {
            throw new LibraryException(Message);
        }

        return [.. array.Select(area =>
        {
            if (area is not JsonArray numbers || numbers.Count != 4 || numbers.Any(n => n is null || n.GetValueKind() != JsonValueKind.Number))
            {
                throw new LibraryException(Message);
            }

            return numbers.Select(n => n!.GetValue<double>()).ToArray();
        })];
    }

    /// <summary>Only the note and the color can change; what a highlight marks and where it is stays.</summary>
    private static AnnotationChanges Changes(RpcParams p)
    {
        var patch = p.Object("patch") ?? throw new LibraryException("patch is required: an object");
        foreach (var (name, _) in patch)
        {
            if (name is not ("note" or "color"))
            {
                throw new LibraryException($"{name} cannot be changed; only note and color can");
            }
        }

        var changes = new RpcParams(patch);
        return new AnnotationChanges(patch.ContainsKey("note"), changes.Text("note"), patch.ContainsKey("color"), changes.Text("color"));
    }

    private static MoveFileOutcome MoveFile(LibraryService service, RpcParams p)
    {
        var to = p.OptionalWorkId("to");
        var isNew = p.Flag("new") ?? false;
        if ((to is null) == !isNew || (to is not null && isNew))
        {
            throw new LibraryException("give either to (the ID of a work) or new (true)");
        }

        var title = p.Text("title");
        var authors = p.TextArray("authors")?.Where(a => !string.IsNullOrWhiteSpace(a)).ToArray();
        return service.MoveFile(p.RequiredText("id"), to, new WorkValues(string.IsNullOrWhiteSpace(title) ? null : title, authors is { Length: > 0 } ? authors : null, p.Whole("year")));
    }
}
