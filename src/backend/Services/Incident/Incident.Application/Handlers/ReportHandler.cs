using ErrorOr;
using Incident.Application.Common;
using Incident.Application.DTOs;
using Incident.Domain.Entities;
using Incident.Domain.Interfaces;
using Incident.Domain.Queries;

namespace Incident.Application.Handlers;

public class ReportHandler : IReportHandler
{
    private readonly ITicketRepository _ticketRepository;

    private readonly ILostObjectRepository _lostobjectRepository;

    private readonly IImageProcessor _imageProcessor;

    public ReportHandler(
        ITicketRepository ticketRepository,
        ILostObjectRepository lostObjectRepository,
        IImageProcessor imageProcessor)
    {
        _ticketRepository = ticketRepository;
        _lostobjectRepository = lostObjectRepository;
        _imageProcessor = imageProcessor;
    }

    public async Task<ErrorOr<string>> CreateReportAsync(
        CreateReportRequest request,
        IReadOnlyList<ImageUpload>? images = null,
        CancellationToken ct = default)
    {
        if (request.UserRefId == Guid.Empty) return Error.Validation("Report.UserRefId", "User ID is required.");

        if (request.StructureRefId == Guid.Empty) return Error.Validation("Report.StructureRefId", "Structure ID is required.");

        if (!Enum.IsDefined(typeof(Tickets), request.TicketType)) return Error.Validation(
                code: "Ticket.Validation",
                description: $"Invalid status '{request.TicketType}'"
            );

        if (request.LostObjectId is not null)
        {
            var lostObject = await _lostobjectRepository.GetByIdAsync(request.LostObjectId);
            if (lostObject is null) return Error.NotFound(
                    code: "LostObject.NotFound",
                    description: $"LostObject with ID '{request.LostObjectId}' not found."
                );
        }

        var photosResult = await ImageUploadHelper.ToPhotosAsync(images, _imageProcessor, ct);
        if (photosResult.IsError) return photosResult.Errors;

        var photos = photosResult.Value;

        if (photos.Count > 0 && request.Complaint is null)
            return Error.Validation(
                "Report.ComplaintRequired",
                "Las imágenes requieren los datos del complaint.");

        var complaint = request.Complaint is null
            ? null
            : new ComplaintDetails
            {
                Title = request.Complaint.Title,
                Description = request.Complaint.Description,
                Status = (Complainenum)request.Complaint.Status,
                Photos = photos.Count > 0 ? photos : null
            };

        var ticket = new Ticket
        {
            UserRefId = request.UserRefId,
            StructureRefId = request.StructureRefId,
            TicketType = (Tickets)request.TicketType,
            IsActive = request.IsActive,
            ReportedAt = request.ReportedAt,
            ComplaintDetails = complaint,
            LostObjectId = request.LostObjectId
        };

        // Un solo InsertOne: el reporte, el complaint y sus fotos se persisten juntos.
        await _ticketRepository.CreateAsync(ticket);

        return ticket.Id ?? string.Empty;
    }

    public async Task<ErrorOr<TicketDetailResponse>> GetByIdAsync(string id)
    {
        var ticket = await _ticketRepository.GetByIdAsync(id);
        if (ticket is null) return Error.NotFound(
                code: "Report.NotFound",
                description: $"Report with ID '{id}'"
            );

        var complaint = ticket.ComplaintDetails;

        return new TicketDetailResponse(
            ticket.Id!,
            ticket.UserRefId,
            ticket.StructureRefId,
            (Tickets)ticket.TicketType,
            ticket.IsActive,
            ticket.ReportedAt,
            complaint is null
                ? null
                : new ComplaintDetailsDetailResponse(
                    complaint.Title,
                    complaint.Description,
                    complaint.Status,
                    complaint.Photos?.Select(p => ToPhotoDetail(ticket.Id!, p)).ToList()),
            ticket.LostObjectId
        );
    }

    public async Task<ErrorOr<Success>> UpdateStatusTicketAsync(string id, UpdateStatusReport Update)
    {
        if (!Enum.IsDefined(typeof(Tickets), Update.Status)) return Error.Validation(
                code: "Ticket.Validation",
                description: $"Invalid status '{Update.Status}'"
            );

        var ticket = await _ticketRepository.GetByIdAsync(id);
        if (ticket is null) return Error.NotFound(
                code: "Ticket.NotFound",
                description: $"Ticket with ID '{id}' was not found."
            );

        var response = await _ticketRepository.UpdateStatusAsync(ticket, Update.Status);
        bool complainUpdate = false;

        if (Update.ComplainStatus is not null && ticket.ComplaintDetails is not null)
        {
            var responseComplaint = await UpdateStatusComplainAsync(Update.ComplainStatus, ticket);
            complainUpdate = !responseComplaint.IsError;
        }
        ;
        if (!response && !complainUpdate) return Error.Failure(
                code: "Ticket.UpdateFailed",
                description: $"Failed to update status for Ticket with ID '{id}'."
            );
        if (ticket.LostObjectId is not null)
        {
            await _lostobjectRepository.UpdateStatusAsync(ticket.LostObjectId.ToString(), Update.Status);
        }
        return Result.Success;
    }

    public async Task<ErrorOr<Success>> UpdateStatusComplainAsync(int? status, Ticket ticket)
    {
        if (!Enum.IsDefined(typeof(Complainenum), status!)) return Error.Validation(
                code: "Ticket.Validation",
                description: $"Invalid status '{status}'"
        );

        var response = await _ticketRepository.UpdateStatusComplainAsync(ticket, status);

        if (!response) return Error.Failure(
                code: "Ticket.UpdateFailed",
                description: $"Failed to update status for Ticket complain with ID '{ticket.Id}'."
            );
        return Result.Success;
    }

