using System.Globalization;
using System.Text.Json;
using Microsoft.Data.Sqlite;
using Shelf.Core.Grouping;
using Shelf.Core.Search;

namespace Shelf.Index;

/// <summary>
/// The works that pass the filters of a query, counted for the dashboard (F-STA-4). Each count follows the rule of the
/// filter that selects its value, so that a number and the list behind it agree. Unlike the facets of
/// <see cref="LibraryBrowse"/>, no list of values is cut off.
/// </summary>
public sealed record LibraryOverview(
    int Total,
    int Files,
    long Bytes,
    IReadOnlyList<FacetCount> Formats,
    IReadOnlyList<FacetCount> Years,
    IReadOnlyList<FacetCount> Authors,
    IReadOnlyList<FacetCount> Publishers,
    IReadOnlyList<FacetCount> Languages,
    IReadOnlyList<FacetCount> Statuses,
    IReadOnlyList<FacetCount> Types,
    IReadOnlyList<FacetCount> Tags,
    int WithoutTags,
    int WithoutYear,
    int WithoutAuthor,
    int WithoutLanguage,
    int WithoutPublisher)
{
    /// <param name="query">Filters (and exclusions) only, as for <see cref="LibraryBrowse.Browse"/>.</param>
    public static LibraryOverview Load(SqliteConnection connection, SearchQuery query)
    {
        ArgumentNullException.ThrowIfNull(connection);
        ArgumentNullException.ThrowIfNull(query);
        if (query.Include.Count > 0)
        {
            throw new ArgumentException("An overview takes filters only.", nameof(query));
        }

        var filter = LibrarySearch.BuildFilter(query);
        var selection = $"SELECT w.id FROM works w WHERE 1 = 1 {filter.AndSql}";

        var total = 0;
        int withoutYear = 0, withoutAuthor = 0, withoutLanguage = 0, withoutPublisher = 0;
        var years = new Tally();
        var authors = new Tally();
        var publishers = new Tally();
        var languages = new Tally();
        var statuses = new Tally();
        var types = new Tally();

        Read(connection, filter, $"SELECT w.year, w.authors_json, w.publisher, w.language, w.read_status, w.kind FROM works w WHERE w.id IN ({selection}) ORDER BY w.id", row =>
        {
            total++;
            if (row.IsDBNull(0))
            {
                withoutYear++;
            }
            else
            {
                years.Add(row.GetInt32(0).ToString(CultureInfo.InvariantCulture));
            }

            // "Unknown Author" stands for none, as in "has:author".
            var names = Names(row.GetString(1)).Where(n => n != AuthorNames.UnknownAuthor).ToList();
            if (names.Count == 0)
            {
                withoutAuthor++;
            }

            foreach (var name in names.Distinct(StringComparer.OrdinalIgnoreCase))
            {
                authors.Add(name);
            }

            if (row.IsDBNull(2))
            {
                withoutPublisher++;
            }
            else
            {
                publishers.Add(row.GetString(2).Replace("\"", string.Empty, StringComparison.Ordinal));
            }

            if (row.IsDBNull(3))
            {
                withoutLanguage++;
            }
            else
            {
                // "lang:en" finds "en-GB" too, so they are one.
                languages.Add(row.GetString(3).Split('-')[0].ToLowerInvariant());
            }

            statuses.Add(row.GetString(4));
            types.Add(row.GetString(5));
        });

        var formats = new Tally();
        Read(connection, filter, $"SELECT DISTINCT work_id, format FROM files WHERE role = 'book' AND work_id IN ({selection})", row => formats.Add(row.GetString(1)));

        var files = 0;
        var bytes = 0L;
        Read(connection, filter, $"SELECT COUNT(*), COALESCE(SUM(size), 0) FROM files WHERE work_id IN ({selection})", row =>
        {
            files = row.GetInt32(0);
            bytes = row.GetInt64(1);
        });

        // A folder holds a work once, however many of its tags lie below it (F-TAG-9).
        var folders = new Dictionary<string, (string Path, HashSet<string> Works)>(StringComparer.OrdinalIgnoreCase);
        var tagged = new HashSet<string>(StringComparer.Ordinal);
        Read(connection, filter, $"SELECT wt.work_id, t.path FROM work_tags wt JOIN tags t ON t.id = wt.tag_id WHERE wt.work_id IN ({selection}) ORDER BY t.path", row =>
        {
            var work = row.GetString(0);
            var path = row.GetString(1);
            tagged.Add(work);
            for (var end = path.IndexOf('/', StringComparison.Ordinal); ; end = path.IndexOf('/', end + 1))
            {
                var folder = end < 0 ? path : path[..end];
                if (!folders.TryGetValue(folder, out var entry))
                {
                    folders[folder] = entry = (folder, new HashSet<string>(StringComparer.Ordinal));
                }

                entry.Works.Add(work);
                if (end < 0)
                {
                    break;
                }
            }
        });

        return new LibraryOverview(
            total,
            files,
            bytes,
            formats.ByCount(),
            [.. years.ByCount().OrderBy(y => int.Parse(y.Value, CultureInfo.InvariantCulture))],
            authors.ByCount(),
            publishers.ByCount(),
            languages.ByCount(),
            statuses.ByCount(),
            types.ByCount(),
            [.. folders.Values.Select(f => new FacetCount(f.Path, f.Works.Count)).OrderBy(t => t.Value, StringComparer.OrdinalIgnoreCase)],
            total - tagged.Count,
            withoutYear,
            withoutAuthor,
            withoutLanguage,
            withoutPublisher);
    }

    // Counts values without regard to case; the spelling that came first is shown.
    private sealed class Tally
    {
        private readonly Dictionary<string, (string Value, int Count)> _counts = new(StringComparer.OrdinalIgnoreCase);

        public void Add(string value) =>
            _counts[value] = _counts.TryGetValue(value, out var known) ? (known.Value, known.Count + 1) : (value, 1);

        public List<FacetCount> ByCount() =>
            [.. _counts.Values
                .OrderByDescending(c => c.Count)
                .ThenBy(c => c.Value, StringComparer.OrdinalIgnoreCase)
                .Select(c => new FacetCount(c.Value, c.Count))];
    }

    private static void Read(SqliteConnection connection, LibrarySearch.Filter filter, string sql, Action<SqliteDataReader> row)
    {
        using var command = connection.CreateCommand();
        command.CommandText = sql;
        filter.Bind(command);
        using var reader = command.ExecuteReader();
        while (reader.Read())
        {
            row(reader);
        }
    }

    private static List<string> Names(string json)
    {
        using var document = JsonDocument.Parse(json);
        return [.. document.RootElement.EnumerateArray().Select(a => a.GetString()!)];
    }
}
