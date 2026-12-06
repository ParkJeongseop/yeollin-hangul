import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderDocumentThumbnail, THUMBNAIL_WIDTH } from '../src/thumbnail';

function stubCanvas(dataUrl: string) {
  const drawn: Array<{ width: number; height: number }> = [];
  vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockImplementation(function (this: HTMLCanvasElement) {
    return {
      fillStyle: '',
      fillRect: () => {},
      drawImage: () => drawn.push({ width: this.width, height: this.height }),
    } as unknown as CanvasRenderingContext2D;
  } as never);
  vi.spyOn(HTMLCanvasElement.prototype, 'toDataURL').mockReturnValue(dataUrl);
  return drawn;
}

describe('renderDocumentThumbnail', () => {
  afterEach(() => vi.restoreAllMocks());

  it('첫 쪽을 정한 너비와 쪽 비율로 그려 base64 JPEG 를 돌려준다', () => {
    const drawn = stubCanvas('data:image/jpeg;base64,QUJD');
    const renderPageToCanvas = vi.fn();
    const data = renderDocumentThumbnail({
      pageCount: 3,
      getPageInfo: () => ({ width: 794, height: 1123 }),
      renderPageToCanvas,
    });
    expect(data).toBe('QUJD');
    expect(renderPageToCanvas).toHaveBeenCalledTimes(1);
    expect(renderPageToCanvas.mock.calls[0][0]).toBe(0);
    expect(renderPageToCanvas.mock.calls[0][2]).toBeCloseTo(THUMBNAIL_WIDTH / 794);
    expect(drawn).toEqual([{ width: THUMBNAIL_WIDTH, height: Math.round((THUMBNAIL_WIDTH * 1123) / 794) }]);
  });

  it('쪽이 없거나 크기를 모르면 그리지 않는다', () => {
    stubCanvas('data:image/jpeg;base64,QUJD');
    const renderPageToCanvas = vi.fn();
    expect(renderDocumentThumbnail({ pageCount: 0, getPageInfo: () => ({ width: 1, height: 1 }), renderPageToCanvas })).toBeNull();
    expect(renderDocumentThumbnail({ pageCount: 1, getPageInfo: () => ({ width: 0, height: 0 }), renderPageToCanvas })).toBeNull();
    expect(renderPageToCanvas).not.toHaveBeenCalled();
  });

  it('JPEG 로 내보내지 못하면 null 을 돌려준다', () => {
    stubCanvas('data:,');
    expect(renderDocumentThumbnail({ pageCount: 1, getPageInfo: () => ({ width: 100, height: 100 }), renderPageToCanvas: () => {} })).toBeNull();
  });
});
