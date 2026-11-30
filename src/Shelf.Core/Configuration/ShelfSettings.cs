using Shelf.Core.Organization;

namespace Shelf.Core.Configuration;

/// <summary>Thresholds of the grouping cascade (PRD 6.3, F-GRP-6).</summary>
/// <param name="AutoMerge">Confidence from which a match is merged automatically.</param>
/// <param name="Review">Confidence from which a match becomes a review entry instead of a new work.</param>
/// <param name="MaxHamming">Largest SimHash Hamming distance that still counts as a match (needs review).</param>
/// <param name="AutoHamming">Largest SimHash Hamming distance that counts as a sure match.</param>
/// <param name="ProbableHamming">Largest SimHash Hamming distance between two works that makes them probable duplicates (F-DUP-3).</param>
/// <param name="ProbableCosine">Smallest cosine similarity of the vectors of two works that makes them probable duplicates (F-DUP-3).</param>
public sealed record GroupingSettings(double AutoMerge, double Review, int MaxHamming, int AutoHamming, int ProbableHamming = 3, double ProbableCosine = 0.95)
{
    public static GroupingSettings Default { get; } = new(0.9, 0.5, 5, 3);
}

/// <summary>How <c>shelf organize</c> names folders and files (F-ORG-1, F-ORG-2).</summary>
public sealed record OrganizeSettings(PathPattern Pattern, PathPattern PaperPattern)
{
    public static OrganizeSettings Default { get; } = new(PathPattern.Default, PathPattern.PaperDefault);
}

/// <summary>How <c>shelf fetch</c> finds a PDF (F-PAP-8).</summary>
/// <param name="UnpaywallEmail">The e-mail address that Unpaywall asks for with every request; without it Unpaywall is not asked.</param>
public sealed record FetchSettings(string? UnpaywallEmail)
{
    public static FetchSettings Default { get; } = new((string?)null);
}

/// <summary>How <c>shelf convert</c> turns a PDF into an EPUB (F-CNV-2).</summary>
/// <param name="Command">The converter as a template with <c>{input}</c> and <c>{output}</c>; without it nothing is converted.</param>
/// <param name="TimeoutSeconds">How long the converter may run.</param>
public sealed record ConvertSettings(string? Command, int TimeoutSeconds)
{
    public const int DefaultTimeoutSeconds = 600;
    public const int LargestTimeoutSeconds = 86400;

    public static ConvertSettings Default { get; } = new(null, DefaultTimeoutSeconds);
}

/// <summary>The embedding model for semantic search (F-SEM-1, F-SEM-8).</summary>
public sealed record SemanticSettings(string Model)
{
    public static SemanticSettings Default { get; } = new("multilingual-e5-small");
}

/// <summary>The MCP server (PRD 7.2).</summary>
/// <param name="MaxChars">Hard maximum for <c>maxChars</c> of the tool <c>read_passage</c>.</param>
/// <param name="ReadOnly">The tools that change something (<c>add_tags</c>, <c>remove_tags</c>, <c>add_note</c>) are not offered.</param>
/// <param name="Port">The port of <c>shelf mcp --http</c>; 0 lets the system choose one. Set in the global config only.</param>
/// <param name="Bind">The IP address of <c>shelf mcp --http</c>; a loopback address unless a token is set. Global config only.</param>
/// <param name="Token">The access token of <c>shelf mcp --http</c>; null when none is set (an empty value counts as none). Global config only: a token must not travel with a library folder.</param>
public sealed record McpSettings(int MaxChars, bool ReadOnly = false, int Port = McpSettings.DefaultHttpPort, string Bind = McpSettings.DefaultBind, string? Token = null)
{
    public const int DefaultMaxChars = 20_000;
    public const int LargestMaxChars = 1_000_000;

    /// <summary>The port of <c>shelf mcp --http</c>.</summary>
    public const int DefaultHttpPort = 8421;

