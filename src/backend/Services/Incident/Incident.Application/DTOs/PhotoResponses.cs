namespace Incident.Application.DTOs;

/// <summary>
/// Datos livianos de una foto, usados en listados y búsquedas.
/// </summary>
public record PhotoMetadataResponse(
    string Id,
    string Url,
    string ContentType,
    int Width,
    int Height,
    long SizeBytes,
    DateTime CreatedAt);

/// <summary>
/// Foto completa, devuelta por el GET por id. System.Text.Json serializa Data como base64.
/// </summary>
public record PhotoDetailResponse(
    string Id,
    string Url,
    string ContentType,
    int Width,
    int Height,
    long SizeBytes,
    DateTime CreatedAt,
    byte[] Data);