    public async Task<ErrorOr<TicketPageResponse>> SearchAsync(TicketSearchRequest request, CancellationToken ct)
    {
        if (request.Type is not null && !Enum.IsDefined(typeof(Tickets), request.Type.Value))
            return Error.Validation(
                code: "Ticket.Type",
                description: $"Invalid type '{request.Type}'."
            );

        if (request.ComplaintDetails?.Status is { } complaintStatus &&
            !Enum.IsDefined(typeof(Complainenum), complaintStatus))
            return Error.Validation(
                code: "Ticket.ComplaintStatus",
                description: $"Invalid complaint status '{complaintStatus}'."
            );

        var criteria = new TicketSearchCriteria(
            UserRefId: request.UserRefId,
            StructureRefId: request.StructureRefId,
            Type: request.Type is { } t ? (Tickets)t : null,
            IsActive: request.IsActive,
            SortBy: request.SortBy,
            Location: request.Location,
            LostObjectId: string.IsNullOrWhiteSpace(request.LostObjectId) ? null : request.LostObjectId.Trim(),
            ComplaintDetails: ComplaintCriteria(request.ComplaintDetails),
            Descending: request.Descending,
            Page: Math.Max(request.Page, 1),
            PageSize: Math.Clamp(request.PageSize, 1, 10));

        var result = await _ticketRepository.SearchAsync(criteria, ct);

        var items = result.Items.Select(ticket =>
        {
            var complaint = ticket.ComplaintDetails;

            return new TicketResponse(
                Id: ticket.Id!,
                UserRefId: ticket.UserRefId,
                StructureRefId: ticket.StructureRefId,
                TicketType: ticket.TicketType,
                IsActive: ticket.IsActive,
                ReportedAt: ticket.ReportedAt,
                ComplaintDetails: complaint is null
                    ? null
                    : new ComplaintDetailsResponse(
                        complaint.Title,
                        complaint.Description,
                        complaint.Status,
                        complaint.Photos?.Select(p => ToPhotoMetadata(ticket.Id!, p)).ToList()),
                LostObjectId: ticket.LostObjectId);
        })
            .ToList();

        return new TicketPageResponse(items, result.TotalCount, criteria.Page, criteria.PageSize);
    }

    private static ComplaintSearchCriteria? ComplaintCriteria(ComplaintSearchRequest? request)
    {
        if (request is null) return null;

        var title = string.IsNullOrWhiteSpace(request.Title) ? null : request.Title.Trim();
        var description = string.IsNullOrWhiteSpace(request.Description) ? null : request.Description.Trim();
        var status = request.Status is { } s ? (Complainenum?)s : null;

        if (title is null && description is null && status is null) return null;

        return new ComplaintSearchCriteria(title, description, status);
    }

    public async Task<ErrorOr<Success>> DeleteAsync(string id, string userRefRole, string userRefId)
    {
        var report = await _ticketRepository.GetByIdAsync(id);

        if (report is null) return Error.NotFound(
                code: "Report.NotFound",
                description: $"Report with ID '{id}' was not found."
            );

        bool isOwner = userRefId == report.UserRefId.ToString();

        bool hasPermission = userRefRole is
            "Admin" or "ObjectsOfficer" or "ComplaintsOfficer";

        if (!isOwner && !hasPermission)
        {
            return Error.Forbidden(
                code: "LostObject.Forbidden",
                description: $"'{userRefRole}' is not authorized"
            );
        }

        var response = await _ticketRepository.DeleteAsync(report.Id!);

        if (!response) return Error.Failure(
                code: "Report.DeleteFailed",
                description: $"Failed to delete Report with ID '{id}'."
            );

        return Result.Success;
    }

    public async Task<ErrorOr<Success>> ArchiveUpdateAsync(string id, ArchiveUpdateRequest isActive)
    {
        var report = await _ticketRepository.GetByIdAsync(id);

        if (report is null) return Error.NotFound(
                code: "Report.NotFound",
                description: $"Report with ID '{id}' was not found."
            );

        var response = await _ticketRepository.ArchiveUpdateAsync(id, isActive.IsActive);

        if (!response) return Error.Failure(
                code: "Ticket.UpdateFailed",
                description: $"Failed to update status for Ticket complain with ID '{id}'."
            );

        return Result.Success;
    }

    public async Task<ErrorOr<StoredPhoto>> GetPhotoAsync(string id, string photoId)
    {
        var ticket = await _ticketRepository.GetByIdAsync(id);
        if (ticket is null) return Error.NotFound(
                code: "Report.NotFound",
                description: $"Report with ID '{id}' was not found."
            );

        var photo = await _ticketRepository.GetPhotoByIdAsync(photoId, ticket);

        if (photo is null) return Error.NotFound(
                code: "Photo.NotFound",
                description: $"Photo with ID '{photoId}' was not found."
            );

        return photo;
    }

    private static PhotoMetadataResponse ToPhotoMetadata(string ticketId, StoredPhoto photo) =>
        new(
            photo.Id,
            PhotoUrls.ForReport(ticketId, photo.Id),
            photo.ContentType,
            photo.Width,
            photo.Height,
            photo.SizeBytes,
            photo.CreatedAt);

    private static PhotoDetailResponse ToPhotoDetail(string ticketId, StoredPhoto photo) =>
        new(
            photo.Id,
            PhotoUrls.ForReport(ticketId, photo.Id),
            photo.ContentType,
            photo.Width,
            photo.Height,
            photo.SizeBytes,
            photo.CreatedAt,
            photo.Data);
}
