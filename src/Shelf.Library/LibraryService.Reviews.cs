using Shelf.Core.Model;
using Shelf.Index;
using Shelf.Organize;

namespace Shelf.Library;

public sealed partial class LibraryService
{
    /// <summary>The review of a work (F-REV-2): its Markdown text, empty without a review.</summary>
    /// <exception cref="LibraryException">NotFound: no such work.</exception>
    public ReviewText GetReview(string workId)
    {
        var work = FindWork(workId);
        return LibraryReviews.PathOf(root, work) is { } path && LibraryReviews.Read(root, work) is { } text
            ? new ReviewText(text, File.GetLastWriteTimeUtc(path))
            : new ReviewText(string.Empty, null);
    }

    /// <summary>
    /// Saves the review of a work as <c>review.md</c>, a notes file (F-REV-2). The old text goes to the trash, so
    /// <c>shelf undo</c> brings it back; an empty text removes the review (F-REV-3).
    /// </summary>
    /// <exception cref="LibraryException">NotFound: no such work.</exception>
    public ReviewText SaveReview(string workId, string content)
    {
        ArgumentNullException.ThrowIfNull(content);
        var work = FindWork(workId);
        lock (_writeGate)
        {
            try
            {
                LibraryReviews.Save(root, work, content);
            }
            catch (Exception e) when (e is LibraryEditException or SidecarException or JournalException or IndexException)
            {
                throw new LibraryException(e.Message, KindOf(e));
            }
        }

        return GetReview(workId);
    }

    private LibraryWork FindWork(string workId)
    {
        if (!WorkLookup.LooksLikeId(workId))
        {
            throw new LibraryException($"'{workId}' is not the ID of a work", LibraryErrorKind.NotFound);
        }

        return Find(workId);
    }
}
