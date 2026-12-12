namespace Shelf.Core.Model;

/// <summary>
/// The spelling of every level that is already in use, so that a new tag does not open a second folder that differs
/// only in case (F-TAG-8). The first spelling that is seen wins.
/// </summary>
public sealed class TagSpellings
{
    private readonly Dictionary<string, string> _paths = new(TagNames.Comparer);

    public TagSpellings(IEnumerable<string> existing)
    {
        ArgumentNullException.ThrowIfNull(existing);
        foreach (var tag in existing)
        {
            Apply(tag);
        }
    }

    /// <summary>The tag with every level spelled as in use; the levels that are new are remembered.</summary>
    public string Apply(string tag)
    {
        ArgumentNullException.ThrowIfNull(tag);
        var spelled = string.Empty;
        foreach (var part in tag.Split(TagNames.Separator))
        {
            var path = spelled.Length == 0 ? part : spelled + TagNames.Separator + part;
            if (!_paths.TryGetValue(path, out var known))
            {
                _paths[path] = known = path;
            }

            spelled = known;
        }

        return spelled;
    }
}
