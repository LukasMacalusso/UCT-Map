using ErrorOr;
using Incident.Application.Common;
using Incident.Application.DTOs;
using Incident.Domain.Entities;
using Incident.Domain.Interfaces;
using Incident.Domain.Queries;

namespace Incident.Application.Handlers;

public class LostObjectHandler : ILostObjectHandler
{
    private readonly ILostObjectRepository _lostObjectRepository;

    private readonly ITicketRepository _ticketRepository;

    private readonly IImageProcessor _imageProcessor;

    public LostObjectHandler(
        ILostObjectRepository lostObjectRepository,
        ITicketRepository ticketRepository,
        IImageProcessor imageProcessor)
    {
        _lostObjectRepository = lostObjectRepository;
        _ticketRepository = ticketRepository;
        _imageProcessor = imageProcessor;
    }

    public async Task<ErrorOr<string>> CreateObjectAsync(
        CreateLostObjectRequest request,
        IReadOnlyList<ImageUpload>? images = null,
        CancellationToken ct = default)
    {
        if (request.StructureId == Guid.Empty)
            return Error.Validation("LostObject.StructureId", "Structure ID is required.");

        var photosResult = await ImageUploadHelper.ToPhotosAsync(images, _imageProcessor, ct);
        if (photosResult.IsError) return photosResult.Errors;

        var photos = photosResult.Value;

        var lostObject = new LostObject
        {
            Title = request.Title,
            Description = request.Description,
            Status = (Objectenum)request.Status,
            ReportedAt = DateTime.UtcNow,
            Photos = photos.Count > 0 ? photos : null,
            StructureRefId = request.StructureId,
            UserRefId = request.UserRefId
        };

        await _lostObjectRepository.CreateAsync(lostObject);

        return lostObject.Id ?? string.Empty;
    }

    public async Task<ErrorOr<Success>> UpdateStatusAsync(string id, UpdateStatus status)
    {
        if (!Enum.IsDefined(typeof(Objectenum), status.Status)) return Error.Validation(
                code: "LostObject.Validation",
                description: $"Invalid status '{status.Status}'"
            );

        var lostObject = await _lostObjectRepository.GetByIdAsync(id);
        if (lostObject is null) return Error.NotFound(
                code: "LostObject.NotFound",
                description: $"LostObject with ID '{id}' was not found."
            );

        var response = await _lostObjectRepository.UpdateStatusAsync(lostObject.Id!.ToString(), status.Status);

        var report = await _ticketRepository.GetByLostObjectIdAsync(lostObject.Id!);

        if (report is not null)
        {
            await _ticketRepository.UpdateStatusAsync(report, status.Status);
        }
        if (!response) return Error.Failure(
                code: "LostObject.UpdateFailed",
                description: $"Failed to update status for LostObject with ID '{id}'."
            );

        return Result.Success;
    }

    public async Task<ErrorOr<LostObjectDetailResponse>> GetByIdAsync(string id)
    {
        var lostObject = await _lostObjectRepository.GetByIdAsync(id);

        if (lostObject is null) return Error.NotFound(
                code: "LostObject.NotFound",
                description: $"LostObject with ID '{id}' not found."
            );

        return new LostObjectDetailResponse(
            Title: lostObject.Title,
            Description: lostObject.Description,
            Date: lostObject.ReportedAt.ToString(),
            Status: Enum.GetName(typeof(Objectenum), lostObject.Status)!,
            lostObjectId: lostObject.Id!,
            StructureId: lostObject.StructureRefId,
            Photos: lostObject.Photos?.Select(p => ToPhotoDetail(lostObject.Id!, p)).ToList(),
            UserRefId: lostObject.UserRefId
        );
    }

    public async Task<ErrorOr<LostObjectPageResponse>> SearchAsync(LostObjectSearchRequest request, CancellationToken ct)
    {
        if (request.Status is not null && !Enum.IsDefined(typeof(Objectenum), request.Status.Value))
            return Error.Validation("LostObject.Status", $"Invalid status '{request.Status}'.");

        var criteria = new LostObjectSearchCriteria(
            Title: string.IsNullOrWhiteSpace(request.Title) ? null : request.Title.Trim(),
            StructureId: request.StructureId,
            Status: request.Status is { } s ? (Objectenum)s : null,
            SortBy: request.SortBy,
            Descending: request.Descending,
            Page: Math.Max(request.Page, 1),
            PageSize: Math.Clamp(request.PageSize, 1, 10));

        var result = await _lostObjectRepository.SearchAsync(criteria, ct);

        var items = result.Items.Select(lo => new LostObjectResponse(
                Title: lo.Title,
                Description: lo.Description,
                Date: lo.ReportedAt.ToString(),
                Status: lo.Status.ToString(),
                lostObjectId: lo.Id!,
                StructureId: lo.StructureRefId,
                Photos: lo.Photos?.Select(p => ToPhotoMetadata(lo.Id!, p)).ToList(),
                UserRefId: lo.UserRefId))
            .ToList();

        return new LostObjectPageResponse(items, result.TotalCount, criteria.Page, criteria.PageSize);
    }

    public async Task<ErrorOr<Success>> DeleteAsync(string id, string userRefRole, string userRefId)
    {
        var lostObject = await _lostObjectRepository.GetByIdAsync(id);
        if (lostObject is null) return Error.NotFound(
                code: "LostObject.NotFound",
                description: $"LostObject with ID '{id}' was not found."
            );

        bool isOwner = userRefId == lostObject.UserRefId.ToString();

        bool hasPermission = userRefRole is
            "Admin" or "ObjectsOfficer" or "ComplaintsOfficer";

        if (!isOwner && !hasPermission)
        {
            return Error.Forbidden(
                code: "LostObject.Forbidden",
                description: $"'{userRefRole}' is not authorized"
            );
        }

        var response = await _lostObjectRepository.DeleteAsync(lostObject.Id!);

        if (!response) return Error.Failure(
                code: "LostObject.UpdateFailed",
                description: $"Failed to update status for LostObject with ID '{id}'."
            );

        return Result.Success;
    }

    public async Task<ErrorOr<StoredPhoto>> GetPhotoAsync(string id, string photoId)
    {
        var lostObject = await _lostObjectRepository.GetByIdAsync(id);
        if (lostObject is null) return Error.NotFound(
                code: "LostObject.NotFound",
                description: $"LostObject with ID '{id}' was not found."
            );
        var photo = await _lostObjectRepository.GetPhotoByIdAsync(photoId, lostObject!);

        if (photo is null) return Error.NotFound(
                code: "Photo.NotFound",
                description: $"Photo with ID '{photoId}' was not found."
            );

        return photo;
    }

    private static PhotoMetadataResponse ToPhotoMetadata(string lostObjectId, StoredPhoto photo) =>
        new(
            photo.Id,
            PhotoUrls.ForLostObject(lostObjectId, photo.Id),
            photo.ContentType,
            photo.Width,
            photo.Height,
            photo.SizeBytes,
            photo.CreatedAt);

    private static PhotoDetailResponse ToPhotoDetail(string lostObjectId, StoredPhoto photo) =>
        new(
            photo.Id,
            PhotoUrls.ForLostObject(lostObjectId, photo.Id),
            photo.ContentType,
            photo.Width,
            photo.Height,
            photo.SizeBytes,
            photo.CreatedAt,
            photo.Data);
}
