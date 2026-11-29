using Incident.Domain.Entities;
using System;

namespace Incident.Application.DTOs;

public record ComplaintDetailsResponse(
    string Title,
    string Description,
    Complainenum Status,
    IReadOnlyList<PhotoMetadataResponse>? Photos = null);

public record ComplaintDetailsDetailResponse(
    string Title,
    string Description,
    Complainenum Status,
    IReadOnlyList<PhotoDetailResponse>? Photos = null);

public record TicketResponse(
    string Id,
    Guid UserRefId,
    Guid? StructureRefId,
    Tickets TicketType,
    bool IsActive,
    DateTime ReportedAt,
    ComplaintDetailsResponse? ComplaintDetails = null,
    string? LostObjectId = null);


public record TicketDetailResponse(
    string Id,
    Guid UserRefId,
    Guid? StructureRefId,
    Tickets TicketType,
    bool IsActive,
    DateTime ReportedAt,
    ComplaintDetailsDetailResponse? ComplaintDetails = null,
    string? LostObjectId = null);

public record TicketPageResponse(
    IReadOnlyList<TicketResponse> Items,
    long TotalCount,
    int Page,
    int PageSize)
{
    public int TotalPages => (int)Math.Ceiling(TotalCount / (double)PageSize);
}
