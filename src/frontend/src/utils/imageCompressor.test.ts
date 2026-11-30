import { describe, it, expect, vi, afterEach } from 'vitest';
import { compressImageToWebp, compressImagesToWebp } from './imageCompressor';

describe('imageCompressor', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('compresses and resizes landscape image to webp', async () => {
    vi.spyOn(URL, 'createObjectURL').mockReturnValue('blob:mock-url');
    const revokeSpy = vi.spyOn(URL, 'revokeObjectURL').mockImplementation(() => {});

    const drawImageMock = vi.fn();
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      drawImage: drawImageMock,
    } as unknown as CanvasRenderingContext2D);

    vi.spyOn(HTMLCanvasElement.prototype, 'toBlob').mockImplementation((callback) => {
      callback(new Blob(['webp-data'], { type: 'image/webp' }));
    });

    const OriginalImage = globalThis.Image;
    class MockImage {
      naturalWidth = 3840;
      naturalHeight = 2160;
      width = 3840;
      height = 2160;
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      set src(_value: string) {
        setTimeout(() => this.onload?.(), 0);
      }
    }
    globalThis.Image = MockImage as unknown as typeof Image;

    try {
      const input = new File(['raw-data'], 'campus_photo.JPG', { type: 'image/jpeg' });
      const result = await compressImageToWebp(input, { maxDimension: 1920, quality: 0.8 });

      expect(result.name).toBe('campus_photo.webp');
      expect(result.type).toBe('image/webp');
      expect(drawImageMock).toHaveBeenCalledWith(expect.anything(), 0, 0, 1920, 1080);
      expect(revokeSpy).toHaveBeenCalledWith('blob:mock-url');
    } finally {
      globalThis.Image = OriginalImage;
    }
  });

  it('resizes portrait image and handles batch compression via compressImagesToWebp', async () => {
    vi.spyOn(URL, 'createObjectURL').mockReturnValue('blob:mock-portrait');
    vi.spyOn(URL, 'revokeObjectURL').mockImplementation(() => {});

    const drawImageMock = vi.fn();
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      drawImage: drawImageMock,
    } as unknown as CanvasRenderingContext2D);

    vi.spyOn(HTMLCanvasElement.prototype, 'toBlob').mockImplementation((callback) => {
      callback(new Blob(['webp-data'], { type: 'image/webp' }));
    });

    const OriginalImage = globalThis.Image;
    class MockPortraitImage {
      naturalWidth = 1200;
      naturalHeight = 2400;
      width = 1200;
      height = 2400;
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      set src(_value: string) {
        setTimeout(() => this.onload?.(), 0);
      }
    }
    globalThis.Image = MockPortraitImage as unknown as typeof Image;

    try {
      const input = new File(['raw-data'], 'portrait', { type: 'image/png' });
      const results = await compressImagesToWebp([input], { maxDimension: 1200 });

      expect(results).toHaveLength(1);
      expect(results[0].name).toBe('portrait.webp');
      expect(drawImageMock).toHaveBeenCalledWith(expect.anything(), 0, 0, 600, 1200);
    } finally {
      globalThis.Image = OriginalImage;
    }
  });

  it('falls back to original file if image fails to load', async () => {
    vi.spyOn(URL, 'createObjectURL').mockReturnValue('blob:mock-err');
    vi.spyOn(URL, 'revokeObjectURL').mockImplementation(() => {});
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      drawImage: vi.fn(),
    } as unknown as CanvasRenderingContext2D);

    const OriginalImage = globalThis.Image;
    class ErrorImage {
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      set src(_value: string) {
        setTimeout(() => this.onerror?.(), 0);
      }
    }
    globalThis.Image = ErrorImage as unknown as typeof Image;

    try {
      const input = new File(['raw-data'], 'corrupt.png', { type: 'image/png' });
      const result = await compressImageToWebp(input);
      expect(result).toBe(input);
    } finally {
      globalThis.Image = OriginalImage;
    }
  });
});
