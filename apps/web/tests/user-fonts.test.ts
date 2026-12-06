import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { installUserFonts } from '../src/user-fonts';
import { buildCollection, buildFont } from './font-fixture';

type Provider = Parameters<NonNullable<StudioWindow['rhwpStudio']>['fonts']['setProvider']>[0];
interface StudioWindow {
  rhwpStudio?: {
    fonts: {
      setProvider(
        provider: {
          getSnapshot(signal: AbortSignal): Promise<{ revision: string; faces: Array<Record<string, unknown>> }>;
          readFace(id: string, revision: string, signal: AbortSignal): Promise<{ bytes: ArrayBuffer; faceIndex?: number }>;
        },
        options?: { layout?: boolean },
      ): void;
    };
  };
}

const batang = buildFont({ names: [{ nameId: 1, text: 'Sample Batang' }, { nameId: 1, text: '견본바탕', language: 0x0412 }] });
const pens = buildCollection([
  { names: [{ nameId: 1, text: 'Sample Pen' }] },
  { names: [{ nameId: 1, text: 'Sample Brush' }], weight: 700 },
]);

function fakeFetch(files: Record<string, ArrayBuffer>, index: unknown) {
  return vi.fn(async (input: RequestInfo | URL) => {
    const url = String(input);
    if (url === '/user-fonts/index.json') return new Response(JSON.stringify(index));
    const id = decodeURIComponent(url.replace('/user-fonts/', ''));
    return files[id] ? new Response(files[id]) : new Response('', { status: 404 });
  }) as unknown as typeof fetch & ReturnType<typeof vi.fn>;
}

describe('사용자 글꼴 연결', () => {
  let provider: Provider | null;
  let options: { layout?: boolean } | undefined;

  beforeEach(() => {
    // Node 의 전역 localStorage 가 jsdom 것을 가려서, 메모리 저장소로 바꿔 둔다.
    const memory = new Map<string, string>();
    vi.stubGlobal('localStorage', {
      getItem: (key: string) => memory.get(key) ?? null,
      setItem: (key: string, value: string) => void memory.set(key, value),
    });
    provider = null;
    options = undefined;
    (window as StudioWindow).rhwpStudio = {
      fonts: { setProvider: (next, nextOptions) => { provider = next; options = nextOptions; } },
    };
  });

  afterEach(() => {
    delete (window as StudioWindow).rhwpStudio;
    vi.unstubAllGlobals();
  });

  it('네이티브가 내준 글꼴을 조판에 쓰도록 upstream 통로에 올린다', async () => {
    const fetcher = fakeFetch({ 'batang.ttf': batang, 'pens.ttc': pens }, {
      fonts: [
        { id: 'batang.ttf', name: 'batang.ttf', size: batang.byteLength, modified: 1 },
        { id: 'pens.ttc', name: 'pens.ttc', size: pens.byteLength, modified: 2 },
      ],
    });
    expect(await installUserFonts(fetcher)).toBe(3);
    expect(options).toEqual({ layout: true });

    const snapshot = await provider!.getSnapshot(new AbortController().signal);
    expect(snapshot.faces.map((face) => [face.id, face.family, face.weight])).toEqual([
      ['batang.ttf#0', '견본바탕', 400],
      ['pens.ttc#0', 'Sample Pen', 400],
      ['pens.ttc#1', 'Sample Brush', 700],
    ]);
    expect(snapshot.faces[0].aliases).toEqual(['Sample Batang']);

    const data = await provider!.readFace('pens.ttc#1', snapshot.revision, new AbortController().signal);
    expect(data.faceIndex).toBe(1);
    expect(data.bytes.byteLength).toBe(pens.byteLength);
  });

  it('이름 정보를 기억해 두고 다음에는 글꼴 파일을 다시 읽지 않는다', async () => {
    const index = { fonts: [{ id: 'batang.ttf', name: 'batang.ttf', size: batang.byteLength, modified: 1 }] };
    await installUserFonts(fakeFetch({ 'batang.ttf': batang }, index));

    const second = fakeFetch({ 'batang.ttf': batang }, index);
    expect(await installUserFonts(second)).toBe(1);
    expect(second.mock.calls.map(([url]) => String(url))).toEqual(['/user-fonts/index.json']);

    // 파일이 바뀌면(크기·수정 시각) 다시 읽는다.
    const changed = fakeFetch({ 'batang.ttf': batang }, { fonts: [{ ...index.fonts[0], modified: 9 }] });
    await installUserFonts(changed);
    expect(changed.mock.calls).toHaveLength(2);
  });

  it('글꼴이 없거나 네이티브 셸이 없으면 아무것도 올리지 않는다', async () => {
    expect(await installUserFonts(fakeFetch({}, { fonts: [] }))).toBe(0);
    const offline = vi.fn(async () => { throw new TypeError('network'); }) as unknown as typeof fetch;
    expect(await installUserFonts(offline)).toBe(0);
    expect(provider).toBeNull();
  });

  it('글꼴이 아닌 파일과 잘못된 목록 항목은 건너뛴다', async () => {
    const junk = new TextEncoder().encode('not a font at all').buffer as ArrayBuffer;
    const fetcher = fakeFetch({ 'junk.ttf': junk, 'batang.ttf': batang }, {
      fonts: [
        { id: 'junk.ttf', name: 'junk.ttf', size: junk.byteLength, modified: 1 },
        { id: '../escape.ttf', name: 'x', size: 1, modified: 1 },
        { id: 'batang.ttf', name: 'batang.ttf', size: batang.byteLength, modified: 1 },
      ],
    });
    expect(await installUserFonts(fetcher)).toBe(1);
    const snapshot = await provider!.getSnapshot(new AbortController().signal);
    expect(snapshot.faces.map((face) => face.id)).toEqual(['batang.ttf#0']);
  });
});
