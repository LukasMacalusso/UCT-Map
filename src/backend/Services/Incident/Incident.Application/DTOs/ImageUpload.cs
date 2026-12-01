namespace Incident.Application.DTOs;

public sealed record ImageUpload(Stream Content, long Length, string FileName);
