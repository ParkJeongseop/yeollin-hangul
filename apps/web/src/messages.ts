/**
 * 열린한글 플러그인이 화면에 내보내는 문구(메뉴 항목, 알림).
 *
 * 편집기 본체의 문구는 upstream 의 i18n 이 맡고, 언어는 네이티브 셸이 주소의 `?lang=` 로 정한다
 * (기기 언어가 한국어면 ko, 아니면 en). 여기서는 같은 로케일을 읽어 플러그인 문구만 맞춘다.
 */
import { getLocale, type Locale } from '@/i18n/core.ts';

const MESSAGES = {
  save: { ko: '저장', en: 'Save' },
  saveAs: { ko: '다른 이름으로 저장', en: 'Save As' },
  saveAsHwp: { ko: 'HWP로 저장', en: 'Save as HWP' },
  saveAsHwpx: { ko: 'HWPX로 저장', en: 'Save as HWPX' },
  share: { ko: '공유', en: 'Share' },
  exportPdf: { ko: 'PDF로 내보내기', en: 'Export to PDF' },
  print: { ko: '인쇄', en: 'Print' },
  busy: { ko: '이전 작업이 끝난 뒤 다시 시도하세요.', en: 'Try again after the current task finishes.' },
  failed: { ko: '작업을 마치지 못했습니다: {detail}', en: 'Could not finish: {detail}' },
  saved: { ko: '{name} 저장됨', en: 'Saved {name}' },
  newDocumentName: { ko: '새 문서.hwp', en: 'Untitled.hwp' },
  editorNotReady: {
    ko: '편집기를 준비하지 못했습니다. 화면을 닫고 다시 시도하세요.',
    en: 'The editor could not start. Close this screen and try again.',
  },
  imageSizeUnknown: { ko: '이미지 크기를 확인할 수 없습니다.', en: 'Could not read the image size.' },
  imageUnreadable: { ko: '이 이미지 파일을 읽지 못했습니다.', en: 'Could not read this image file.' },
  paginationFailed: {
    ko: '출력 전 쪽 나누기를 끝내지 못했습니다 ({detail})',
    en: 'Could not finish paginating before output ({detail})',
  },
} as const satisfies Record<string, Record<Locale, string>>;

export type MessageKey = keyof typeof MESSAGES;

export function msg(key: MessageKey, params: Record<string, string | number> = {}, locale: Locale = getLocale()): string {
  return MESSAGES[key][locale].replace(/\{(\w+)\}/g, (match, name: string) =>
    name in params ? String(params[name]) : match,
  );
}
