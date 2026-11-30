using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.WebUtilities;

namespace Shelf.Mcp.Http;

/// <summary>The one error format of the server: <c>application/problem+json</c> with <c>status</c>, <c>title</c> and <c>detail</c>.</summary>
internal static class Problems
{
    public const string ContentType = "application/problem+json";

    public static Task WriteAsync(HttpContext context, int status, string? detail = null)
    {
        var response = context.Response;
        response.StatusCode = status;
        response.ContentType = ContentType;
        var title = ReasonPhrases.GetReasonPhrase(status);

        // Bytes, not WriteAsync(string): that would add "; charset=utf-8" to a type that is UTF-8 by definition.
        var body = JsonSerializer.SerializeToUtf8Bytes(new Problem(status, title, detail), ProblemJson.Default.Problem);
        response.ContentLength = body.Length;
        return response.Body.WriteAsync(body).AsTask();
    }
}

/// <summary>A problem document; <paramref name="Detail"/> is left out when there is none.</summary>
internal sealed record Problem(int Status, string Title, [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] string? Detail);

[JsonSourceGenerationOptions(JsonSerializerDefaults.Web)]
[JsonSerializable(typeof(Problem))]
internal sealed partial class ProblemJson : JsonSerializerContext;
