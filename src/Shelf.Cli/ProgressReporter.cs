using System.Diagnostics;
using System.Text.Json;

namespace Shelf.Cli;

/// <summary>
/// Writes the progress of a long run as NDJSON to standard error (F-JOB-1): <c>{"phase":"index","done":3,"total":10}</c>, one line
/// each. A watcher (the web app) reads them. At most one line per phase every 200 ms, but the first and the last of a phase always
/// come, so that a bar starts at 0 and ends at the total. Without <c>--progress</c> it writes nothing.
/// </summary>
internal sealed class ProgressReporter(TextWriter stderr, bool enabled)
{
    private static readonly TimeSpan Interval = TimeSpan.FromMilliseconds(200);

    private readonly Stopwatch _clock = Stopwatch.StartNew();
    private string? _phase;
    private TimeSpan _last;

    public bool Enabled => enabled;

    public static ProgressReporter From(System.CommandLine.ParseResult parseResult, System.CommandLine.Option<string?> option, TextWriter stderr) =>
        new(stderr, parseResult.GetValue(option) == "ndjson");

    public void Report(string phase, int done, int total)
    {
        if (!enabled)
        {
            return;
        }

        var edge = phase != _phase || done >= total;
        if (!edge && _clock.Elapsed - _last < Interval)
        {
            return;
        }

        _phase = phase;
        _last = _clock.Elapsed;
        stderr.WriteLine(JsonSerializer.Serialize(new Line(phase, done, total), ProgressJson.Default.Line));
    }

    internal sealed record Line(string Phase, int Done, int Total);
}

[System.Text.Json.Serialization.JsonSourceGenerationOptions(JsonSerializerDefaults.Web)]
[System.Text.Json.Serialization.JsonSerializable(typeof(ProgressReporter.Line))]
internal sealed partial class ProgressJson : System.Text.Json.Serialization.JsonSerializerContext;
