using ErrorOr;
using Incident.Application.Common;
using SixLabors.ImageSharp;
using SixLabors.ImageSharp.Formats;
using SixLabors.ImageSharp.Formats.Webp;
using SixLabors.ImageSharp.Processing;

namespace Incident.Infrastructure.Imaging;

/// <summary>
/// Valida una imagen y la re-encodea a WebP, redimensionando si excede el ancho máximo.
/// </summary>
public sealed class WebpImageProcessor : IImageProcessor
{
    private static readonly HashSet<string> AllowedFormats = new(StringComparer.OrdinalIgnoreCase)
    {
        "JPEG",
        "PNG",
        "WEBP",
    };

    public async Task<ErrorOr<ProcessedImage>> ToWebpAsync(Stream input, CancellationToken ct = default)
    {
        if (input is null || !input.CanRead)
            return Error.Validation("Image.Invalid", "La imagen no es válida.");

        using var buffer = new MemoryStream();
        await input.CopyToAsync(buffer, ct);
        buffer.Position = 0;

        IImageInfo? info;
        try
        {
            info = await Image.IdentifyAsync(buffer, ct);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch (Exception)
        {
            return Error.Validation(
                "Image.InvalidFormat",
                "El archivo no es una imagen soportada (JPEG, PNG o WebP).");
        }

        if (info is null)
            return Error.Validation(
                "Image.InvalidFormat",
                "El archivo no es una imagen soportada (JPEG, PNG o WebP).");

        if ((long)info.Width * info.Height > ImageLimits.MaxPixels)
            return Error.Validation(
                "Image.TooLarge",
                "La imagen excede la cantidad de píxeles permitida.");

        buffer.Position = 0;

        Image image;
        IImageFormat? format;
        try
        {
            image = Image.Load(buffer, out format);
        }
        catch (OperationCanceledException)
        {
            throw;
        }
        catch (Exception)
        {
            return Error.Validation(
                "Image.InvalidFormat",
                "El contenido de la imagen no es válido.");
        }

        using (image)
        {
            if (format is null || !AllowedFormats.Contains(format.Name ?? string.Empty))
                return Error.Validation(
                    "Image.InvalidFormat",
                    "El formato de la imagen debe ser JPEG, PNG o WebP.");

            if (image.Width > ImageLimits.MaxWidth)
            {
                var ratio = ImageLimits.MaxWidth / (double)image.Width;
                var height = Math.Max(1, (int)Math.Round(image.Height * ratio));
                image.Mutate(x => x.Resize(ImageLimits.MaxWidth, height));
            }

            using var output = new MemoryStream();
            await image.SaveAsWebpAsync(
                output,
                new WebpEncoder { Quality = ImageLimits.WebpQuality },
                ct);

            var data = output.ToArray();

            return new ProcessedImage(data, image.Width, image.Height, data.LongLength);
        }
    }
}
