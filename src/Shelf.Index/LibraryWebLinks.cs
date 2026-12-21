using Shelf.Core.Model;

namespace Shelf.Index;

/// <summary>
/// Addresses that belong to a work (F-LNK-8, F-LNK-9): written to its sidecar only, in the order they were added. The index
/// does not hold them; they are read from the sidecar.
/// </summary>
public static class LibraryWebLinks
{
    /// <summary>
    /// Adds a web link to a work. On an address the work has already the note replaces the old one if it is given; <c>null</c>
    /// leaves it as it is, an empty text removes it.
    /// </summary>
    /// <exception cref="LibraryEditException">The text is no http(s) address, or the note is too long or has several lines.</exception>
    public static LinkChange Add(string root, LibraryWork work, string url, string? note)
    {
        var address = Address(url);
        var wanted = LibraryLinks.Clean(note);
        var path = LibraryEditor.SidecarPath(root, work);
        var sidecar = SidecarStore.Read(path);
        var links = sidecar.WebLinks.ToList();
        var index = links.FindIndex(l => l.Url == address);
        if (index < 0)
        {
            links.Add(new WebLink(address, string.IsNullOrEmpty(wanted) ? null : wanted));
        }
        else
        {
            var current = links[index];
            var next = wanted is null ? current.Note : wanted.Length == 0 ? null : wanted;
            if (next == current.Note)
            {
                return new LinkChange(false);
            }

            links[index] = current with { Note = next };
        }

        SidecarStore.Write(path, sidecar with { WebLinks = links });
        LibraryEditor.Reconcile(root);
        return new LinkChange(true);
    }

    /// <summary>Takes a web link away from a work.</summary>
    /// <exception cref="LibraryEditException">The work has no web link with that address (<see cref="LibraryEditException.NotFound"/>).</exception>
    public static LinkChange Remove(string root, LibraryWork work, string url)
    {
        var address = url.Trim();
        var path = LibraryEditor.SidecarPath(root, work);
        var sidecar = SidecarStore.Read(path);
        if (sidecar.WebLinks.All(l => l.Url != address))
        {
            throw new LibraryEditException($"\"{work.Title}\" has no web link {address}", notFound: true);
        }

        SidecarStore.Write(path, sidecar with { WebLinks = [.. sidecar.WebLinks.Where(l => l.Url != address)] });
        LibraryEditor.Reconcile(root);
        return new LinkChange(true);
    }

    /// <summary>The web links of a work as its sidecar has them.</summary>
    public static IReadOnlyList<WebLink> List(string root, LibraryWork work) =>
        SidecarStore.Read(LibraryEditor.SidecarPath(root, work)).WebLinks;

    /// <summary>Whether a reference given on the command line is meant as an address rather than a work.</summary>
    public static bool LooksLikeAddress(string reference) => reference.Contains("://", StringComparison.Ordinal);

    /// <summary>The web links of the target, then those of the source that the target does not have (F-LNK-9).</summary>
    internal static IReadOnlyList<WebLink> Merge(WorkSidecar source, WorkSidecar target) =>
        [.. target.WebLinks, .. source.WebLinks.Where(l => target.WebLinks.All(t => t.Url != l.Url))];

    private static string Address(string url)
    {
        var address = url.Trim();
        return WebLink.IsAddress(address) ? address : throw new LibraryEditException($"{address} is not a web address (http or https)");
    }
}
