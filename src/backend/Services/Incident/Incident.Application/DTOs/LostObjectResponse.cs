namespace Incident.Application.DTOs;

public record LostObjectResponse(
    string Title,
    string Description,
    string Date,
    string Status,
    string lostObjectId,
    Guid StructureId,
    IReadOnlyList<PhotoMetadataResponse>? Photos = null);


public record LostObjectDetailResponse(
    string Title,
    string Description,
    string Date,
    string Status,
    string lostObjectId,
    Guid StructureId,
    IReadOnlyList<PhotoDetailResponse>? Photos = null);

public record LostObjectPageResponse(
    IReadOnlyList<LostObjectResponse> Items,
    long TotalCount,
    int Page,
    int PageSize)
{
    public int TotalPages => (int)Math.Ceiling(TotalCount / (double)PageSize);
}
