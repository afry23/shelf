using System.IO.Pipes;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Reqnroll;
using Shelf.Cli;
using Xunit;

namespace Shelf.Specs.Steps;

/// <summary>
/// Steps for <c>shelf rpc</c>. The server runs in the test process; the steps write request lines to it over a pipe and read
/// the answers line by line, so a scenario sees exactly what a client sees. <c>{dir}</c> in a request is the working directory,
/// and <c>&lt;name&gt;</c> is a value that an earlier step remembered.
/// </summary>
[Binding]
public sealed class RpcSteps(ScenarioEnvironment environment, ConfigSteps workspace) : IDisposable
{
    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(30);

    private AnonymousPipeServerStream? _toServer;
    private AnonymousPipeServerStream? _fromServer;
    private AnonymousPipeClientStream? _serverInput;
    private AnonymousPipeClientStream? _serverOutput;
    private StreamWriter? _writer;
    private StreamReader? _reader;
    private Task<int>? _server;
    private CancellationTokenSource? _stop;
    private int _nextId = 1;
    private readonly Dictionary<string, string> _remembered = [];
    private JsonNode? _answer;
    private string _rawAnswer = string.Empty;
    private int _exitCode = int.MinValue;

    [Given("the rpc server is running on the library {string}")]
    [When("the rpc server is running on the library {string}")]
    public void GivenTheRpcServerIsRunning(string library)
    {
        Stop();
        _toServer = new AnonymousPipeServerStream(PipeDirection.Out, HandleInheritability.None);
        _fromServer = new AnonymousPipeServerStream(PipeDirection.In, HandleInheritability.None);
        _serverInput = new AnonymousPipeClientStream(PipeDirection.In, _toServer.ClientSafePipeHandle);
        _serverOutput = new AnonymousPipeClientStream(PipeDirection.Out, _fromServer.ClientSafePipeHandle);
        _writer = new StreamWriter(_toServer, new UTF8Encoding(false)) { AutoFlush = true, NewLine = "\n" };
        _reader = new StreamReader(_fromServer, new UTF8Encoding(false));
        _stop = new CancellationTokenSource();

        var cli = CliEnvironment
            .FromVariables(name => environment.Variables.GetValueOrDefault(name), stdoutIsTerminal: false)
            .WithDirectories(workspace.WorkingDirectory, Path.Combine(workspace.WorkingDirectory, CliSteps.HomeFolder))
            .WithMcpStreams(_serverInput, _serverOutput)
            .WithMetadataSources(environment.Online.Sources)
            .WithConverter(environment.Converter)
            .WithCancellation(_stop.Token);
        if (environment.Models is { } models)
        {
            cli = cli.WithModels(models.Catalog, models);
        }

        if (environment.Embedder is not null)
        {
            cli = cli.WithEmbedder(folder => environment.EmbedderFor(Path.GetFileName(folder.Directory)));
        }

        var path = Path.Combine(workspace.WorkingDirectory, library);
        _server = Task.Run(() => ShelfApp.Run(["rpc", "--library", path], new StringWriter(), new StringWriter(), cli));
    }

    [Given("I call rpc {string} with:")]
    [When("I call rpc {string} with:")]
    public void WhenICallRpcWith(string method, string parameters) => Send(method, Fill(parameters));

    [When("I call rpc {string}")]
    public void WhenICallRpc(string method) => Send(method, null);

    [When("I send an empty rpc line")]
    public void WhenISendAnEmptyLine() => _writer!.WriteLine();

    [When("I send the rpc line:")]
    public void WhenISendTheLine(string line)
    {
        _writer!.WriteLine(Fill(line).ReplaceLineEndings(" "));
        Read();
    }

    [Given("I remember the rpc result field {string} as {string}")]
    [When("I remember the rpc result field {string} as {string}")]
    [Then("I remember the rpc result field {string} as {string}")]
    public void WhenIRemember(string path, string name) =>
        _remembered[name] = Field(Result(), path)?.ToString() ?? throw new Xunit.Sdk.XunitException($"no field '{path}' in {_rawAnswer}");

    [When("I close the rpc input")]
    public void WhenICloseTheInput()
    {
        _writer!.Close();
        Assert.True(_server!.Wait(Timeout), "The rpc server did not end after its input was closed.");
        _exitCode = _server.Result;
    }

    [When("the rpc server is interrupted")]
    public void WhenTheServerIsInterrupted()
    {
        _stop!.Cancel();
        Assert.True(_server!.Wait(Timeout), "The rpc server did not end when it was cancelled.");
        _exitCode = _server.Result;
    }

    [Then("the rpc answer is a success")]
    public void ThenSuccess() => Assert.True(_answer!["result"] is not null && _answer["error"] is null, _rawAnswer);

    [Then("the rpc answer has the id {int}")]
    public void ThenIdNumber(int id) => Assert.Equal(id, _answer!["id"]!.GetValue<int>());

    [Then("the rpc answer has the id {string}")]
    public void ThenIdText(string id) => Assert.Equal(id, _answer!["id"]!.GetValue<string>());

    [Then("the rpc answer has no id")]
    public void ThenNoId() => Assert.True(_answer!["id"] is null, _rawAnswer);

