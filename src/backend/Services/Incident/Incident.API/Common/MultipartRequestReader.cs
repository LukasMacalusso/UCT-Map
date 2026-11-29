using System.Text;
using System.Text.Json;
using Incident.Application.DTOs;

namespace Incident.API.Common;

/// <summary>
/// Convierte un request multipart en un DTO de Application más sus archivos.
/// La parte "request" contiene el JSON con los datos de la entidad como texto.
/// </summary>
public static class MultipartRequestReader
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static async Task<(T? Request, List<ImageUpload> Images, string? Error)> ReadAsync<T>(
        string? data,
        IReadOnlyList<IFormFile>? files,
        CancellationToken ct)
    {
        var images = new List<ImageUpload>();

        if (string.IsNullOrWhiteSpace(data))
            return (default, images, "Falta la parte 'request' con los datos del formulario.");

        T? request;
        try
        {
            await using var stream = new MemoryStream(Encoding.UTF8.GetBytes(data));
            request = await JsonSerializer.DeserializeAsync<T>(stream, JsonOptions, ct);
        }
        catch (JsonException exception)
        {
            return (default, images, $"La parte 'request' no es un JSON válido: {exception.Message}");
        }

        if (request is null)
            return (default, images, "La parte 'request' está vacía.");

        foreach (var file in files ?? Array.Empty<IFormFile>())
            images.Add(new ImageUpload(file.OpenReadStream(), file.Length, file.FileName));

        return (request, images, null);
    }

    public static async ValueTask DisposeImagesAsync(IEnumerable<ImageUpload> images)
    {
        foreach (var image in images)
            await image.Content.DisposeAsync();
    }
}
