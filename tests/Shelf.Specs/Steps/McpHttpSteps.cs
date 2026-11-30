using System.Globalization;
using System.Net;
using System.Text;
using System.Text.Json.Nodes;
using Microsoft.Extensions.Logging;
using Reqnroll;
using Shelf.Cli;
using Shelf.TestData;
using Xunit;

namespace Shelf.Specs.Steps;

/// <summary>
/// Steps for the MCP server over HTTP. The server runs in the test process on a free port (<c>--port 0</c>); the port is read from the
/// line that it announces on standard error. Requests go out with a plain <see cref="HttpClient"/> that follows no redirect
/// and keeps no cookies of its own, so that a scenario sees exactly what the server answered.
/// </summary>
[Binding]
public sealed class McpHttpSteps(ScenarioEnvironment environment, ConfigSteps workspace, CliSteps cli) : IDisposable
{
    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(30);

    private readonly HttpClient _http = new(new SocketsHttpHandler { AllowAutoRedirect = false, UseCookies = false });
    private readonly LockedWriter _stdout = new();
    private readonly LockedWriter _stderr = new();
    private CancellationTokenSource? _stop;
    private Task<int>? _server;
    private int _port;
    private HttpResponseMessage? _response;
    private string _body = string.Empty;
    private byte[] _bytes = [];

    /// <summary>The address of the running server, as a browser reaches it.</summary>
    public Uri BaseAddress => new($"http://127.0.0.1:{_port}/");

    /// <summary>The standard error of the running server.</summary>
    public string ServerErrors => _stderr.ToString();

    // ---- the server ----
    /// <summary>The MCP server over HTTP is the same host process with another command; the requests and the checks of the web steps apply to it.</summary>
    [Given("the MCP HTTP server is running on the library {string}")]
    [When("the MCP HTTP server is running on the library {string}")]
    public void GivenTheMcpHttpServerIsRunning(string library) => Start(library, string.Empty, "mcp", "--http");

    [Given("the MCP HTTP server is running on the library {string} with the arguments {string}")]
    [When("the MCP HTTP server is running on the library {string} with the arguments {string}")]
    public void GivenTheMcpHttpServerIsRunningWith(string library, string arguments) => Start(library, arguments, "mcp", "--http");

    [When("the server is interrupted")]
    public void WhenTheServerIsInterrupted() => _stop!.Cancel();

    [When("I run shelf with the arguments {string} while the MCP HTTP server is running")]
    public void WhenIRunShelfWhileTheServerRuns(string arguments) =>
        cli.WhenIRunShelfWithArguments(arguments.Replace("{port}", _port.ToString(CultureInfo.InvariantCulture), StringComparison.Ordinal));

    [Then("the server announced an address on loopback")]
    public void ThenTheServerAnnouncedLoopback() => Assert.Contains($"Listening on http://127.0.0.1:{_port}", _stderr.ToString());

    [Then("the server announced an address on all interfaces")]
    public void ThenTheServerAnnouncedAllInterfaces() => Assert.Contains($"Listening on http://0.0.0.0:{_port}", _stderr.ToString());

    [Then("the server wrote nothing to standard output")]
    public void ThenTheServerWroteNothing() => Assert.Equal(string.Empty, _stdout.ToString());

    [Then("the standard error of the server contains {string}")]
    public void ThenTheServerErrorContains(string text) => Assert.Contains(text, _stderr.ToString(), StringComparison.Ordinal);

    [Then("the standard error of the server does not contain {string}")]
    public void ThenTheServerErrorDoesNotContain(string text) => Assert.DoesNotContain(text, _stderr.ToString(), StringComparison.Ordinal);

    [Then("the server ends with the exit code {int}")]
    public void ThenTheServerEnds(int expected)
    {
        Assert.True(_server!.Wait(Timeout), "The server did not stop.");
        Assert.True(expected == _server.Result, $"Expected exit code {expected} but it was {_server.Result}. Standard error: {_stderr}");
    }

    [Given("I send {string} with the JSON:")]
    [When("I send {string} with the JSON:")]
    public void WhenISendWithTheJson(string request, string body) => Send(request, header: null, body);

    [Given("I send {string} with the header {string} and the JSON:")]
    [When("I send {string} with the header {string} and the JSON:")]
    public void WhenISendWithTheHeaderAndTheJson(string request, string header, string body) => Send(request, header, body);

    [Then("the response status is {int}")]
    public void ThenTheStatusIs(int status) =>
        Assert.True(status == (int)_response!.StatusCode, $"Expected status {status} but it was {(int)_response.StatusCode}. Body: {_body}");

    [Then("the response header {string} is {string}")]
    public void ThenTheHeaderIs(string name, string expected) => Assert.Equal(expected, Header(name));

    [Then("the response header {string} starts with {string}")]
    public void ThenTheHeaderStartsWith(string name, string prefix) => Assert.StartsWith(prefix, Header(name), StringComparison.Ordinal);

    public void Dispose()
    {
        Stop();
        _http.Dispose();
        _response?.Dispose();
    }

