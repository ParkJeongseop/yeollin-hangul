import { describe, expect, it } from 'vitest';
import { msg } from '../src/messages';

describe('plugin messages', () => {
  it('로케일에 맞는 문구를 고른다', () => {
    expect(msg('exportPdf', {}, 'ko')).toBe('PDF로 내보내기');
    expect(msg('exportPdf', {}, 'en')).toBe('Export to PDF');
  });

  it('자리 표시자를 채운다', () => {
    expect(msg('saved', { name: '보고서.hwp' }, 'ko')).toBe('보고서.hwp 저장됨');
    expect(msg('saved', { name: 'report.hwp' }, 'en')).toBe('Saved report.hwp');
  });
});
