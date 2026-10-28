/**
 * 저장 형식·덮어쓰기 판단. upstream 모듈에 의존하지 않는 순수 함수만 둔다(단위 테스트 대상).
 */
import type { SaveFormat, SourceFormat } from './bridge/protocol';

export function normalizeSourceFormat(value: string): SourceFormat {
  const lower = value.toLowerCase();
  return lower === 'hwp' || lower === 'hwpx' || lower === 'hml' ? lower : 'unknown';
}

export function defaultSaveFormat(source: SourceFormat): SaveFormat {
  return source === 'hwpx' ? 'hwpx' : 'hwp';
}

export function resolveSaveMode(
  requested: 'save' | 'saveAs',
  currentFormat: SaveFormat | null,
  format: SaveFormat,
): 'save' | 'saveAs' {
  return requested === 'save' && currentFormat === format ? 'save' : 'saveAs';
}

export function saveFormatFromFileName(fileName: string): SaveFormat | null {
  const match = /\.(hwpx?)$/i.exec(fileName.trim());
  return match ? (match[1].toLowerCase() as SaveFormat) : null;
}

export function replaceExtension(fileName: string, extension: string): string {
  const trimmed = fileName.trim() || '문서';
  const base = trimmed.replace(/\.(hwp|hwpx|hml|xml|pdf)$/i, '');
  return `${base}.${extension}`;
}
