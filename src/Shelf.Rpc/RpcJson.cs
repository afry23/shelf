using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using Shelf.Library;

namespace Shelf.Rpc;

/// <summary>What <c>status</c> answers: the protocol version, the version of shelf and the size of the library.</summary>
public sealed record StatusResponse(int Protocol, string Version, int Works, int Files);

[JsonSourceGenerationOptions(JsonSerializerDefaults.Web, DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull)]
[JsonSerializable(typeof(DoctorReport))]
[JsonSerializable(typeof(BulkEditResult))]
[JsonSerializable(typeof(SavedSearchList))]
[JsonSerializable(typeof(SavedSearchItem))]
[JsonSerializable(typeof(ResurfaceResult))]
[JsonSerializable(typeof(StatusResponse))]
[JsonSerializable(typeof(WorkList))]
[JsonSerializable(typeof(SearchResponse))]
[JsonSerializable(typeof(SimilarResponse))]
[JsonSerializable(typeof(TagSuggestionsResponse))]
[JsonSerializable(typeof(PassageCitation))]
[JsonSerializable(typeof(WorkDetail))]
[JsonSerializable(typeof(ReadingListResponse))]
[JsonSerializable(typeof(DuplicateList))]
[JsonSerializable(typeof(DuplicateOutcome))]
[JsonSerializable(typeof(SplitOutcome))]
[JsonSerializable(typeof(ProbablePairsResult))]
[JsonSerializable(typeof(MergeOutcome))]
[JsonSerializable(typeof(DeleteOutcome))]
[JsonSerializable(typeof(MoveFileOutcome))]
[JsonSerializable(typeof(AddFileOutcome))]
[JsonSerializable(typeof(CreateWorkOutcome))]
[JsonSerializable(typeof(LinksResult))]
[JsonSerializable(typeof(LinkOutcome))]
[JsonSerializable(typeof(FetchPaperOutcome))]
[JsonSerializable(typeof(CiteKeySuggestion))]
[JsonSerializable(typeof(ConvertOutcome))]
[JsonSerializable(typeof(ReferencesResult))]
[JsonSerializable(typeof(StatsResult))]
[JsonSerializable(typeof(ReferencesFetchResult))]
[JsonSerializable(typeof(EnrichPreviewResult))]
[JsonSerializable(typeof(EnrichApplyResult))]
[JsonSerializable(typeof(OrganizePreview))]
[JsonSerializable(typeof(OrganizeOutcome))]
[JsonSerializable(typeof(UndoOutcome))]
[JsonSerializable(typeof(TrashList))]
[JsonSerializable(typeof(ReviewList))]
[JsonSerializable(typeof(ReviewOutcome))]
[JsonSerializable(typeof(TagMoveResult))]
[JsonSerializable(typeof(TagDeleteResult))]
[JsonSerializable(typeof(ReadingPosition))]
[JsonSerializable(typeof(AnnotationView))]
[JsonSerializable(typeof(AnnotationView[]))]
[JsonSerializable(typeof(TagTree))]
[JsonSerializable(typeof(TagSetResult))]
[JsonSerializable(typeof(JsonObject))]
internal partial class RpcJsonContext : JsonSerializerContext;