    /// <summary>The address of <c>shelf mcp --http</c>: loopback only.</summary>
    public const string DefaultBind = "127.0.0.1";

    public static McpSettings Default { get; } = new(DefaultMaxChars);
}

/// <summary>The reader of the web interface (F-RDR-5).</summary>
/// <param name="PreferredFormat">The format that <c>Read</c> opens when a work has more than one: <c>epub</c> or <c>pdf</c>.</param>
public sealed record ReaderSettings(string PreferredFormat)
{
    public static ReaderSettings Default { get; } = new("epub");
}

/// <summary>A library named in the global config (F-LIB-1).</summary>
public sealed record LibraryEntry(string Name, string Path);

/// <summary>
/// The settings of one run: built-in defaults, overridden by the global config, overridden by the
/// per-library config (PRD 9.2). Keys that shelf does not know are not an error; they produce a warning.
/// </summary>
public sealed class ShelfSettings
{
    private const string AutoMergeKey = "grouping.auto_merge";
    private const string ReviewKey = "grouping.review";
    private const string MaxHammingKey = "grouping.max_hamming";
    private const string AutoHammingKey = "grouping.auto_hamming";
    private const string ProbableHammingKey = "grouping.probable_hamming";
    private const string ProbableCosineKey = "grouping.probable_cosine";
    private const string PatternKey = "organize.pattern";
    private const string PaperPatternKey = "organize.paper_pattern";
    private const string UnpaywallEmailKey = "fetch.unpaywall_email";
    private const string ConvertCommandKey = "convert.command";
    private const string ConvertTimeoutKey = "convert.timeout";
    private const string ModelKey = "semantic.model";
    private const string McpMaxCharsKey = "mcp.max_chars";
    private const string McpReadOnlyKey = "mcp.read_only";
    private const string PreferredFormatKey = "reader.preferred_format";
    private const string McpPortKey = "mcp.port";
    private const string McpBindKey = "mcp.bind";
    private const string McpTokenKey = "mcp.token";

    // The keys of the web server that `shelf serve` had; the web app has its own config now.
    private static readonly HashSet<string> MovedWebKeys = ["web.port", "web.bind", "web.token", "web.page_size"];
    private const string DefaultLibraryKey = "default_library";
    private const string LibrariesKey = "libraries";

    private static readonly HashSet<string> LibraryKeys = [AutoMergeKey, ReviewKey, MaxHammingKey, AutoHammingKey, ProbableHammingKey, ProbableCosineKey, PatternKey, PaperPatternKey, UnpaywallEmailKey, ConvertCommandKey, ConvertTimeoutKey, ModelKey, McpMaxCharsKey, McpReadOnlyKey, PreferredFormatKey];
    private static readonly HashSet<string> GlobalKeys = [AutoMergeKey, ReviewKey, MaxHammingKey, AutoHammingKey, ProbableHammingKey, ProbableCosineKey, PatternKey, PaperPatternKey, UnpaywallEmailKey, ConvertCommandKey, ConvertTimeoutKey, ModelKey, McpMaxCharsKey, McpReadOnlyKey, PreferredFormatKey, McpPortKey, McpBindKey, McpTokenKey, DefaultLibraryKey, LibrariesKey];

    private ShelfSettings(
        GroupingSettings grouping,
        OrganizeSettings organize,
        FetchSettings fetch,
        ConvertSettings convert,
        SemanticSettings semantic,
        McpSettings mcp,
        ReaderSettings reader,
        IReadOnlyList<LibraryEntry> libraries,
        string? defaultLibrary,
        IReadOnlyList<string> warnings)
    {
        Grouping = grouping;
        Organize = organize;
        Fetch = fetch;
        Convert = convert;
        Semantic = semantic;
        Mcp = mcp;
        Reader = reader;
        Libraries = libraries;
        DefaultLibrary = defaultLibrary;
        Warnings = warnings;
    }

