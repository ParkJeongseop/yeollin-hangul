/**
 * 문서 첫 쪽을 작은 그림으로 만든다.
 *
 * 한글이 저장한 문서에는 미리보기 그림이 들어 있어 홈의 최근 문서 목록이 그것을 쓴다. 그림이 없는 문서
 * (다른 프로그램이 만든 파일 등)는 편집기에서 열렸을 때 여기서 만든 그림을 네이티브가 보관해 두고 쓴다.
 */

/** 아이콘형 칸(96pt)의 3배 화면을 채우는 너비. */
export const THUMBNAIL_WIDTH = 288;
const JPEG_QUALITY = 0.82;

export interface ThumbnailSource {
  pageCount: number;
  getPageInfo(pageNum: number): { width: number; height: number };
  renderPageToCanvas(pageNum: number, canvas: HTMLCanvasElement, scale?: number): void;
}

/** base64 JPEG 를 돌려준다. 문서가 비었거나 그릴 수 없으면 null. */
export function renderDocumentThumbnail(source: ThumbnailSource, width = THUMBNAIL_WIDTH): string | null {
  if (source.pageCount < 1) return null;
  const page = source.getPageInfo(0);
  if (!(page.width > 0) || !(page.height > 0)) return null;
  const scale = width / page.width;
  const rendered = document.createElement('canvas');
  rendered.width = Math.max(1, Math.round(page.width * scale));
  rendered.height = Math.max(1, Math.round(page.height * scale));
  source.renderPageToCanvas(0, rendered, scale);
  if (rendered.width < 1 || rendered.height < 1) return null;

  // 엔진이 캔버스 크기를 화면 배율에 맞춰 바꿀 수 있다. 정한 너비의 흰 바탕에 옮겨 그린다(JPEG 은 투명색이 없다).
  const output = document.createElement('canvas');
  output.width = width;
  output.height = Math.max(1, Math.round((width * page.height) / page.width));
  const context = output.getContext('2d');
  if (!context) return null;
  context.fillStyle = '#ffffff';
  context.fillRect(0, 0, output.width, output.height);
  context.drawImage(rendered, 0, 0, output.width, output.height);
  const url = output.toDataURL('image/jpeg', JPEG_QUALITY);
  const comma = url.indexOf(',');
  return url.startsWith('data:image/jpeg') && comma > 0 ? url.slice(comma + 1) : null;
}
