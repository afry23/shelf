using System.Text.Json.Nodes;
using Reqnroll;
using Xunit;

namespace Shelf.Specs.Steps;

/// <summary>Steps for <c>--progress ndjson</c> (F-JOB-1): the progress lines on standard error, and a run that is stopped while it reports.</summary>
[Binding]
public sealed class ProgressSteps(CliSteps cli, ConfigSteps workspace)
{
    private JsonObject[] Lines() =>
        [.. cli.StandardError.Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => JsonNode.Parse(l.TrimEnd('\r'))!.AsObject())];

    [Given("the run is interrupted when standard error contains:")]
    public void GivenTheRunIsInterruptedWhen(string text) => cli.InterruptWhenStandardErrorContains(text.Trim());

    [Given("the folder {string} is deleted")]
    public void GivenTheFolderIsDeleted(string folder) => Directory.Delete(Path.Combine(workspace.WorkingDirectory, folder), recursive: true);

    [Then("every line of standard error is a progress line")]
    public void ThenEveryLineIsAProgressLine()
    {
        var lines = Lines();
        Assert.NotEmpty(lines);
        foreach (var line in lines)
        {
            Assert.NotNull(line["phase"]);
            Assert.NotNull(line["done"]);
            Assert.NotNull(line["total"]);
            Assert.True(line["done"]!.GetValue<int>() <= line["total"]!.GetValue<int>(), line.ToJsonString());
        }
    }

    [Then("the progress of the phase {string} starts at 0 and ends at {int} of {int}")]
    public void ThenThePhaseRuns(string phase, int done, int total)
    {
        var lines = Lines().Where(l => l["phase"]!.GetValue<string>() == phase).ToArray();
        Assert.NotEmpty(lines);
        Assert.Equal(0, lines[0]["done"]!.GetValue<int>());
        Assert.Equal(done, lines[^1]["done"]!.GetValue<int>());
        Assert.Equal(total, lines[^1]["total"]!.GetValue<int>());
    }

    [Then("the progress never goes back within a phase")]
    public void ThenTheProgressNeverGoesBack()
    {
        foreach (var group in Lines().GroupBy(l => l["phase"]!.GetValue<string>()))
        {
            var done = group.Select(l => l["done"]!.GetValue<int>()).ToArray();
            Assert.Equal(done.Order(), done);
        }
    }

    [Then("the progress has no phase {string}")]
    public void ThenNoPhase(string phase) => Assert.DoesNotContain(Lines(), l => l["phase"]!.GetValue<string>() == phase);
}
