import { describe, expect, it } from 'vitest';
import { looksLikeFont, readFontFaces } from '../src/sfnt-names';
import { buildCollection, buildFont } from './font-fixture';

const KOREAN = 0x0412;

describe('글꼴 이름 읽기', () => {
  it('한글 이름을 대표 이름으로, 영문 이름을 별칭으로 읽는다', () => {
    const [face] = readFontFaces(buildFont({
      names: [
        { nameId: 1, text: 'Sample Batang' },
        { nameId: 2, text: 'Regular' },
        { nameId: 4, text: 'Sample Batang Regular' },
        { nameId: 6, text: 'SampleBatang-Regular' },
        { nameId: 1, text: '견본바탕', language: KOREAN },
        { nameId: 4, text: '견본바탕', language: KOREAN },
      ],
    }));
    expect(face).toMatchObject({
      faceIndex: 0,
      family: '견본바탕',
      fullName: '견본바탕',
      postscriptName: 'SampleBatang-Regular',
      style: 'Regular',
      weight: 400,
      slant: 'normal',
    });
    expect(face.aliases).toEqual(['Sample Batang', 'Sample Batang Regular']);
  });

  it('영문 이름만 있는 글꼴과 굵기·기울임을 읽는다', () => {
    const [face] = readFontFaces(buildFont({
      names: [{ nameId: 1, text: 'Sample Sans' }, { nameId: 2, text: 'Bold Italic' }],
      weight: 700,
      italic: true,
    }));
    expect(face).toMatchObject({ family: 'Sample Sans', fullName: 'Sample Sans', style: 'Bold Italic', weight: 700, slant: 'italic' });
    expect(face.aliases).toEqual([]);
  });

  it('TTC 에 든 면을 순번과 함께 모두 읽는다', () => {
    const faces = readFontFaces(buildCollection([
      { names: [{ nameId: 1, text: 'Sample Pen' }] },
      { names: [{ nameId: 1, text: 'Sample Brush' }, { nameId: 1, text: '견본붓', language: KOREAN }] },
    ]));
    expect(faces.map((face) => [face.faceIndex, face.family])).toEqual([[0, 'Sample Pen'], [1, '견본붓']]);
  });

  it('글꼴이 아니거나 잘린 파일은 빈 목록을 돌려준다', () => {
    expect(looksLikeFont(new TextEncoder().encode('%PDF-1.7 not a font').buffer as ArrayBuffer)).toBe(false);
    expect(readFontFaces(new ArrayBuffer(4))).toEqual([]);
    const whole = buildFont({ names: [{ nameId: 1, text: 'Sample Sans' }] });
    expect(readFontFaces(whole.slice(0, 40))).toEqual([]);
  });
});
