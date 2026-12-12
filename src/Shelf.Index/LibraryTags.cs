using System.Text;
using Shelf.Core.Model;
using Shelf.Core.Search;
using Shelf.Organize;

namespace Shelf.Index;

/// <summary>A tag and the number of works that carry exactly this tag (F-TAG-5).</summary>
public sealed record TagCount(string Tag, int Works);

/// <param name="Works">Works that were looked at.</param>
/// <param name="Changed">Works whose tags changed.</param>
public sealed record TagResult(int Works, int Changed);

/// <summary>
/// Tags across the library (F-TAG-2 to F-TAG-5). The tags live in the sidecars; a change replaces each changed
/// sidecar through one undoable journal and brings the index in line once at the end.
/// </summary>
public static class LibraryTags
{
    /// <summary>The tags with their works; two spellings of one tag are one entry, under the spelling that sorts first.</summary>
    /// <exception cref="IndexException">There is no usable index.</exception>
    public static IReadOnlyList<TagCount> List(string root)
    {
        using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(Normalize(root)));
        using var command = connection.CreateCommand();
        command.CommandText = "SELECT t.path, wt.work_id FROM tags t JOIN work_tags wt ON wt.tag_id = t.id ORDER BY t.path";
        using var reader = command.ExecuteReader();
        var tags = new Dictionary<string, (string Tag, HashSet<string> Works)>(TagNames.Comparer);
        while (reader.Read())
        {
            var path = reader.GetString(0);
            if (!tags.TryGetValue(path, out var entry))
            {
                tags[path] = entry = (path, new HashSet<string>(StringComparer.Ordinal));
            }

            entry.Works.Add(reader.GetString(1));
        }

