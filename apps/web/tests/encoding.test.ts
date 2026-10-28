import { describe, expect, it } from 'vitest';
import { base64ToBytes, bytesToBase64 } from '../src/encoding';
import { isSafeSvgReference } from '../src/print-document';

describe('encoding', () => {
  it('큰 바이트 배열도 base64 왕복이 같다', () => {
    const bytes = new Uint8Array(200_000).map((_, i) => (i * 31) % 256);
    expect(base64ToBytes(bytesToBase64(bytes))).toEqual(bytes);
  });

  it('HWP OLE 서명이 base64 로 보존된다', () => {
    const ole = new Uint8Array([0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]);
    expect(bytesToBase64(ole)).toBe('0M8R4KGxGuE=');
  });
});

describe('print svg sanitizing', () => {
  it('문서 내부 그림 데이터만 허용한다', () => {
    expect(isSafeSvgReference('#clip-1')).toBe(true);
    expect(isSafeSvgReference('data:image/png;base64,AAAA')).toBe(true);
    expect(isSafeSvgReference('javascript:alert(1)')).toBe(false);
    expect(isSafeSvgReference('https://example.com/a.png')).toBe(false);
    expect(isSafeSvgReference('data:text/html;base64,AAAA')).toBe(false);
  });
});