    public GroupingSettings Grouping { get; }

    public OrganizeSettings Organize { get; }

    public FetchSettings Fetch { get; }

    public ConvertSettings Convert { get; }

    public SemanticSettings Semantic { get; }

    public McpSettings Mcp { get; }

    public ReaderSettings Reader { get; }


    /// <summary>Libraries from <c>[[libraries]]</c> of the global config; the per-library config cannot add any.</summary>
    public IReadOnlyList<LibraryEntry> Libraries { get; }

    /// <summary>The <c>default_library</c> name of the global config, if any.</summary>
    public string? DefaultLibrary { get; }

    /// <summary>One line per unknown key, as <c>&lt;source&gt;: unknown key '&lt;key&gt;'</c>.</summary>
    public IReadOnlyList<string> Warnings { get; }

    /// <summary>Settings without any config file.</summary>
    public static ShelfSettings Defaults { get; } = new(GroupingSettings.Default, OrganizeSettings.Default, FetchSettings.Default, ConvertSettings.Default, SemanticSettings.Default, McpSettings.Default, ReaderSettings.Default, [], null, []);

    /// <exception cref="ConfigException">A known key has the wrong type or an invalid value.</exception>
    public static ShelfSettings Resolve(ConfigDocument? global, ConfigDocument? library)
    {
        var warnings = new List<string>();
        if (global is not null)
        {
            Warn(global, GlobalKeys, warnings);
        }

        if (library is not null)
        {
            Warn(library, LibraryKeys, warnings);
        }

        var autoMerge = GroupingSettings.Default.AutoMerge;
        var review = GroupingSettings.Default.Review;
        var maxHamming = GroupingSettings.Default.MaxHamming;
        var autoHamming = GroupingSettings.Default.AutoHamming;
        var probableHamming = GroupingSettings.Default.ProbableHamming;
        var probableCosine = GroupingSettings.Default.ProbableCosine;
        var pattern = PathPattern.Default;
        var paperPattern = PathPattern.PaperDefault;
        var unpaywallEmail = FetchSettings.Default.UnpaywallEmail;
        var convertCommand = ConvertSettings.Default.Command;
        var convertTimeout = ConvertSettings.Default.TimeoutSeconds;
        var model = SemanticSettings.Default.Model;
        var maxChars = McpSettings.DefaultMaxChars;
        var readOnly = false;
        var preferredFormat = ReaderSettings.Default.PreferredFormat;
        foreach (var layer in new[] { global, library })
        {
            if (layer is null)
            {
                continue;
            }

            autoMerge = ReadThreshold(layer, AutoMergeKey) ?? autoMerge;
            review = ReadThreshold(layer, ReviewKey) ?? review;
            maxHamming = ReadHamming(layer, MaxHammingKey) ?? maxHamming;
            autoHamming = ReadHamming(layer, AutoHammingKey) ?? autoHamming;
            probableHamming = ReadHamming(layer, ProbableHammingKey) ?? probableHamming;
            probableCosine = ReadThreshold(layer, ProbableCosineKey) ?? probableCosine;
            pattern = ReadPattern(layer, PatternKey) ?? pattern;
            paperPattern = ReadPattern(layer, PaperPatternKey) ?? paperPattern;
            unpaywallEmail = ReadEmail(layer, UnpaywallEmailKey) ?? unpaywallEmail;
            convertCommand = ReadConvertCommand(layer) ?? convertCommand;
            convertTimeout = ReadConvertTimeout(layer) ?? convertTimeout;
            model = ReadModel(layer) ?? model;
            maxChars = ReadMaxChars(layer) ?? maxChars;
            readOnly = layer.GetBoolean(McpReadOnlyKey) ?? readOnly;
            preferredFormat = ReadPreferredFormat(layer) ?? preferredFormat;
        }

        if (review > autoMerge)
        {
            var source = (library ?? global)!.SourceName;
            throw new ConfigException($"{source}: {ReviewKey}: must not exceed {AutoMergeKey}", source, key: ReviewKey);
        }

        if (autoHamming > maxHamming)
        {
            var source = (library ?? global)!.SourceName;
            throw new ConfigException($"{source}: {AutoHammingKey}: must not exceed {MaxHammingKey}", source, key: AutoHammingKey);
        }

        var mcpHttp = global is null ? McpSettings.Default : ReadMcpHttp(global);
        var libraries = global is null ? [] : ReadLibraries(global);
        var defaultLibrary = global?.GetString(DefaultLibraryKey);
        if (defaultLibrary is not null && !libraries.Any(l => l.Name == defaultLibrary))
        {
            throw new ConfigException(
                $"{global!.SourceName}: {DefaultLibraryKey}: no library named '{defaultLibrary}'",
                global.SourceName,
                key: DefaultLibraryKey);
        }

        return new ShelfSettings(new GroupingSettings(autoMerge, review, maxHamming, autoHamming, probableHamming, probableCosine), new OrganizeSettings(pattern, paperPattern), new FetchSettings(unpaywallEmail), new ConvertSettings(convertCommand, convertTimeout), new SemanticSettings(model), new McpSettings(maxChars, readOnly, mcpHttp.Port, mcpHttp.Bind, mcpHttp.Token), new ReaderSettings(preferredFormat), libraries, defaultLibrary, warnings);
    }

