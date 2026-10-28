import { describe, expect, it } from 'vitest';
import {
  defaultSaveFormat,
  normalizeSourceFormat,
  replaceExtension,
  resolveSaveMode,
  saveFormatFromFileName,
} from '../src/save-policy';

describe('save policy', () => {
  it('원본과 같은 형식일 때만 제자리 저장한다', () => {
    expect(resolveSaveMode('save', 'hwp', 'hwp')).toBe('save');
    expect(resolveSaveMode('save', 'hwpx', 'hwpx')).toBe('save');
    expect(resolveSaveMode('save', 'hwp', 'hwpx')).toBe('saveAs');
    // 새 문서나 HML 원본처럼 덮어쓸 파일 형식이 없으면 항상 다른 이름으로 저장
    expect(resolveSaveMode('save', null, 'hwp')).toBe('saveAs');
    expect(resolveSaveMode('saveAs', 'hwp', 'hwp')).toBe('saveAs');
  });

  it('파일 이름에서 저장 형식을 읽는다', () => {
    expect(saveFormatFromFileName('보고서.HWP')).toBe('hwp');
    expect(saveFormatFromFileName('보고서.hwpx')).toBe('hwpx');
    expect(saveFormatFromFileName('보고서.hml')).toBeNull();
    expect(saveFormatFromFileName('카톡파일')).toBeNull();
  });

  it('확장자를 바꾸되 이름은 유지한다', () => {
    expect(replaceExtension('사업계획서.hwp', 'hwpx')).toBe('사업계획서.hwpx');
    expect(replaceExtension('양식.hml', 'hwp')).toBe('양식.hwp');
    expect(replaceExtension('메모', 'pdf')).toBe('메모.pdf');
    expect(replaceExtension('  ', 'hwp')).toBe('문서.hwp');
  });

  it('원본 형식에서 기본 저장 형식을 고른다', () => {
    expect(defaultSaveFormat('hwpx')).toBe('hwpx');
    expect(defaultSaveFormat('hwp')).toBe('hwp');
    expect(defaultSaveFormat('hml')).toBe('hwp');
    expect(normalizeSourceFormat('HWPX')).toBe('hwpx');
    expect(normalizeSourceFormat('hwp3')).toBe('unknown');
  });
});
