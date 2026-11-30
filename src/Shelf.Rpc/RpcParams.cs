using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using Shelf.Index;
using Shelf.Library;

namespace Shelf.Rpc;

/// <summary>
/// The <c>params</c> of a request. Every reader refuses a value of the wrong type with a reason that names the parameter,
/// as an <see cref="LibraryErrorKind.Invalid"/> error; a missing optional parameter is null.
/// </summary>
internal sealed class RpcParams(JsonObject values)
{
    public static RpcParams From(JsonNode? node) =>
        node switch
        {
            null => new RpcParams([]),
            JsonObject o => new RpcParams(o),
            _ => throw new LibraryException("params must be an object"),
        };

    public JsonObject Values => values;

    public bool Has(string name) => values.ContainsKey(name) && values[name] is not null;

    public string? Text(string name) =>
        Node(name) is not { } node ? null
        : node.GetValueKind() == JsonValueKind.String ? node.GetValue<string>()
        : throw new LibraryException($"{name} must be text");

    public string RequiredText(string name) =>
        Text(name) is { Length: > 0 } text ? text : throw new LibraryException($"{name} is required: text");

    public bool? Flag(string name) =>
        Node(name) is not { } node ? null
        : node.GetValueKind() is JsonValueKind.True or JsonValueKind.False ? node.GetValue<bool>()
        : throw new LibraryException($"{name} must be true or false");

    public int? Whole(string name) =>
        Node(name) is not { } node ? null
        : node.GetValueKind() == JsonValueKind.Number && node.AsValue().TryGetValue<int>(out var number) ? number
        : throw new LibraryException($"{name} must be a whole number");

    /// <summary>A whole number that is also accepted as text (<c>"20"</c>), so that a client can pass what it read from an address.</summary>
    public int? WholeFromText(string name, string message)
    {
        if (Node(name) is not { } node)
        {
            return null;
        }

        if (node.GetValueKind() == JsonValueKind.Number && node.AsValue().TryGetValue<int>(out var number))
        {
            return number;
        }

        return node.GetValueKind() == JsonValueKind.String && int.TryParse(node.GetValue<string>(), NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out number)
            ? number
            : throw new LibraryException(message);
    }

    public string[]? TextArray(string name) =>
        Node(name) is not { } node ? null
        : node is JsonArray array && array.All(t => t is not null && t.GetValueKind() == JsonValueKind.String) ? [.. array.Select(t => t!.GetValue<string>())]
        : throw new LibraryException($"{name} must be a list of text");

    public JsonObject? Object(string name) =>
        Node(name) is not { } node ? null
        : node as JsonObject ?? throw new LibraryException($"{name} must be an object");

    public JsonNode? Node(string name) => values.TryGetPropertyValue(name, out var node) ? node : null;

    /// <summary>The ID of a work. The service also reads folder and file paths; a client must not probe the disk with them.</summary>
    public string WorkId(string name = "id")
    {
        var id = RequiredText(name);
        return WorkLookup.LooksLikeId(id) ? id : throw new LibraryException($"no work matches '{id}'", LibraryErrorKind.NotFound);
    }

    public string? OptionalWorkId(string name) => Has(name) ? WorkId(name) : null;
}
