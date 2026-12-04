import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { LocalFontsModal } from '@/ui/local-fonts-modal';
import type { DocumentFontStatusReport } from '@/core/document-font-status';
import { installFontPromptAutoAnswer } from '../src/font-prompt';

/** upstream 확인창이 실제로 받는 보고서 모양. 번들에 없는 글꼴 하나가 로컬 확인을 기다린다. */
const report = {
  fonts: [{ fontName: '없는글꼴', status: 'needs-local-check', source: 'unknown', substituteFont: null }],
  summary: { total: 1, available: 0, needsLocalCheck: 1, webSubstitute: 0, missing: 0 },
  localSupported: true,
  localLoaded: true,
  shouldPromptLocalAccess: true,
} as unknown as DocumentFontStatusReport;

describe('font prompt auto answer', () => {
  let uninstall: () => void;

  beforeEach(() => {
    document.body.innerHTML = '';
    uninstall = installFontPromptAutoAnswer(document);
  });

  afterEach(() => uninstall());

  it('upstream 로컬 글꼴 확인창이 뜨면 대체 글꼴 보기로 바로 닫는다', async () => {
    const choice = await new LocalFontsModal(report).showAsync();
    expect(choice).toBe('web-substitute');
    expect(document.querySelector('.modal-overlay')).toBeNull();
  });

  it('다른 대화상자는 건드리지 않는다', async () => {
    const other = document.createElement('div');
    other.className = 'modal-overlay';
    other.innerHTML = '<div class="dialog-title">문서 정보</div><div class="dialog-footer"><button class="dialog-btn">닫기</button></div>';
    let clicked = false;
    other.querySelector('button')!.addEventListener('click', () => { clicked = true; });
    document.body.appendChild(other);
    await new Promise((resolve) => setTimeout(resolve, 0));
    expect(clicked).toBe(false);
  });
});
