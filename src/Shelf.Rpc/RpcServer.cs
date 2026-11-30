using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Shelf.Index;
using Shelf.Library;

namespace Shelf.Rpc;

/// <summary>
/// <c>shelf rpc</c>: the library over standard input and output, one JSON object per line (NDJSON; <c>docs/rpc.md</c>).
/// A request is <c>{"id","method","params"}</c>; the answer is <c>{"id","result"}</c> or <c>{"id","error":{"kind","message"}}</c>.
/// One request at a time, in the order they arrive. The server ends when its input ends or when it is cancelled.
/// Standard output carries the answers and nothing else.
/// </summary>
public static class RpcServer
{
    /// <summary>The version of the protocol that <c>status</c> reports. A change that breaks a client raises it.</summary>
    public const int Protocol = 1;

    // Readable text on the wire (an apostrophe stays one); the line is still one line, because a line break is escaped.
    private static readonly JsonSerializerOptions Wire = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    public static async Task RunAsync(RpcOptions options, Stream input, Stream output, CancellationToken cancellation)
    {
        using var handle = new LibraryHandle(options);
        var methods = new RpcMethods(handle, options);
        using var reader = new StreamReader(input, new UTF8Encoding(false));
        await using var writer = new StreamWriter(output, new UTF8Encoding(false), 1 << 16) { AutoFlush = false, NewLine = "\n" };

        while (!cancellation.IsCancellationRequested)
        {
            string? line;
            try
            {
                line = await reader.ReadLineAsync(cancellation);
            }
            catch (OperationCanceledException)
            {
                break;
            }

            if (line is null)
            {
                break;
            }

            if (string.IsNullOrWhiteSpace(line))
            {
                continue;
            }

            var answer = Handle(methods, line, cancellation);
            await writer.WriteLineAsync(answer);
            await writer.FlushAsync(CancellationToken.None);
        }
    }

    /// <summary>The answer to one line, as one line of JSON.</summary>
    internal static string Handle(RpcMethods methods, string line, CancellationToken cancellation)
    {
        JsonNode? id = null;
        try
        {
            JsonNode? request;
            try
            {
                request = JsonNode.Parse(line);
            }
            catch (JsonException e)
            {
                throw new LibraryException($"the request is not JSON: {e.Message}");
            }

            if (request is not JsonObject body)
            {
                throw new LibraryException("the request must be a JSON object with id, method and params");
            }

            id = body["id"]?.DeepClone();
            if (id is not null && id.GetValueKind() is not (JsonValueKind.Number or JsonValueKind.String))
            {
                id = null;
                throw new LibraryException("id must be a number or text");
            }

            var method = body["method"] is { } m && m.GetValueKind() == JsonValueKind.String ? m.GetValue<string>() : throw new LibraryException("method is required: text");
            var result = methods.Call(method, RpcParams.From(body["params"]), cancellation);
            return Compose(id, "result", result ?? new JsonObject());
        }
        catch (LibraryException e)
        {
            return Fail(id, e.Kind.ToString(), e.Message);
        }
        catch (IndexException e)
        {
            return Fail(id, "Index", e.Message);
        }
        catch (OperationCanceledException)
        {
            return Fail(id, "Failed", "the request was cancelled");
        }
        catch (Exception e) when (e is not OutOfMemoryException)
        {
            return Fail(id, "Failed", e.Message);
        }
    }

    private static string Fail(JsonNode? id, string kind, string message) =>
        Compose(id, "error", new JsonObject { ["kind"] = kind, ["message"] = message });

    private static string Compose(JsonNode? id, string name, JsonNode value) =>
        new JsonObject { ["id"] = id, [name] = value }.ToJsonString(Wire);
}
