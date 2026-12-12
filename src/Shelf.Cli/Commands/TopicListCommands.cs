using System.CommandLine;
using System.Text.Json;
using Shelf.Core.Model;
using Shelf.Index;

namespace Shelf.Cli.Commands;

/// <summary>The part of <c>shelf readlist</c> that is about topic lists (F-LST-6).</summary>
internal static class TopicListCommands
{
    public static Option<string?> ListOption() => new("--list") { Description = "A topic list, by its name or ID, in place of the general reading list" };

    public static void AddTo(Command command, Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        command.Subcommands.Add(Lists(json, stdout, stderr, environment));
        command.Subcommands.Add(Named("create", "Create a topic list", ["name"], json, stdout, stderr, environment,
            (root, args) => (LibraryTopicLists.Create(root, args[0]), "Created")));
        command.Subcommands.Add(Named("rename", "Rename a topic list", ["list", "name"], json, stdout, stderr, environment,
            (root, args) => (LibraryTopicLists.Rename(root, args[0], args[1]), "Renamed to")));
        command.Subcommands.Add(Named("delete", "Delete a topic list; the works stay", ["list"], json, stdout, stderr, environment,
            (root, args) => (LibraryTopicLists.Delete(root, args[0]), "Deleted")));
        command.Subcommands.Add(Move(json, stdout, stderr, environment));
    }

    public static int Change(LibraryContext context, CliEnvironment environment, string list, string[] references, bool add, bool json, TextWriter stdout, TextWriter stderr) =>
        Guard(stderr, () =>
        {
            var works = new List<LibraryWork>();
            var failed = false;
            foreach (var reference in references)
            {
                try
                {
                    works.Add(WorkSupport.Resolve(context, environment, reference));
                }
                catch (LibraryEditException e)
                {
                    stderr.WriteLine($"error: {e.Message}");
                    failed = true;
                }
            }

            var ids = works.Select(w => w.Id).ToList();
            var (progress, changed) = add ? LibraryTopicLists.Add(context.Root, list, ids) : LibraryTopicLists.Remove(context.Root, list, ids);
            if (json)
            {
                stdout.WriteLine(JsonOutput.Write(writer =>
                {
                    writer.WriteStartObject();
                    JsonOutput.Property(writer, "list", progress.Name);
                    writer.WriteStartArray("works");
                    foreach (var work in works)
                    {
                        writer.WriteStartObject();
                        JsonOutput.Property(writer, "id", work.Id.ToString());
                        JsonOutput.Property(writer, "title", work.Title);
                        JsonOutput.Property(writer, "onList", add);
                        JsonOutput.Property(writer, "changed", changed.Contains(work.Id));
                        writer.WriteEndObject();
                    }

                    writer.WriteEndArray();
                    writer.WriteEndObject();
                }));
            }
            else
            {
                foreach (var work in works)
                {
                    var verb = (add, changed.Contains(work.Id)) switch
                    {
                        (true, true) => "Put on",
                        (true, false) => "Already on",
                        (false, true) => "Taken off",
                        _ => "Not on",
                    };
                    stdout.WriteLine($"{verb} '{progress.Name}': {work.Title}");
                }
            }

            return failed ? ExitCodes.Error : ExitCodes.Success;
        });

    public static int Show(LibraryContext context, string list, bool json, TextWriter stdout, TextWriter stderr) =>
        Guard(stderr, () =>
        {
            Write(LibraryTopicLists.Show(context.Root, list), json, stdout);
            return ExitCodes.Success;
        });

