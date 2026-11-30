using Shelf.Core.Configuration;
using Shelf.Index;
using Shelf.Semantic;

namespace Shelf.Rpc;

/// <summary>What <c>shelf rpc</c> needs to start.</summary>
/// <param name="Root">The library root.</param>
/// <param name="Settings">The settings of the run.</param>
/// <param name="Version">The version that <c>status</c> reports.</param>
/// <param name="Models">The embedding models that are known, for semantic search.</param>
/// <param name="EmbedderFactory">Opens the embedding model of a folder, on the first semantic request.</param>
/// <param name="MetadataSources">The online catalogs that <c>works.enrich</c> asks; none if null.</param>
/// <param name="Converter">Runs the converter of <c>convert.command</c>; the user's own tool if null.</param>
public sealed record RpcOptions(
    string Root,
    ShelfSettings Settings,
    string Version,
    ModelCatalog Models,
    Func<ModelFolder, IEmbedder> EmbedderFactory,
    IReadOnlyList<IMetadataSource>? MetadataSources = null,
    IPdfConverter? Converter = null);