    [Then("the rpc answer is an error of the kind {string}")]
    public void ThenError(string kind)
    {
        Assert.NotNull(_answer!["error"]);
        Assert.Null(_answer["result"]);
        Assert.Equal(kind, _answer["error"]!["kind"]!.GetValue<string>());
    }

    [Then("the rpc error message contains {string}")]
    public void ThenErrorContains(string text) => Assert.Contains(text, _answer!["error"]!["message"]!.GetValue<string>(), StringComparison.Ordinal);

    [Then("the rpc result field {string} is {string}")]
    public void ThenFieldText(string path, string expected) => Assert.Equal(Fill(expected), Field(Result(), path)?.ToString(), StringComparer.Ordinal);

    [Then("the rpc result field {string} is {int}")]
    public void ThenFieldNumber(string path, int expected) => Assert.Equal(expected.ToString(System.Globalization.CultureInfo.InvariantCulture), Field(Result(), path)?.ToString());

    [Then("the rpc result field {string} is null")]
    public void ThenFieldNull(string path) => Assert.Null(Field(Result(), path));

    [Then("the rpc result field {string} is not empty")]
    public void ThenFieldNotEmpty(string path) => Assert.False(string.IsNullOrEmpty(Field(Result(), path)?.ToString()));

    [Then("the rpc result field {string} is the number {float}")]
    public void ThenFieldFloat(string path, double expected) => Assert.Equal(expected, Field(Result(), path)!.GetValue<double>());

    [Then("the rpc result field {string} is true")]
    public void ThenFieldTrue(string path) => Assert.Equal("true", Field(Result(), path)?.ToJsonString());

    [Then("the rpc result field {string} is false")]
    public void ThenFieldFalse(string path) => Assert.Equal("false", Field(Result(), path)?.ToJsonString());

    [Then("the rpc result field {string} contains {string}")]
    public void ThenFieldContains(string path, string expected) => Assert.Contains(Fill(expected), Field(Result(), path)?.ToString(), StringComparison.Ordinal);

    [Then("the rpc result array {string} has {int} entries")]
    public void ThenArray(string path, int count) => Assert.Equal(count, Field(Result(), path)!.AsArray().Count);

    [Then("the rpc result contains {string}")]
    public void ThenResultContains(string text) => Assert.Contains(text, Result().ToJsonString(), StringComparison.Ordinal);

    [Then("the rpc result does not contain {string}")]
    public void ThenResultDoesNotContain(string text) => Assert.DoesNotContain(text, Result().ToJsonString(), StringComparison.Ordinal);

    [Then("the rpc answer is one line of JSON")]
    public void ThenOneLine()
    {
        Assert.DoesNotContain('\n', _rawAnswer);
        Assert.NotNull(JsonNode.Parse(_rawAnswer));
    }

    [Then("the rpc server ends with the exit code {int}")]
    public void ThenExitCode(int code) => Assert.Equal(code, _exitCode);

    public void Dispose() => Stop();

    private void Stop()
    {
        _stop?.Cancel();
        try
        {
            _writer?.Dispose();
        }
        catch (IOException)
        {
        }

        _reader?.Dispose();
        _server?.Wait(TimeSpan.FromSeconds(5));
        _toServer?.Dispose();
        _fromServer?.Dispose();
        _serverInput?.Dispose();
        _serverOutput?.Dispose();
        _stop?.Dispose();
        _stop = null;
        _server = null;
    }

    private void Send(string method, string? parameters)
    {
        var id = _nextId++;
        var request = new JsonObject { ["id"] = id, ["method"] = method };
        if (parameters is not null)
        {
            request["params"] = JsonNode.Parse(parameters);
        }

        _writer!.WriteLine(request.ToJsonString());
        Read();
    }

    private void Read()
    {
        var line = _reader!.ReadLineAsync().WaitAsync(Timeout).GetAwaiter().GetResult();
        _rawAnswer = line ?? throw new Xunit.Sdk.XunitException("The rpc server closed its output without an answer.");
        _answer = JsonNode.Parse(_rawAnswer);
    }

    private string Fill(string text)
    {
        text = text.Replace("{dir}", workspace.WorkingDirectory.Replace('\\', '/'), StringComparison.Ordinal);
        foreach (var (name, value) in _remembered)
        {
            text = text.Replace($"<{name}>", value, StringComparison.Ordinal);
        }

        return text;
    }

    private JsonNode Result() => _answer?["result"] ?? throw new Xunit.Sdk.XunitException($"the answer is not a success: {_rawAnswer}");

    /// <summary>A field by a path such as <c>items[0].title</c>.</summary>
    private static JsonNode? Field(JsonNode node, string path)
    {
        JsonNode? current = node;
        foreach (var part in path.Split('.'))
        {
            var bracket = part.IndexOf('[');
            var name = bracket < 0 ? part : part[..bracket];
            if (name.Length > 0)
            {
                current = current is JsonObject o && o.TryGetPropertyValue(name, out var next) ? next : null;
            }

            while (bracket >= 0 && current is not null)
            {
                var close = part.IndexOf(']', bracket);
                var index = int.Parse(part[(bracket + 1)..close], System.Globalization.CultureInfo.InvariantCulture);
                current = current is JsonArray a && index < a.Count ? a[index] : null;
                bracket = part.IndexOf('[', close);
            }

            if (current is null)
            {
                return null;
            }
        }

        return current;
    }
}
