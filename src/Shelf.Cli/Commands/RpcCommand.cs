using System.CommandLine;
using Shelf.Rpc;

namespace Shelf.Cli.Commands;

/// <summary>
/// <c>shelf rpc</c> (F-RPC-1): the library as a long-running process that speaks JSON-RPC over standard input and output, one
/// JSON object per line, for the web app. Standard output carries the answers only; messages go to standard error. It ends
/// when its input ends or when it is stopped (SIGTERM, Ctrl-C). The protocol is described in <c>docs/rpc.md</c>.
/// </summary>
internal static class RpcCommand
{
    public static Command Create(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var library = LibraryContext.CreateOption();
        var command = new Command("rpc", "Run the JSON-RPC server on standard input and output, for the web app");
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            var options = new RpcOptions(context.Root, context.Settings, VersionInfo.Get(), environment.ModelCatalog, environment.EmbedderFactory, environment.MetadataSources, environment.Converter);
            try
            {
                RpcServer.RunAsync(options, environment.McpInput, environment.McpOutput, environment.Cancellation).GetAwaiter().GetResult();
            }
            catch (OperationCanceledException)
            {
                // SIGTERM or Ctrl-C: the app has stopped the process.
            }

            return ExitCodes.Success;
        });
        return command;
    }
}
