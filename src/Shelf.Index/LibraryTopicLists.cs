using Shelf.Core.Model;

namespace Shelf.Index;

/// <summary>A topic list with its progress: the works of it that are in the library, and how many of them are read (F-LST-4).</summary>
public sealed record TopicListProgress(Ulid Id, string Name, int Total, int Read);

/// <summary>A topic list with its works, in its order.</summary>
public sealed record TopicListWorks(TopicListProgress List, IReadOnlyList<WorkListEntry> Works);

/// <summary>
/// The topic lists together with the index: <see cref="TopicLists"/> keeps the IDs, the index says which of them are works of
/// the library and what their status is. A work that is not in the index is not shown and stays on the list.
/// </summary>
/// <remarks>Every method can throw <see cref="TopicListException"/> and <see cref="IndexException"/>.</remarks>
public static class LibraryTopicLists
{
    public static IReadOnlyList<TopicListProgress> All(string root)
    {
        var lists = TopicLists.Load(root);
        var entries = Entries(root, [.. lists.Items.SelectMany(l => l.Works).Distinct()]);
        return [.. lists.Items.Select(l => Progress(l, entries))];
    }

    public static TopicListWorks Show(string root, string reference) => Show(root, TopicLists.Load(root).Get(reference));

    /// <summary>The lists a work is on.</summary>
    public static IReadOnlyList<TopicList> Of(string root, Ulid work) => [.. TopicLists.Load(root).Items.Where(l => l.Works.Contains(work))];

    public static TopicListProgress Create(string root, string name)
    {
        var lists = TopicLists.Load(root);
        var list = lists.Create(name);
        lists.Save(root);
        return new TopicListProgress(list.Id, list.Name, 0, 0);
    }

    public static TopicListProgress Rename(string root, string reference, string name)
    {
        var lists = TopicLists.Load(root);
        var list = lists.Rename(reference, name);
        lists.Save(root);
        return Show(root, list).List;
    }

    /// <summary>Deletes the list; the works stay.</summary>
    public static TopicListProgress Delete(string root, string reference)
    {
        var lists = TopicLists.Load(root);
        var list = lists.Get(reference);
        var progress = Show(root, list).List;
        lists.Delete(reference);
        lists.Save(root);
        return progress;
    }

    /// <returns>The list as it is now, and the works that were added.</returns>
    public static (TopicListProgress List, IReadOnlyList<Ulid> Changed) Add(string root, string reference, IReadOnlyCollection<Ulid> works) =>
        Change(root, reference, lists => lists.Add(reference, works));

    public static (TopicListProgress List, IReadOnlyList<Ulid> Changed) Remove(string root, string reference, IReadOnlyCollection<Ulid> works) =>
        Change(root, reference, lists => lists.Remove(reference, works));

    /// <summary>Puts a work at a position, counted from 1 among the works that are shown.</summary>
    public static TopicListWorks Move(string root, string reference, Ulid work, int position)
    {
        var lists = TopicLists.Load(root);
        var shown = Entries(root, [.. lists.Get(reference).Works]);
        if (lists.Move(reference, work, position, shown.ContainsKey))
        {
            lists.Save(root);
        }

        return Show(root, lists.Get(reference));
    }

    private static (TopicListProgress, IReadOnlyList<Ulid>) Change(string root, string reference, Func<TopicLists, IReadOnlyList<Ulid>> change)
    {
        var lists = TopicLists.Load(root);
        var changed = change(lists);
        if (changed.Count > 0)
        {
            lists.Save(root);
        }

        return (Show(root, lists.Get(reference)).List, changed);
    }

    private static TopicListWorks Show(string root, TopicList list)
    {
        var entries = Entries(root, [.. list.Works]);
        return new TopicListWorks(Progress(list, entries), [.. list.Works.Where(entries.ContainsKey).Select(id => entries[id])]);
    }

    private static TopicListProgress Progress(TopicList list, IReadOnlyDictionary<Ulid, WorkListEntry> entries)
    {
        var shown = list.Works.Where(entries.ContainsKey).Select(id => entries[id]).ToList();
        return new TopicListProgress(list.Id, list.Name, shown.Count, shown.Count(w => w.ReadStatus == "read"));
    }

    private static Dictionary<Ulid, WorkListEntry> Entries(string root, IReadOnlyList<Ulid> works)
    {
        if (works.Count == 0)
        {
            return [];
        }

        using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(root));
        return LibraryBrowse.Entries(connection, [.. works.Select(w => w.ToString())]).ToDictionary(w => w.Id);
    }
}