    private void Start(string library, string arguments, string command = "mcp", params string[] fixedArguments)
    {
        Stop();
        _stdout.Clear();
        _stderr.Clear();
        _stop = new CancellationTokenSource();
        var args = new List<string> { command };
        args.AddRange(fixedArguments);
        args.AddRange(["--library", Path.Combine(workspace.WorkingDirectory, library)]);
        var extra = ArgumentSplitter.Split(arguments);
        if (!extra.Contains("--port"))
        {
            args.AddRange(["--port", "0"]);
        }

        args.AddRange(extra);

        var shelf = CliEnvironment
            .FromVariables(name => environment.Variables.GetValueOrDefault(name), stdoutIsTerminal: false)
            .WithDirectories(workspace.WorkingDirectory, Path.Combine(workspace.WorkingDirectory, CliSteps.HomeFolder))
            .WithCancellation(_stop.Token);
        if (cli.MinimumLogLevel is { } level)
        {
            shelf = shelf.WithMinimumLogLevel(level);
        }

        if (environment.Models is { } models)
        {
            shelf = shelf.WithModels(models.Catalog, models);
        }

        if (environment.Embedder is not null)
        {
            shelf = shelf.WithEmbedder(folder => environment.EmbedderFor(Path.GetFileName(folder.Directory)));
        }

        // The server never reaches the internet: enrich asks the fake catalogs.
        shelf = shelf.WithMetadataSources(environment.Online.Sources).WithConverter(environment.Converter);

        _server = Task.Run(() => ShelfApp.Run([.. args], _stdout, _stderr, shelf));

        var deadline = DateTime.UtcNow + Timeout;
        while (!_stderr.ToString().Contains("Listening on ", StringComparison.Ordinal))
        {
            if (_server.IsCompleted)
            {
                Assert.Fail($"The server stopped with exit code {_server.Result}. Standard error: {_stderr}");
            }

            Assert.True(DateTime.UtcNow < deadline, $"The server did not start. Standard error: {_stderr}");
            Thread.Sleep(20);
        }

        var line = _stderr.ToString().Split('\n').First(l => l.StartsWith("Listening on ", StringComparison.Ordinal));
        _port = new Uri(line["Listening on ".Length..].Trim().Replace("0.0.0.0", "127.0.0.1", StringComparison.Ordinal)).Port;
    }

    private void Stop()
    {
        if (_server is null)
        {
            return;
        }

        _stop!.Cancel();
        _server.Wait(Timeout);
        _stop.Dispose();
        _server = null;
    }

    private void Send(string request, string? header, string? body = null)
    {
        var space = request.IndexOf(' ', StringComparison.Ordinal);
        var message = new HttpRequestMessage(new HttpMethod(request[..space]), $"http://127.0.0.1:{_port}{request[(space + 1)..]}");
        if (header is not null)
        {
            var colon = header.IndexOf(':', StringComparison.Ordinal);
            var name = header[..colon];
            var value = header[(colon + 1)..].Trim().Replace("{port}", _port.ToString(CultureInfo.InvariantCulture), StringComparison.Ordinal);
            if (name.Equals("Host", StringComparison.OrdinalIgnoreCase))
            {
                message.Headers.Host = value;
            }
            else
            {
                message.Headers.TryAddWithoutValidation(name, value);
            }
        }

        if (body is not null)
        {
            // The Streamable HTTP endpoint answers a request that does not accept both kinds of answer with 406.
            if (request[(space + 1)..].StartsWith("/mcp", StringComparison.Ordinal))
            {
                message.Headers.TryAddWithoutValidation("Accept", "application/json, text/event-stream");
            }

            var type = message.Method == HttpMethod.Patch ? "application/merge-patch+json" : "application/json";
            message.Content = new StringContent(body, Encoding.UTF8, type);
        }

        _response?.Dispose();
        _response = _http.SendAsync(message).WaitAsync(Timeout).GetAwaiter().GetResult();
        _bytes = _response.Content.ReadAsByteArrayAsync().WaitAsync(Timeout).GetAwaiter().GetResult();
        _body = Encoding.UTF8.GetString(_bytes);
    }

    private string? Header(string name)
    {
        var response = _response!;
        if (response.Headers.TryGetValues(name, out var values) || response.Content.Headers.TryGetValues(name, out values))
        {
            return string.Join(", ", values);
        }

        return null;
    }

    /// <summary>A writer that the server thread and the step thread can use at the same time.</summary>
    private sealed class LockedWriter : TextWriter
    {
        private readonly StringBuilder _text = new();
        private readonly Lock _gate = new();

        public override Encoding Encoding => Encoding.UTF8;

        public override void Write(char value)
        {
            lock (_gate)
            {
                _text.Append(value);
            }
        }

        public override void Write(string? value)
        {
            lock (_gate)
            {
                _text.Append(value);
            }
        }

        public override void WriteLine(string? value)
        {
            lock (_gate)
            {
                _text.Append(value).Append('\n');
            }
        }

        public void Clear()
        {
            lock (_gate)
            {
                _text.Clear();
            }
        }

        public override string ToString()
        {
            lock (_gate)
            {
                return _text.ToString();
            }
        }
    }
}
