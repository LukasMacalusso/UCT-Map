using ErrorOr;
using Incident.Application.Common;

namespace Incident.UnitTests.TestDoubles;

/// <summary>
/// IImageProcessor determinista para los tests de handlers: convierte cualquier
/// stream en una imagen WebP válida sin depender de ImageSharp.
/// </summary>
public sealed class StubImageProcessor : IImageProcessor
{
    public static StubImageProcessor Instance { get; } = new();

    public Task<ErrorOr<ProcessedImage>> ToWebpAsync(Stream input, CancellationToken ct = default)
    {
        byte[] data = [0x52, 0x49, 0x46, 0x46]; // "RIFF": suficiente para el test.
        return Task.FromResult<ErrorOr<ProcessedImage>>(
            new ProcessedImage(data, 2, 2, data.Length));
    }
}
