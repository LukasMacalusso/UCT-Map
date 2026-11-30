using ErrorOr;

namespace Incident.Application.Common;

public interface IImageProcessor
{
    Task<ErrorOr<ProcessedImage>> ToWebpAsync(Stream input, CancellationToken ct = default);
}

public sealed record ProcessedImage(byte[] Data, int Width, int Height, long SizeBytes);
