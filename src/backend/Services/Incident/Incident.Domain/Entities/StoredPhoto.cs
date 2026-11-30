using System;

namespace Incident.Domain.Entities;


public sealed class StoredPhoto
{
    public required string Id { get; init; }

    public required byte[] Data { get; init; }

    public required string ContentType { get; init; }

    public required int Width { get; init; }

    public required int Height { get; init; }

    public required long SizeBytes { get; init; }

    public required DateTime CreatedAt { get; init; }
}
