/**
 * 인쇄용 DOM 준비.
 *
 * 모바일 WebView 에는 upstream 이 쓰는 팝업·iframe `print()` 경로가 없다. 대신 현재 페이지에
 * `@media print` 전용 루트를 붙이고, 네이티브가 WebView 인쇄 포매터(iOS `viewPrintFormatter`,
 * Android `createPrintDocumentAdapter`)로 출력한다.
 *
 * 페이지 SVG 생성은 upstream 인쇄와 같은 계약을 따른다: `withPortableMetrics` 안에서
 * `renderPageSvgWithProfile(i, 'print')` 로 만들어 화면용 Canvas 측정값이 섞이지 않게 한다.
 * DOM 구성과 SVG 정리 규칙은 HOP(golbin/hop, MIT)의 print-dialog 를 바탕으로 했다.
 */
import type { CommandServices } from '@/command/types';
import { loadUserFontsForPrint } from './user-fonts';

export const PRINT_ROOT_ID = 'yeollin-print-root';
const PRINT_STYLE_ID = 'yeollin-print-style';
/**
 * 쪽 높이 여유. iOS 인쇄 포매터는 내용을 용지 폭에 맞춰 축소하는데, 이때 반올림으로 쪽이 용지보다
 * 1px 미만 커지면 넘친 조각이 빈 장이 된다(6쪽 문서가 11장으로 인쇄되던 문제). 1mm 여유로 막는다.
 */
const PAGE_HEIGHT_GUARD_MM = 1;
const PX_PER_INCH = 96;
const MM_PER_INCH = 25.4;

export interface PreparedPrintDocument {
  pageCount: number;
  pageWidthMm: number;
  pageHeightMm: number;
  dispose(): void;
}

export async function preparePrintDocument(
  services: CommandServices,
  onProgress?: (current: number, total: number) => void,
): Promise<PreparedPrintDocument | null> {
  const wasm = services.wasm;
  const pages = wasm.withPortableMetrics(() =>
    Array.from({ length: wasm.pageCount }, (_, index) => ({
      svg: wasm.renderPageSvgWithProfile(index, 'print'),
      info: wasm.getPageInfo(index),
    })),
  );
  if (pages.length === 0) return null;

  const first = pages[0].info;
  const pageWidthMm = round1((first.width * MM_PER_INCH) / PX_PER_INCH);
  const pageHeightMm = round1((first.height * MM_PER_INCH) / PX_PER_INCH);

  // 사용자가 넣은 글꼴은 SVG 가 찾는 이름으로 먼저 등록해 둔다(인쇄 포매터는 로드를 기다려 주지 않는다).
  await loadUserFontsForPrint(pages.map((page) => page.svg));

  removePrintDocument();
  const root = mountPrintShell(pageWidthMm, pageHeightMm);
  for (let i = 0; i < pages.length; i += 1) {
    appendPage(root, pages[i].svg);
    onProgress?.(i + 1, pages.length);
    if ((i + 1) % 5 === 0) await nextTask();
  }
  await nextFrame();
  await nextFrame();

  return {
    pageCount: pages.length,
    pageWidthMm,
    pageHeightMm,
    dispose: removePrintDocument,
  };
}

function mountPrintShell(widthMm: number, heightMm: number): HTMLElement {
  const style = document.createElement('style');
  style.id = PRINT_STYLE_ID;
  style.textContent = `
  @page { size: ${widthMm}mm ${heightMm}mm; margin: 0; }
  @media screen {
    #${PRINT_ROOT_ID} { display: none; }
  }
  @media print {
    html, body {
      margin: 0 !important;
      padding: 0 !important;
      background: #fff !important;
      overflow: visible !important;
      height: auto !important;
    }
    body > :not(#${PRINT_ROOT_ID}) { display: none !important; }
    #${PRINT_ROOT_ID} {
      display: block !important;
      width: ${widthMm}mm;
      margin: 0 !important;
      padding: 0 !important;
      background: #fff !important;
    }
    #${PRINT_ROOT_ID} .yeollin-print-page {
      width: ${widthMm}mm;
      height: calc(${heightMm}mm - ${PAGE_HEIGHT_GUARD_MM}mm);
      margin: 0 !important;
      padding: 0 !important;
      overflow: hidden;
      break-after: page;
      page-break-after: always;
      background: #fff;
    }
    #${PRINT_ROOT_ID} .yeollin-print-page:last-child {
      break-after: auto;
      page-break-after: auto;
    }
    #${PRINT_ROOT_ID} svg {
      display: block;
      width: 100% !important;
      height: 100% !important;
    }
  }`;
  const root = document.createElement('div');
  root.id = PRINT_ROOT_ID;
  root.setAttribute('aria-hidden', 'true');
  document.head.appendChild(style);
  document.body.appendChild(root);
  return root;
}

function appendPage(root: HTMLElement, svg: string): void {
  const page = document.createElement('div');
  page.className = 'yeollin-print-page';
  const node = parseSvg(svg);
  if (node) page.appendChild(node);
  root.appendChild(page);
}

function parseSvg(svg: string): SVGSVGElement | null {
  const parsed = new DOMParser().parseFromString(svg, 'image/svg+xml');
  if (parsed.querySelector('parsererror')) return null;
  const element = parsed.documentElement;
  if (element.tagName.toLowerCase() !== 'svg') return null;
  sanitizeSvg(element);
  return document.importNode(element, true) as unknown as SVGSVGElement;
}

function sanitizeSvg(root: Element): void {
  root.querySelectorAll('script, foreignObject, iframe, object, embed, link, meta').forEach((node) => node.remove());
  for (const element of [root, ...Array.from(root.querySelectorAll('*'))]) {
    for (const attribute of Array.from(element.attributes)) {
      const name = attribute.name.toLowerCase();
      const value = attribute.value.trim().toLowerCase();
      if (name.startsWith('on') || value.includes('javascript:')) {
        element.removeAttribute(attribute.name);
      } else if (['href', 'src', 'xlink:href'].includes(name) && !isSafeSvgReference(value)) {
        element.removeAttribute(attribute.name);
      }
    }
  }
}

export function isSafeSvgReference(value: string): boolean {
  const normalized = value.trim().toLowerCase();
  return normalized === ''
    || normalized.startsWith('#')
    || /^data:image\/(png|jpeg|jpg|gif|webp|bmp|svg\+xml);/.test(normalized);
}

export function removePrintDocument(): void {
  document.getElementById(PRINT_STYLE_ID)?.remove();
  document.getElementById(PRINT_ROOT_ID)?.remove();
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function nextFrame(): Promise<void> {
  return new Promise((resolve) => requestAnimationFrame(() => resolve()));
}

function nextTask(): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, 0));
}