        return [.. tags.Values.OrderBy(t => t.Tag, StringComparer.Ordinal).Select(t => new TagCount(t.Tag, t.Works.Count))];
    }

    /// <summary>The tag as the library would store it (F-TAG-8).</summary>
    public static string Spelled(string root, string tag) => Spellings(root).Apply(tag);

    /// <summary>The spellings in use in the library.</summary>
    public static TagSpellings Spellings(string root) => new(AllTags(root));

    /// <summary>The works that a search finds (the search language of <c>shelf search</c>).</summary>
    public static IReadOnlyList<Ulid> Find(string root, SearchQuery query)
    {
        ArgumentNullException.ThrowIfNull(query);
        using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(Normalize(root)));
        return [.. LibrarySearch.Search(connection, query, int.MaxValue, hitsPerWork: 1).Select(h => h.WorkId)];
    }

    /// <exception cref="LibraryEditException">No work was named.</exception>
    public static TagResult Add(string root, string tag, IReadOnlyCollection<Ulid> works)
    {
        var spelled = Spelled(root, tag);
        return Change(root, $"tag add", works, tags => tags.Contains(spelled, TagNames.Comparer) ? null : [.. tags, spelled]);
    }

    /// <summary>Removes exactly this tag; the tags below it stay.</summary>
    public static TagResult Remove(string root, string tag, IReadOnlyCollection<Ulid> works) =>
        Change(root, "tag rm", works, tags => tags.Contains(tag, TagNames.Comparer) ? [.. tags.Where(t => !TagNames.Comparer.Equals(t, tag))] : null);

    /// <summary>Gives the work exactly these tags, in one undoable step (one journal).</summary>
    /// <exception cref="LibraryEditException">No such work.</exception>
    public static TagResult SetTags(string root, Ulid work, IReadOnlyList<string> tags)
    {
        ArgumentNullException.ThrowIfNull(tags);
        var spellings = Spellings(root);
        IReadOnlyList<string> spelled = [.. tags.Select(spellings.Apply).Distinct(TagNames.Comparer)];
        return Change(root, "tag set", [work], current => current.SequenceEqual(spelled, StringComparer.Ordinal) ? null : spelled);
    }

    /// <summary>Deletes the tag and the tags below it on every work (F-TAG-7); the works stay.</summary>
    /// <exception cref="LibraryEditException">No work has the tag.</exception>
    public static TagResult Delete(string root, string tag)
    {
        RequireTag(AllTags(root), tag);
        return Change(
            root,
            "tag delete",
            works: null,
            tags => tags.Any(t => TagNames.IsSameOrBelow(t, tag))
                ? [.. tags.Where(t => !TagNames.IsSameOrBelow(t, tag))]
                : null);
    }

    /// <summary>
    /// Renames the tag and the tags below it on every work. The new name must not be in use; it may differ from the old
    /// one in case only.
    /// </summary>
    /// <exception cref="LibraryEditException">No work has the tag, or the new name is in use.</exception>
    public static TagResult Rename(string root, string from, string to)
    {
        var existing = AllTags(root);
        RequireTag(existing, from);
        var caseOnly = TagNames.Comparer.Equals(from, to);
        if (!caseOnly && existing.Any(t => TagNames.IsSameOrBelow(t, to)))
        {
            throw new LibraryEditException($"tag '{to}' already exists; use tag merge");
        }

        return Move(root, "tag rename", from, to, existing);
    }

    /// <summary>Puts the tag and the tags below it into <paramref name="into"/>, which may exist; a work that has both keeps one.</summary>
    /// <exception cref="LibraryEditException">No work has the tag.</exception>
    public static TagResult Merge(string root, string from, string into)
    {
        var existing = AllTags(root);
        RequireTag(existing, from);
        return Move(root, "tag merge", from, into, existing);
    }

    private static TagResult Move(string root, string label, string from, string to, List<string> existing)
    {
        // The tags that move do not say how the new place is spelled: the others do.
        var spellings = new TagSpellings(existing.Where(t => !TagNames.IsSameOrBelow(t, from)));
        return Change(
            root,
            label,
            works: null,
            tags => tags.Any(t => TagNames.IsSameOrBelow(t, from))
                ? [.. tags.Select(t => TagNames.IsSameOrBelow(t, from) ? spellings.Apply(TagNames.Move(t, from, to)) : t).Distinct(TagNames.Comparer)]
                : null);
    }

    private static void RequireTag(List<string> existing, string tag)
    {
        if (!existing.Any(t => TagNames.IsSameOrBelow(t, tag)))
        {
            throw new LibraryEditException($"no work has the tag '{tag}'");
        }
    }

    private static List<string> AllTags(string root) => [.. List(root).Select(t => t.Tag)];

    /// <param name="works">The works to change, or <c>null</c> for all.</param>
    /// <param name="change">The new tags of a work, or <c>null</c> if it stays as it is.</param>
    private static TagResult Change(string root, string label, IReadOnlyCollection<Ulid>? works, Func<IReadOnlyList<string>, IReadOnlyList<string>?> change)
    {
        root = Normalize(root);
        var directories = Directories(root);
        var selected = works is null ? directories.Keys.ToList() : [.. works];
        var replacements = new List<(string Path, byte[] Content)>();
        foreach (var id in selected)
        {
            if (!directories.TryGetValue(id, out var directory))
            {
                throw new LibraryEditException($"no work {id}");
            }

            var path = Path.Combine(root, directory, SidecarStore.FileName);
            var sidecar = SidecarStore.Read(path);
            if (change(sidecar.Tags) is { } tags)
            {
                var updated = sidecar with { Tags = tags };
                SidecarFormat.Validate(updated, path);
                replacements.Add((path, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false).GetBytes(SidecarFormat.Serialize(updated))));
            }
        }

        if (replacements.Count == 0)
        {
            return new TagResult(selected.Count, 0);
        }

        var journal = FileJournal.Begin(root, label, undoable: true);
        try
        {
            foreach (var (path, content) in replacements)
            {
                journal.Replace(path, content);
            }
        }
        finally
        {
            // Whatever was replaced is in the journal, so that undo can revert it even if a step failed.
            journal.Finish();
        }

        LibraryEditor.Reconcile(root);
        return new TagResult(selected.Count, replacements.Count);
    }

    internal static Dictionary<Ulid, string> Directories(string root)
    {
        using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(root));
        using var command = connection.CreateCommand();
        command.CommandText = "SELECT id, dir_path FROM works";
        using var reader = command.ExecuteReader();
        var directories = new Dictionary<Ulid, string>();
        while (reader.Read())
        {
            directories[Ulid.Parse(reader.GetString(0))] = reader.GetString(1);
        }

        return directories;
    }

    internal static string Normalize(string root)
    {
        ArgumentException.ThrowIfNullOrEmpty(root);
        return Path.TrimEndingDirectorySeparator(Path.GetFullPath(root));
    }
}
