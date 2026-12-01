using System.Globalization;

namespace Shelf.Organize;

/// <summary>One deletion in the trash: everything that one run moved to <c>.shelf/trash/&lt;id&gt;/</c> (F-DUP-8).</summary>
/// <param name="Id">The name of the folder, which is also the name of the journal of the run.</param>
/// <param name="Label">What the run was (<c>delete</c>, <c>dupes</c>, <c>add</c>, ...); empty without a journal.</param>
/// <param name="At">When the run started.</param>
/// <param name="Files">The library paths the files came from.</param>
/// <param name="Restorable">The journal of the run is still there and has not been reverted.</param>
public sealed record TrashRun(string Id, string Label, DateTimeOffset At, IReadOnlyList<string> Files, long Bytes, bool Restorable);

/// <summary>Looks into <c>.shelf/trash/</c> (F-DUP-8). Taking a run back is <see cref="JournalUndo.Restore"/>.</summary>
public static class TrashBrowser
{
    /// <summary>The deletions in the trash, the newest first.</summary>
    /// <exception cref="JournalException"/>
    public static IReadOnlyList<TrashRun> List(string root)
    {
        root = FileJournal.Normalize(root);
        var trash = LibraryPaths.TrashDirectory(root);
        if (!Directory.Exists(trash))
        {
            return [];
        }

        var runs = new List<TrashRun>();
        foreach (var folder in Directory.EnumerateDirectories(trash))
        {
            var id = Path.GetFileName(folder);
            var files = new List<string>();
            long bytes = 0;
            foreach (var file in Directory.EnumerateFiles(folder, "*", SearchOption.AllDirectories).Order(StringComparer.Ordinal))
            {
                files.Add(LibraryPaths.Relative(folder, file));
                bytes += new FileInfo(file).Length;
            }

            if (files.Count == 0)
            {
                continue;
            }

            var journal = Path.Combine(LibraryPaths.JournalDirectory(root), id + ".json");
            var label = string.Empty;
            var at = StampTime(id);
            var restorable = false;
            if (File.Exists(journal))
            {
                var data = JournalFormat.Parse(journal);
                label = data.Label;
                at = data.Started;
                restorable = data.Undoable && data.State == JournalState.Finished && data.Ops.Any(o => o.Status == JournalOpStatus.Done);
            }

            runs.Add(new TrashRun(id, label, at, files, bytes, restorable));
        }

        return [.. runs.OrderByDescending(r => r.Id, StringComparer.Ordinal)];
    }

    private static DateTimeOffset StampTime(string id) =>
        DateTimeOffset.TryParseExact(id.Split('_')[0], "yyyyMMdd'T'HHmmss'.'fff'Z'", CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var at)
            ? at
            : DateTimeOffset.MinValue;
}
