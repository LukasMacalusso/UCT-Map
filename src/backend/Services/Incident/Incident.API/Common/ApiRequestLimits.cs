namespace Incident.API.Common;

/// <summary>
/// Límites de transporte HTTP. Los límites de negocio de imagen están en Incident.Application.Common.
/// </summary>
public static class ApiRequestLimits
{
    public const long MaxRequestSizeBytes = 20 * 1024 * 1024;
}
