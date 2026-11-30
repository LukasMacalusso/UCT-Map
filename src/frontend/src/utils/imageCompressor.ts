export interface ImageCompressOptions {
  maxDimension?: number;
  quality?: number;
}

const DEFAULT_MAX_DIMENSION = 1920;
const DEFAULT_QUALITY = 0.8;

const replaceExtensionWithWebp = (filename: string): string => {
  const dotIndex = filename.lastIndexOf('.');
  const baseName = dotIndex > 0 ? filename.slice(0, dotIndex) : filename;
  return `${baseName}.webp`;
};

export const compressImageToWebp = async (
  file: File,
  options: ImageCompressOptions = {},
): Promise<File> => {
  const maxDimension = options.maxDimension ?? DEFAULT_MAX_DIMENSION;
  const quality = options.quality ?? DEFAULT_QUALITY;

  if (
    typeof document === 'undefined' ||
    typeof Image === 'undefined' ||
    typeof URL === 'undefined' ||
    typeof URL.createObjectURL !== 'function'
  ) {
    return file;
  }

  const canvas = document.createElement('canvas');
  let ctx: CanvasRenderingContext2D | null;
  try {
    ctx = canvas.getContext('2d');
  } catch {
    ctx = null;
  }

  if (!ctx || typeof canvas.toBlob !== 'function') {
    return file;
  }

  return new Promise<File>((resolve) => {
    const objectUrl = URL.createObjectURL(file);
    const img = new Image();

    const cleanup = () => {
      if (typeof URL.revokeObjectURL === 'function') {
        URL.revokeObjectURL(objectUrl);
      }
    };

    img.onload = () => {
      cleanup();

      const originalWidth = img.naturalWidth || img.width;
      const originalHeight = img.naturalHeight || img.height;

      if (!originalWidth || !originalHeight) {
        resolve(file);
        return;
      }

      let targetWidth = originalWidth;
      let targetHeight = originalHeight;

      if (originalWidth > maxDimension || originalHeight > maxDimension) {
        if (originalWidth >= originalHeight) {
          targetWidth = maxDimension;
          targetHeight = Math.max(1, Math.round((originalHeight * maxDimension) / originalWidth));
        } else {
          targetHeight = maxDimension;
          targetWidth = Math.max(1, Math.round((originalWidth * maxDimension) / originalHeight));
        }
      }

      canvas.width = targetWidth;
      canvas.height = targetHeight;
      ctx.drawImage(img, 0, 0, targetWidth, targetHeight);

      canvas.toBlob(
        (blob) => {
          if (!blob) {
            resolve(file);
            return;
          }

          const webpFile = new File([blob], replaceExtensionWithWebp(file.name), {
            type: 'image/webp',
            lastModified: Date.now(),
          });
          resolve(webpFile);
        },
        'image/webp',
        quality,
      );
    };

    img.onerror = () => {
      cleanup();
      resolve(file);
    };

    img.src = objectUrl;
  });
};

export const compressImagesToWebp = async (
  files: File[],
  options: ImageCompressOptions = {},
): Promise<File[]> => {
  return Promise.all(files.map((file) => compressImageToWebp(file, options)));
};
