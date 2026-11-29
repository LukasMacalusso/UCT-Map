using System.Security.Cryptography;
using ErrorOr;
using Incident.Application.DTOs;
using Incident.Domain.Entities;

namespace Incident.Application.Common;

/// <summary>
/// Valida y convierte los archivos recibidos en fotos WebP listas para embeber
/// en el documento padre. No realiza ninguna escritura.
/// </summary>
internal static class ImageUploadHelper
{
    public static async Task<ErrorOr<List<StoredPhoto>>> ToPhotosAsync(
        IReadOnlyList<ImageUpload>? images,
        IImageProcessor imageProcessor,
        CancellationToken ct = default)
    {
        if (images is null || images.Count == 0)
            return new List<StoredPhoto>();

        if (images.Count > ImageLimits.MaxFilesPerRequest)
            return Error.Validation(
                "ImageUpload.Limit",
                $"Se permiten máximo {ImageLimits.MaxFilesPerRequest} imágenes.");

        if (images.Any(image => image.Length <= 0))
            return Error.Validation("ImageUpload.Empty", "Una de las imágenes está vacía.");

        if (images.Any(image => image.Length > ImageLimits.MaxFileSizeBytes))
            return Error.Validation(
                "ImageUpload.TooLarge",
                $"Cada imagen debe pesar como máximo {ImageLimits.MaxFileSizeBytes / (1024 * 1024)} MB.");

        if (images.Sum(image => image.Length) > ImageLimits.MaxTotalSizeBytes)
            return Error.Validation(
                "ImageUpload.TooLarge",
                $"El total de las imágenes no puede superar {ImageLimits.MaxTotalSizeBytes / (1024 * 1024)} MB.");

        var photos = new List<StoredPhoto>();
        long encodedBytes = 0;

        foreach (var image in images)
        {
            var result = await imageProcessor.ToWebpAsync(image.Content, ct);
            if (result.IsError) return result.Errors;

            var processed = result.Value;
            encodedBytes += processed.SizeBytes;

            if (encodedBytes > ImageLimits.MaxEmbeddedPhotosBytes)
                return Error.Validation(
                    "ImageUpload.TooLarge",
                    $"Las imágenes convertidas no pueden superar {ImageLimits.MaxEmbeddedPhotosBytes / (1024 * 1024)} MB.");

            photos.Add(new StoredPhoto
            {
                Id = Convert.ToHexString(RandomNumberGenerator.GetBytes(12)).ToLowerInvariant(),
                Data = processed.Data,
                ContentType = "image/webp",
                Width = processed.Width,
                Height = processed.Height,
                SizeBytes = processed.SizeBytes,
                CreatedAt = DateTime.UtcNow
            });
        }

        return photos;
    }
}
