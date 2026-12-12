using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;

namespace Shelf.Core.Model;

/// <summary>A reading list for a topic (F-LST-1): a name and works in the order a person means to read them.</summary>
public sealed record TopicList(Ulid Id, string Name, IReadOnlyList<Ulid> Works);

public enum TopicListProblem
{
    Invalid,
    NotFound,
    Conflict,
}

/// <summary><c>.shelf/lists.json</c> cannot be read or written, or a change to a list cannot be made.</summary>
public sealed class TopicListException(string message, TopicListProblem problem = TopicListProblem.Invalid, Exception? innerException = null)
    : Exception(message, innerException)
{
    public TopicListProblem Problem { get; } = problem;
}

/// <summary>
/// The topic lists of a library: <c>.shelf/lists.json</c> (schema 1), the source of truth (F-LST-1, F-LST-2). A list keeps the
/// IDs of its works, also of works that are not in the library for now (in the trash): a restore brings them back. Names are
/// not case sensitive. Changes replace the file atomically.
/// </summary>
public sealed class TopicLists
{
    public const string FileName = "lists.json";
    public const int CurrentSchema = 1;
    public const int MaxNameLength = 60;

    /// <summary>The name of the general list (F-RLS-1), which no topic list may take.</summary>
    public const string ReservedName = "Reading list";

