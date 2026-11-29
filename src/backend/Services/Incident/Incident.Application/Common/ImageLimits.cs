namespace Incident.Application.Common;

public static class ImageLimits
{
    public const int MaxFilesPerRequest = 3;

    public const long MaxFileSizeBytes = 5 * 1024 * 1024;

    public const long MaxTotalSizeBytes = 15 * 1024 * 1024;

    public const int MaxWidth = 1920;

    public const long MaxPixels = 40_000_000;

    public const int WebpQuality = 80;

    /// <summary>
    /// Tope de bytes ya convertidos a WebP dentro del documento padre.
    /// Se mantiene por debajo del límite de 16 MB de un documento de MongoDB.
    /// </summary>
    public const long MaxEmbeddedPhotosBytes = 14 * 1024 * 1024;
}