    private static Command Lists(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var library = LibraryContext.CreateOption();
        var command = new Command("lists", "Show the topic lists and how far they are read");
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            return Guard(stderr, () =>
            {
                var lists = LibraryTopicLists.All(context.Root);
                if (parseResult.GetValue(json))
                {
                    stdout.WriteLine(JsonOutput.Write(writer =>
                    {
                        writer.WriteStartObject();
                        writer.WriteStartArray("lists");
                        foreach (var list in lists)
                        {
                            writer.WriteStartObject();
                            WriteProgress(writer, list);
                            writer.WriteEndObject();
                        }

                        writer.WriteEndArray();
                        writer.WriteEndObject();
                    }));
                }
                else if (lists.Count == 0)
                {
                    stdout.WriteLine("There are no topic lists.");
                }
                else
                {
                    foreach (var list in lists)
                    {
                        stdout.WriteLine($"{list.Name}  {list.Read} of {list.Total} read");
                    }
                }

                return ExitCodes.Success;
            });
        });
        return command;
    }

    private static Command Named(
        string name, string description, string[] arguments, Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment,
        Func<string, string[], (TopicListProgress List, string Verb)> change)
    {
        var library = LibraryContext.CreateOption();
        var command = new Command(name, description);
        var values = arguments.Select(a => new Argument<string>(a) { Description = a == "list" ? "Name or ID of the list" : "The new name" }).ToList();
        values.ForEach(command.Arguments.Add);
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            return Guard(stderr, () =>
            {
                var (list, verb) = change(context.Root, [.. values.Select(v => parseResult.GetRequiredValue(v))]);
                if (parseResult.GetValue(json))
                {
                    stdout.WriteLine(JsonOutput.Write(writer =>
                    {
                        writer.WriteStartObject();
                        WriteProgress(writer, list);
                        writer.WriteEndObject();
                    }));
                }
                else
                {
                    stdout.WriteLine($"{verb}: {list.Name}");
                }

                return ExitCodes.Success;
            });
        });
        return command;
    }

    private static Command Move(Option<bool> json, TextWriter stdout, TextWriter stderr, CliEnvironment environment)
    {
        var work = WorkSupport.Argument();
        var position = new Argument<int>("position") { Description = "The new place in the list, 1 is the first" };
        var list = new Option<string>("--list") { Description = "The topic list, by its name or ID", Required = true };
        var library = LibraryContext.CreateOption();
        var command = new Command("move", "Put a work of a topic list at another place");
        command.Arguments.Add(work);
        command.Arguments.Add(position);
        command.Options.Add(list);
        command.Options.Add(library);
        command.SetAction(parseResult =>
        {
            var context = LibraryContext.Open(parseResult.GetValue(library), environment, stderr);
            return Guard(stderr, () =>
            {
                try
                {
                    var moved = WorkSupport.Resolve(context, environment, parseResult.GetRequiredValue(work));
                    Write(LibraryTopicLists.Move(context.Root, parseResult.GetRequiredValue(list), moved.Id, parseResult.GetValue(position)), parseResult.GetValue(json), stdout);
                    return ExitCodes.Success;
                }
                catch (LibraryEditException e)
                {
                    stderr.WriteLine($"error: {e.Message}");
                    return ExitCodes.Error;
                }
            });
        });
        return command;
    }

    private static void Write(TopicListWorks list, bool json, TextWriter stdout)
    {
        if (json)
        {
            stdout.WriteLine(JsonOutput.Write(writer =>
            {
                writer.WriteStartObject();
                WriteProgress(writer, list.List);
                writer.WriteStartArray("works");
                foreach (var w in list.Works)
                {
                    writer.WriteStartObject();
                    JsonOutput.Property(writer, "id", w.Id.ToString());
                    JsonOutput.Property(writer, "title", w.Title);
                    WorkSupport.WriteStrings(writer, "authors", w.Authors);
                    JsonOutput.Property(writer, "readStatus", w.ReadStatus);
                    writer.WriteEndObject();
                }

                writer.WriteEndArray();
                writer.WriteEndObject();
            }));
            return;
        }

        stdout.WriteLine($"{list.List.Name}: {list.List.Read} of {list.List.Total} read");
        for (var i = 0; i < list.Works.Count; i++)
        {
            var w = list.Works[i];
            var done = w.ReadStatus == "read" ? "x" : " ";
            var authors = w.Authors.Count == 0 ? string.Empty : "  " + string.Join(", ", w.Authors);
            stdout.WriteLine($"{i + 1,3}. [{done}] {w.Id}  {w.Title}{authors}");
        }
    }

    private static void WriteProgress(Utf8JsonWriter writer, TopicListProgress list)
    {
        JsonOutput.Property(writer, "id", list.Id.ToString());
        JsonOutput.Property(writer, "name", list.Name);
        JsonOutput.Property(writer, "total", list.Total);
        JsonOutput.Property(writer, "read", list.Read);
    }

    private static int Guard(TextWriter stderr, Func<int> action)
    {
        try
        {
            return action();
        }
        catch (TopicListException e)
        {
            stderr.WriteLine($"error: {e.Message}");
            return ExitCodes.Error;
        }
    }
}