    private static void Warn(ConfigDocument document, HashSet<string> known, List<string> warnings)
    {
        foreach (var key in document.LeafKeys())
        {
            if (MovedWebKeys.Contains(key))
            {
                warnings.Add($"{document.SourceName}: '{key}' moved to the web app config (shelf serve is gone)");
            }
            else if (!known.Contains(key))
            {
                warnings.Add($"{document.SourceName}: unknown key '{key}'");
            }
        }
    }

    private static double? ReadThreshold(ConfigDocument document, string key)
    {
        var value = document.GetFloat(key);
        if (value is < 0 or > 1)
        {
            throw new ConfigException($"{document.SourceName}: {key}: must be between 0 and 1", document.SourceName, key: key);
        }

        return value;
    }

    private static string? ReadConvertCommand(ConfigDocument document)
    {
        var command = document.GetString(ConvertCommandKey);
        if (command is null)
        {
            return null;
        }

        if (string.IsNullOrWhiteSpace(command) || !command.Contains("{input}", StringComparison.Ordinal) || !command.Contains("{output}", StringComparison.Ordinal))
        {
            throw new ConfigException($"{document.SourceName}: {ConvertCommandKey}: must contain {{input}} and {{output}}", document.SourceName, key: ConvertCommandKey);
        }

        return command;
    }

    private static int? ReadConvertTimeout(ConfigDocument document)
    {
        var value = document.GetInteger(ConvertTimeoutKey);
        if (value is < 1 or > ConvertSettings.LargestTimeoutSeconds)
        {
            throw new ConfigException($"{document.SourceName}: {ConvertTimeoutKey}: must be between 1 and {ConvertSettings.LargestTimeoutSeconds}", document.SourceName, key: ConvertTimeoutKey);
        }

        return (int?)value;
    }

    private static int? ReadMaxChars(ConfigDocument document)
    {
        var value = document.GetInteger(McpMaxCharsKey);
        if (value is < 1 or > McpSettings.LargestMaxChars)
        {
            throw new ConfigException(
                $"{document.SourceName}: {McpMaxCharsKey}: must be between 1 and {McpSettings.LargestMaxChars}",
                document.SourceName,
                key: McpMaxCharsKey);
        }

        return (int?)value;
    }

    private static string? ReadPreferredFormat(ConfigDocument document)
    {
        var name = document.GetString(PreferredFormatKey)?.Trim().ToLowerInvariant();
        if (name is not (null or "epub" or "pdf"))
        {
            throw new ConfigException($"{document.SourceName}: {PreferredFormatKey}: must be epub or pdf", document.SourceName, key: PreferredFormatKey);
        }

        return name;
    }

