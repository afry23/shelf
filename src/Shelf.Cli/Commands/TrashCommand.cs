using System.CommandLine;
using Shelf.Index;
using Shelf.Organize;

namespace Shelf.Cli.Commands;

/// <summary><c>shelf trash empty [--yes]</c> (F-DUP-4): the only way to delete files for good; a dry run unless <c>--yes</c>.</summary>
internal static class TrashCommand
{
    public static Command Create(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var command = new Command("trash", "Work with the trash of deleted files");
        command.Subcommands.Add(Empty(json, stdout, stderr, environment));
        command.Subcommands.Add(List(json, stdout, stderr, environment));
        command.Subcommands.Add(Restore(json, stdout, stderr, environment));
        return command;
    }

    private static Command List(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var library = LibraryContext.CreateOption();
        var command = new Command("list", "List what is in the trash, the newest deletion first (F-DUP-8)");
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            var runs = TrashBrowser.List(context.Root);
            if (parseResult.GetValue(json))
            {
                stdout.WriteLine(JsonOutput.Write(writer =>
                {
                    writer.WriteStartObject();
                    writer.WriteStartArray("runs");
                    foreach (var run in runs)
                    {
                        writer.WriteStartObject();
                        JsonOutput.Property(writer, "id", run.Id);
                        JsonOutput.Property(writer, "label", run.Label);
                        JsonOutput.Property(writer, "at", run.At.ToString("O", System.Globalization.CultureInfo.InvariantCulture));
                        JsonOutput.Property(writer, "restorable", run.Restorable);
                        writer.WriteNumber("bytes", run.Bytes);
                        writer.WriteStartArray("files");
                        foreach (var file in run.Files)
                        {
                            writer.WriteStringValue(file);
                        }

                        writer.WriteEndArray();
                        writer.WriteEndObject();
                    }

                    writer.WriteEndArray();
                    writer.WriteEndObject();
                }));
            }
            else if (runs.Count == 0)
            {
                stdout.WriteLine("Trash is empty.");
            }
            else
            {
                for (var i = 0; i < runs.Count; i++)
                {
                    var run = runs[i];
                    var label = run.Label.Length > 0 ? run.Label : "unknown";
                    stdout.WriteLine($"{i + 1,3}  {run.At.UtcDateTime:yyyy-MM-dd HH:mm}  {label}  {TextFormat.Plural(run.Files.Count, "file", "files")} ({TextFormat.Size(run.Bytes)}){(run.Restorable ? string.Empty : "  cannot be restored")}");
                    foreach (var file in run.Files)
                    {
                        stdout.WriteLine($"       {file}");
                    }
                }
            }

            return ExitCodes.Success;
        });
        return command;
    }

    private static Command Restore(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var entry = new Argument<string>("entry") { Description = "The number of the deletion in 'shelf trash list'" };
        var library = LibraryContext.CreateOption();
        var command = new Command("restore", "Take one deletion back out of the trash (F-DUP-8)");
        command.Arguments.Add(entry);
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            var runs = TrashBrowser.List(context.Root);
            var text = parseResult.GetValue(entry)!;
            if (!int.TryParse(text, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var number) || number < 1 || number > runs.Count)
            {
                stderr.WriteLine($"error: no such entry in the trash: {text}");
                return ExitCodes.Error;
            }

            var result = LibraryOrganizer.Restore(context.Root, runs[number - 1].Id);
            if (result is null)
            {
                stderr.WriteLine($"error: no such entry in the trash: {text} (it cannot be restored any more)");
                return ExitCodes.Error;
            }

            foreach (var skip in result.Skipped)
            {
                stderr.WriteLine($"warning: kept {skip.Path}: {skip.Reason}");
            }

            if (parseResult.GetValue(json))
            {
                stdout.WriteLine(JsonOutput.Write(writer =>
                {
                    writer.WriteStartObject();
                    JsonOutput.Property(writer, "label", result.Label);
                    JsonOutput.Property(writer, "reverted", result.Reverted);
                    JsonOutput.Property(writer, "skipped", result.Skipped.Count);
                    writer.WriteEndObject();
                }));
            }
            else
            {
                stdout.WriteLine($"Restored the {result.Label} run ({TextFormat.Plural(result.Reverted, "file", "files")} back)");
            }

            return result.Skipped.Count == 0 ? ExitCodes.Success : ExitCodes.Error;
        });
        return command;
    }

    private static Command Empty(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var yes = new Option<bool>("--yes") { Description = "Delete the files for good (without it, only show what would be deleted)" };
        var library = LibraryContext.CreateOption();
        var command = new Command("empty", "Delete everything in the trash for good (dry run unless --yes)");
        command.Options.Add(yes);
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            var doDelete = parseResult.GetValue(yes);
            var result = doDelete ? TrashEmptier.Empty(context.Root) : TrashEmptier.Measure(context.Root);
            if (parseResult.GetValue(json))
            {
                stdout.WriteLine(JsonOutput.Write(writer =>
                {
                    writer.WriteStartObject();
                    JsonOutput.Property(writer, "deleted", doDelete && result.Files > 0);
                    JsonOutput.Property(writer, "files", result.Files);
                    writer.WriteNumber("bytes", result.Bytes);
                    writer.WriteEndObject();
                }));
            }
            else if (result.Files == 0)
            {
                stdout.WriteLine("Trash is empty.");
            }
            else
            {
                var amount = $"{TextFormat.Plural(result.Files, "file", "files")} ({TextFormat.Size(result.Bytes)})";
                stdout.WriteLine(doDelete
                    ? $"Deleted {amount} for good."
                    : $"Would delete {amount} for good. Run with --yes to do it.");
            }

            return ExitCodes.Success;
        });
        return command;
    }
}
