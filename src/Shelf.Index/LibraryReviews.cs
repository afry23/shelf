using System.Text;
using Shelf.Core.Model;
using Shelf.Organize;

namespace Shelf.Index;

/// <summary>
/// The review of a work (F-REV-1 to F-REV-4, ADR 0027): the notes file <c>review.md</c> in the folder of the work. It is
/// written through the same path as any file of a work (journal, trash, undo), so organize, merge, split and reindex carry it.
/// </summary>
public static class LibraryReviews
{
    /// <summary>The name of the review file.</summary>
    public const string FileName = "review.md";

    /// <summary>The path of the review of a work, or null when the work has none.</summary>
    public static string? PathOf(string root, LibraryWork work)
    {
        var sidecar = LibraryEditor.Read(root, work);
        return sidecar.Files.Any(f => f.Role == FileRole.Notes && string.Equals(f.Name, FileName, StringComparison.Ordinal))
            ? Path.Combine(root, work.Directory, FileName)
            : null;
    }

    /// <summary>The Markdown text of the review, null without one.</summary>
    public static string? Read(string root, LibraryWork work) =>
        PathOf(root, work) is { } path && File.Exists(path) ? File.ReadAllText(path, Encoding.UTF8) : null;

    /// <summary>
    /// Creates, replaces or (with an empty text) removes the review. The old text goes to the trash, so <c>shelf undo</c> brings it
    /// back. Returns true when something changed.
    /// </summary>
    /// <exception cref="LibraryEditException"/>
    public static bool Save(string root, LibraryWork work, string content)
    {
        ArgumentNullException.ThrowIfNull(content);
        var current = Read(root, work);
        if (string.IsNullOrWhiteSpace(content))
        {
            if (current is null)
            {
                return false;
            }

            LibraryDeleter.DeleteFile(root, work, FileName, root);
            return true;
        }

        if (string.Equals(current, content, StringComparison.Ordinal))
        {
            return false;
        }

        var folder = Path.Combine(root, ".shelf", "uploads", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(folder);
        try
        {
            var source = Path.Combine(folder, FileName);
            File.WriteAllText(source, content, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
            LibraryFiles.AddFile(root, work, source, new AddOptions(Replace: current is null ? null : FileName, Notes: true, KeepName: current is not null), root);
        }
        finally
        {
            Directory.Delete(folder, recursive: true);
        }

        return true;
    }

    /// <summary>The Markdown export of a work with its review as the last section (F-REV-4).</summary>
    public static string WithReview(string root, LibraryWork work, string markdown)
    {
        ArgumentNullException.ThrowIfNull(markdown);
        return Read(root, work) is { } text && Body(text) is { Length: > 0 } body
            ? markdown.TrimEnd('\n') + "\n\n## Review\n\n" + body + "\n"
            : markdown;
    }

    /// <summary>The text of a review without its front matter and without blank edges.</summary>
    public static string Body(string markdown)
    {
        ArgumentNullException.ThrowIfNull(markdown);
        var text = markdown.Replace("\r\n", "\n", StringComparison.Ordinal).TrimStart('\uFEFF');
        if (text.StartsWith("---\n", StringComparison.Ordinal) && text.IndexOf("\n---", 3, StringComparison.Ordinal) is var end and >= 0)
        {
            var rest = text.IndexOf('\n', end + 1);
            text = rest < 0 ? string.Empty : text[(rest + 1)..];
        }

        return text.Trim();
    }
}
