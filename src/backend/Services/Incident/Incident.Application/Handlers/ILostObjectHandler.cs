using ErrorOr;
using Incident.Application.DTOs;
using Incident.Domain.Entities;
using Incident.Domain.Queries;
using System.Threading.Tasks;

namespace Incident.Application.Handlers;

public interface ILostObjectHandler
{
    Task<ErrorOr<string>> CreateObjectAsync(
        CreateLostObjectRequest request,
        IReadOnlyList<ImageUpload>? images = null,
        CancellationToken ct = default);

    Task<ErrorOr<LostObjectDetailResponse>> GetByIdAsync(string id);

    Task<ErrorOr<Success>> UpdateStatusAsync(string id, UpdateStatus status);

    Task<ErrorOr<LostObjectPageResponse>> SearchAsync(LostObjectSearchRequest request, CancellationToken ct);

    Task<ErrorOr<Success>> DeleteAsync(string id, string userRefRole, string userRefId);
    Task<ErrorOr<StoredPhoto>> GetPhotoAsync(string id, string photoId);
}
