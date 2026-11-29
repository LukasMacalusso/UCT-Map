using Incident.Domain.Entities;
using Incident.Domain.Queries;
namespace Incident.Domain.Interfaces;

public interface ILostObjectRepository : IRepository<LostObject>
{
    Task<bool> UpdateStatusAsync(string id, int status);
    Task<PagedResult<LostObject>> SearchAsync(LostObjectSearchCriteria c, CancellationToken ct);
    Task<StoredPhoto?> GetPhotoByIdAsync(string id, LostObject lostObject);
}
