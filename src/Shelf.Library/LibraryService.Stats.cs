using Shelf.Index;

namespace Shelf.Library;

public sealed partial class LibraryService
{
    /// <summary>The library in numbers and what was read (F-STA-2). Nothing is asked and nothing is changed.</summary>
    /// <exception cref="LibraryException">The index is missing or has another version.</exception>
    public StatsResult Stats()
    {
        LibraryStatistics stats;
        try
        {
            using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(root));
            stats = LibraryStatistics.Load(connection);
        }
        catch (IndexException e)
        {
            throw new LibraryException(e.Message);
        }

        static ReadingItem Item(ReadingActivity a) => new(
            a.Id.ToString(),
            a.Title,
            a.Status,
            a.LastReadAt is { } time ? Time(time) : null);

        return new StatsResult(
            stats.Works,
            stats.Files,
            stats.Bytes,
            stats.Authors,
            stats.Tags,
            new StatusCounts(stats.Unread, stats.Reading, stats.Read),
            [.. stats.Formats.Select(f => new FormatCount(f.Format, f.Files, f.Bytes))],
            [.. stats.Languages.Select(l => new LanguageCount(l.Language, l.Works))],
            stats.ReadWithoutDate,
            [.. stats.FinishedByMonth.Select(m => new MonthCount(m.Month, m.Works))],
            [.. stats.CurrentlyReading.Select(Item)],
            [.. stats.Recent.Select(Item)]);
    }

    /// <summary>The works that pass the filters of <paramref name="query"/>, counted (F-STA-4).</summary>
    /// <exception cref="LibraryException">The query is no filter, or the index is missing or has another version.</exception>
    public OverviewResult Overview(string? query)
    {
        var parsed = FilterQuery(query);
        LibraryOverview overview;
        try
        {
            using var connection = IndexDatabase.OpenRead(IndexDatabase.PathFor(root));
            overview = LibraryOverview.Load(connection, parsed);
        }
        catch (IndexException e)
        {
            throw new LibraryException(e.Message);
        }

        static ValueCount[] Values(IReadOnlyList<FacetCount> counts) => [.. counts.Select(c => new ValueCount(c.Value, c.Count))];

        return new OverviewResult(
            overview.Total,
            overview.Files,
            overview.Bytes,
            Values(overview.Formats),
            Values(overview.Years),
            Values(overview.Authors),
            Values(overview.Publishers),
            Values(overview.Languages),
            Values(overview.Statuses),
            Values(overview.Types),
            Values(overview.Tags),
            new MissingCounts(overview.WithoutTags, overview.WithoutYear, overview.WithoutAuthor, overview.WithoutLanguage, overview.WithoutPublisher));
    }
}