    private static readonly JsonWriterOptions WriterOptions = new()
    {
        Indented = true,
        NewLine = "\n",
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    private readonly List<TopicList> _items;

    public TopicLists(IEnumerable<TopicList>? items = null) => _items = [.. items ?? []];

    public IReadOnlyList<TopicList> Items => _items;

    public static string PathFor(string libraryRoot) => Path.Combine(libraryRoot, ".shelf", FileName);

    /// <summary>The list with this ID or name.</summary>
    /// <exception cref="TopicListException">NotFound.</exception>
    public TopicList Get(string reference) => _items[IndexOf(reference)];

    /// <exception cref="TopicListException">The name cannot be kept.</exception>
    public TopicList Create(string name)
    {
        var list = new TopicList(Ulid.New(), CheckName(name, except: null), []);
        _items.Add(list);
        return list;
    }

    /// <exception cref="TopicListException">There is no such list, or the name cannot be kept.</exception>
    public TopicList Rename(string reference, string name)
    {
        var index = IndexOf(reference);
        return _items[index] = _items[index] with { Name = CheckName(name, _items[index].Id) };
    }

    /// <exception cref="TopicListException">NotFound.</exception>
    public TopicList Delete(string reference)
    {
        var index = IndexOf(reference);
        var list = _items[index];
        _items.RemoveAt(index);
        return list;
    }

    /// <summary>Puts the works at the end, those that are not on the list yet.</summary>
    /// <returns>The works that were added.</returns>
    public IReadOnlyList<Ulid> Add(string reference, IEnumerable<Ulid> works)
    {
        var index = IndexOf(reference);
        var list = _items[index];
        var added = works.Distinct().Where(w => !list.Works.Contains(w)).ToList();
        _items[index] = list with { Works = [.. list.Works, .. added] };
        return added;
    }

    /// <returns>The works that were taken off.</returns>
    public IReadOnlyList<Ulid> Remove(string reference, IEnumerable<Ulid> works)
    {
        var index = IndexOf(reference);
        var list = _items[index];
        var removed = works.Distinct().Where(list.Works.Contains).ToList();
        _items[index] = list with { Works = [.. list.Works.Where(w => !removed.Contains(w))] };
        return removed;
    }

    /// <summary>
    /// Puts a work at a position, counted from 1 among the works that <paramref name="shown"/> accepts; a position beyond the
    /// end is the end. The works that are not shown stay behind their neighbor.
    /// </summary>
    /// <returns>Whether the order changed.</returns>
    /// <exception cref="TopicListException">The position is below 1, or the work is not on the list.</exception>
    public bool Move(string reference, Ulid work, int position, Func<Ulid, bool> shown)
    {
        var index = IndexOf(reference);
        var list = _items[index];
        if (position < 1)
        {
            throw new TopicListException($"the position must be 1 or more, not {position}");
        }

        if (!list.Works.Contains(work))
        {
            throw new TopicListException($"the work is not on the reading list '{list.Name}'", TopicListProblem.NotFound);
        }

        var order = list.Works.Where(w => w != work).ToList();
        var others = order.Where(shown).ToList();
        var at = position > others.Count
            ? order.Count
            : order.IndexOf(others[position - 1]);
        order.Insert(at, work);
        if (order.SequenceEqual(list.Works))
        {
            return false;
        }

        _items[index] = list with { Works = order };
        return true;
    }

    /// <summary>Puts <paramref name="to"/> where <paramref name="from"/> stands, on every list; a list keeps the first of the two (F-LST-5).</summary>
    /// <returns>Whether a list changed.</returns>
    public bool Replace(Ulid from, Ulid to)
    {
        var changed = false;
        for (var i = 0; i < _items.Count; i++)
        {
            if (!_items[i].Works.Contains(from))
            {
                continue;
            }

            _items[i] = _items[i] with { Works = [.. _items[i].Works.Select(w => w == from ? to : w).Distinct()] };
            changed = true;
        }

        return changed;
    }

    private int IndexOf(string reference)
    {
        ArgumentNullException.ThrowIfNull(reference);
        var index = Ulid.TryParse(reference, out var id) ? _items.FindIndex(l => l.Id == id) : -1;
        if (index < 0)
        {
            var name = reference.Trim();
            index = _items.FindIndex(l => string.Equals(l.Name, name, StringComparison.OrdinalIgnoreCase));
        }

        return index >= 0 ? index : throw new TopicListException($"no reading list '{reference}'", TopicListProblem.NotFound);
    }

    private string CheckName(string name, Ulid? except)
    {
        ArgumentNullException.ThrowIfNull(name);
        name = name.Trim().Normalize(NormalizationForm.FormC);
        if (name.Length == 0 || name.Any(char.IsControl))
        {
            throw new TopicListException("a reading list needs a name of one line");
        }

        if (name.Length > MaxNameLength)
        {
            throw new TopicListException($"the name of a reading list has at most {MaxNameLength} characters");
        }

        if (string.Equals(name, ReservedName, StringComparison.OrdinalIgnoreCase))
        {
            throw new TopicListException($"the name '{ReservedName}' is reserved for the general reading list", TopicListProblem.Conflict);
        }

        return _items.Any(l => l.Id != except && string.Equals(l.Name, name, StringComparison.OrdinalIgnoreCase))
            ? throw new TopicListException($"there is a reading list '{name}' already", TopicListProblem.Conflict)
            : name;
    }

    /// <summary>Reads the lists of a library. A missing file is no lists.</summary>
    /// <exception cref="TopicListException"/>
    public static TopicLists Load(string libraryRoot)
    {
        var path = PathFor(libraryRoot);
        string text;
        try
        {
            text = File.ReadAllText(path, new UTF8Encoding(false, throwOnInvalidBytes: true));
        }
        catch (Exception e) when (e is FileNotFoundException or DirectoryNotFoundException)
        {
            return new TopicLists();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or DecoderFallbackException)
        {
            throw new TopicListException($"{path}: cannot read file: {e.Message}", innerException: e);
        }

        try
        {
            using var document = JsonDocument.Parse(text);
            var root = document.RootElement;
            if (root.ValueKind != JsonValueKind.Object
                || !root.TryGetProperty("schema", out var schema)
                || schema.ValueKind != JsonValueKind.Number
                || !schema.TryGetInt32(out var version))
            {
                throw new TopicListException($"{path}: needs a number 'schema'");
            }

            if (version > CurrentSchema)
            {
                throw new TopicListException($"{path}: schema {version} is newer than this version of shelf understands ({CurrentSchema})");
            }

            var items = new List<TopicList>();
            if (root.TryGetProperty("lists", out var lists) && lists.ValueKind == JsonValueKind.Array)
            {
                foreach (var entry in lists.EnumerateArray())
                {
                    items.Add(Parse(entry, path));
                }
            }

            return new TopicLists(items);
        }
        catch (JsonException e)
        {
            throw new TopicListException($"{path}: not valid JSON: {e.Message}", innerException: e);
        }
    }

    private static TopicList Parse(JsonElement entry, string path)
    {
        if (entry.ValueKind != JsonValueKind.Object
            || !entry.TryGetProperty("id", out var id) || id.ValueKind != JsonValueKind.String || !Ulid.TryParse(id.GetString(), out var listId)
            || !entry.TryGetProperty("name", out var name) || name.ValueKind != JsonValueKind.String || string.IsNullOrWhiteSpace(name.GetString())
            || !entry.TryGetProperty("works", out var works) || works.ValueKind != JsonValueKind.Array)
        {
            throw new TopicListException($"{path}: every list needs an 'id', a 'name' and 'works'");
        }

        var ids = new List<Ulid>();
        foreach (var work in works.EnumerateArray())
        {
            ids.Add(work.ValueKind == JsonValueKind.String && Ulid.TryParse(work.GetString(), out var workId)
                ? workId
                : throw new TopicListException($"{path}: '{work}' is not the ID of a work"));
        }

        return new TopicList(listId, name.GetString()!, ids);
    }

    /// <summary>Writes the file atomically.</summary>
    /// <exception cref="TopicListException"/>
    public void Save(string libraryRoot)
    {
        var path = PathFor(libraryRoot);
        var temporary = $"{path}.{Guid.NewGuid():N}.tmp";
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                using (var writer = new Utf8JsonWriter(stream, WriterOptions))
                {
                    writer.WriteStartObject();
                    writer.WriteNumber("schema", CurrentSchema);
                    writer.WriteStartArray("lists");
                    foreach (var list in _items)
                    {
                        writer.WriteStartObject();
                        writer.WriteString("id", list.Id.ToString());
                        writer.WriteString("name", list.Name);
                        writer.WriteStartArray("works");
                        foreach (var work in list.Works)
                        {
                            writer.WriteStringValue(work.ToString());
                        }

                        writer.WriteEndArray();
                        writer.WriteEndObject();
                    }

                    writer.WriteEndArray();
                    writer.WriteEndObject();
                }

                stream.WriteByte((byte)'\n');
                stream.Flush(flushToDisk: true);
            }

            File.Move(temporary, path, overwrite: true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            File.Delete(temporary);
            throw new TopicListException($"{path}: cannot write file: {e.Message}", innerException: e);
        }
    }
}