    private static McpSettings ReadMcpHttp(ConfigDocument document)
    {
        var port = document.GetInteger(McpPortKey);
        if (port is < 0 or > 65535)
        {
            throw new ConfigException($"{document.SourceName}: {McpPortKey}: must be between 0 and 65535", document.SourceName, key: McpPortKey);
        }

        var bind = document.GetString(McpBindKey);
        if (bind is { Length: 0 })
        {
            throw new ConfigException($"{document.SourceName}: {McpBindKey}: must not be empty", document.SourceName, key: McpBindKey);
        }

        var token = document.GetString(McpTokenKey);
        return new McpSettings(McpSettings.DefaultMaxChars, false, (int?)port ?? McpSettings.DefaultHttpPort, bind ?? McpSettings.DefaultBind, string.IsNullOrEmpty(token) ? null : token);
    }

    private static string? ReadEmail(ConfigDocument document, string key)
    {
        var text = document.GetString(key);
        if (text is null)
        {
            return null;
        }

        var at = text.IndexOf('@', StringComparison.Ordinal);
        if (text.Length == 0)
        {
            throw new ConfigException($"{document.SourceName}: {key}: must not be empty", document.SourceName, key: key);
        }

        // Unpaywall only needs something it can write to; a full address check would reject valid ones.
        if (at < 1 || at == text.Length - 1 || text.Any(char.IsWhiteSpace))
        {
            throw new ConfigException($"{document.SourceName}: {key}: must be an e-mail address", document.SourceName, key: key);
        }

        return text;
    }

    private static string? ReadModel(ConfigDocument document)
    {
        var name = document.GetString(ModelKey);
        if (name is { Length: 0 })
        {
            throw new ConfigException($"{document.SourceName}: {ModelKey}: must not be empty", document.SourceName, key: ModelKey);
        }

        return name;
    }

    private static PathPattern? ReadPattern(ConfigDocument document, string key)
    {
        var text = document.GetString(key);
        if (text is null)
        {
            return null;
        }

        try
        {
            return PathPattern.Parse(text);
        }
        catch (PatternException e)
        {
            throw new ConfigException($"{document.SourceName}: {key}: {e.Message}", document.SourceName, key: key);
        }
    }

    private static int? ReadHamming(ConfigDocument document, string key)
    {
        var value = document.GetInteger(key);
        if (value is < 0 or > 64)
        {
            throw new ConfigException(
                $"{document.SourceName}: {key}: must be between 0 and 64",
                document.SourceName,
                key: key);
        }

        return (int?)value;
    }

    private static List<LibraryEntry> ReadLibraries(ConfigDocument global)
    {
        var entries = new List<LibraryEntry>();
        var index = 0;
        foreach (var table in global.GetTables(LibrariesKey))
        {
            index++;
            var prefix = $"{LibrariesKey}[{index}]";
            var name = table.GetString("name") ?? throw Invalid(global, $"{prefix}.name", "missing");
            var path = table.GetString("path") ?? throw Invalid(global, $"{prefix}.path", "missing");
            if (name.Length == 0)
            {
                throw Invalid(global, $"{prefix}.name", "must not be empty");
            }

            if (!Path.IsPathRooted(path))
            {
                throw Invalid(global, $"{prefix}.path", "must be an absolute path");
            }

            if (entries.Any(e => e.Name == name))
            {
                throw Invalid(global, $"{prefix}.name", $"duplicate library name '{name}'");
            }

            entries.Add(new LibraryEntry(name, Path.TrimEndingDirectorySeparator(path)));
        }

        return entries;
    }

    private static ConfigException Invalid(ConfigDocument document, string key, string problem) =>
        new($"{document.SourceName}: {key}: {problem}", document.SourceName, key: key);
}
