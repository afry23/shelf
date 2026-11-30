using System.CommandLine;

namespace Shelf.Cli;

/// <summary>Options that apply to every command (PRD 7.1).</summary>
internal static class GlobalOptions
{
    /// <summary>Creates the recursive <c>--json</c> option. One instance per command tree.</summary>
    public static Option<bool> CreateJson() => new("--json")
    {
        Description = "Write machine-readable JSON to standard output",
        Recursive = true,
    };

    /// <summary>The recursive <c>--progress</c> option (F-JOB-1): <c>ndjson</c> writes progress lines to standard error, for a program that watches a long run.</summary>
    public static Option<string?> CreateProgress()
    {
        var option = new Option<string?>("--progress")
        {
            Description = "Write progress as one JSON object per line to standard error; the only format is ndjson",
            Recursive = true,
        };
        option.Validators.Add(result =>
        {
            if (result.GetValueOrDefault<string?>() is { } value && value != "ndjson")
            {
                result.AddError($"--progress must be ndjson, not '{value}'");
            }
        });
        return option;
    }
}
