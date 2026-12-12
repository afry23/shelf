using Shelf.Core.Model;
using Shelf.Index;

namespace Shelf.Library;

// ---- topic lists (F-LST-1 to F-LST-8) ----
public sealed partial class LibraryService
{
    public TopicListsResult ListTopicLists()
    {
        var lists = Lists(() => LibraryTopicLists.All(root));
        return new TopicListsResult(lists.Count, [.. lists.Select(Summary)]);
    }

    /// <summary>A list, by its ID or name, with its works in their order.</summary>
    public TopicListWorks GetTopicList(string list) => Lists(() => LibraryTopicLists.Show(root, list));

    public TopicListSummary CreateTopicList(string name) => ChangeLists(() => Summary(LibraryTopicLists.Create(root, name)));

    public TopicListSummary RenameTopicList(string list, string name) => ChangeLists(() => Summary(LibraryTopicLists.Rename(root, list, name)));

    /// <summary>Deletes a list; the works stay.</summary>
    public TopicListSummary DeleteTopicList(string list) => ChangeLists(() => Summary(LibraryTopicLists.Delete(root, list)));

    /// <summary>Puts works at the end of a list. Nothing is added if one of the IDs names no work.</summary>
    public TopicListChange AddToTopicList(string list, IReadOnlyList<string> ids)
    {
        var works = ids.Select(id => Find(id).Id).ToList();
        return ChangeLists(() => Change(LibraryTopicLists.Add(root, list, works)));
    }

    public TopicListChange RemoveFromTopicList(string list, IReadOnlyList<string> ids)
    {
        var works = ids.Select(id => Find(id).Id).ToList();
        return ChangeLists(() => Change(LibraryTopicLists.Remove(root, list, works)));
    }

    /// <summary>Puts a work of a list at a position, counted from 1.</summary>
    public TopicListWorks MoveInTopicList(string list, string id, int position)
    {
        var work = Find(id).Id;
        return ChangeLists(() => LibraryTopicLists.Move(root, list, work, position));
    }

    /// <summary>The topic lists a work is on.</summary>
    public TopicListRef[] TopicListsOf(string id)
    {
        var work = Find(id).Id;
        return Lists(() => LibraryTopicLists.Of(root, work).Select(l => new TopicListRef(l.Id.ToString(), l.Name)).ToArray());
    }

    /// <summary>A topic list in the form of the reading list, for MCP.</summary>
    public ReadingListResult ReadingList(string list)
    {
        var found = GetTopicList(list);
        return new ReadingListResult(
            found.List.Total,
            [.. found.Works.Select(w => new ReadingListItem(w.Id.ToString(), w.Title, [.. w.Authors], w.Year, [.. w.Formats], w.ReadStatus, w.ReadingListAt ?? string.Empty))],
            found.List.Name,
            found.List.Read);
    }

    /// <summary>Puts one work on a topic list or takes it off, with the answer of the reading list, for MCP.</summary>
    public ReadingListChange ChangeTopicList(string id, string list, bool add)
    {
        var work = Find(id);
        var change = add ? AddToTopicList(list, [work.Id.ToString()]) : RemoveFromTopicList(list, [work.Id.ToString()]);
        return new ReadingListChange(work.Id.ToString(), work.Title, add, change.Changed > 0, null, change.Name);
    }

    private static TopicListSummary Summary(TopicListProgress list) => new(list.Id.ToString(), list.Name, list.Total, list.Read);

    private static TopicListChange Change((TopicListProgress List, IReadOnlyList<Ulid> Changed) result) =>
        new(result.List.Id.ToString(), result.List.Name, result.List.Total, result.List.Read, result.Changed.Count);

    private T ChangeLists<T>(Func<T> change)
    {
        lock (_writeGate)
        {
            return Lists(change);
        }
    }

    private static T Lists<T>(Func<T> call)
    {
        try
        {
            return call();
        }
        catch (TopicListException e)
        {
            throw new LibraryException(e.Message, e.Problem switch
            {
                TopicListProblem.NotFound => LibraryErrorKind.NotFound,
                TopicListProblem.Conflict => LibraryErrorKind.Conflict,
                _ => LibraryErrorKind.Invalid,
            });
        }
        catch (IndexException e)
        {
            throw new LibraryException(e.Message);
        }
    }
}
