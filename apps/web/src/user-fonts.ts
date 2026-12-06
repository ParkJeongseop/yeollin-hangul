/**
 * 사용자가 앱에 넣은 글꼴을 편집기에 연결한다.
 *
 * 네이티브 셸은 글꼴 파일을 앱 안에 보관하고 두 경로로 내준다(브리지 메시지는 쓰지 않는다).
 *  - `/user-fonts/index.json`: `{ fonts: [{ id, name, size, modified }] }`
 *  - `/user-fonts/<id>`: 글꼴 파일 바이트
 * 여기서는 파일마다 이름 정보를 읽어 upstream 의 호스트 글꼴 통로(`rhwpStudio.fonts.setProvider`)에 올린다.
 * 화면(Canvas) 조판·그리기는 upstream 이 필요한 면만 `readFace` 로 가져가 쓴다.
 *
 * 인쇄·PDF 는 SVG 의 `font-family` 를 CSS 글꼴에서 찾는데, upstream 은 호스트 글꼴을 내부 별칭으로만
 * 등록한다. 그래서 인쇄 직전에 문서가 가리키는 글꼴만 실제 이름으로 한 번 더 등록한다(`loadUserFontsForPrint`).
 */
import { normalizeFontFaceData } from '@/core/sfnt-face.ts';
import { readFontFaces, type FontFaceInfo } from './sfnt-names';

export const USER_FONTS_PATH = '/user-fonts/';
const INDEX_URL = `${USER_FONTS_PATH}index.json`;
const CACHE_KEY = 'yeollin.userFonts.v1';
const STUDIO_POLL_MS = 50;
const STUDIO_TIMEOUT_MS = 30_000;

export interface UserFontFile {
  id: string;
  name: string;
  size: number;
  modified: number;
}

interface HostFace {
  id: string;
  family: string;
  fullName: string;
  postscriptName: string;
  style: string;
  aliases: string[];
  weight: number;
  slant: 'normal' | 'italic' | 'oblique';
}

interface HostFontProvider {
  getSnapshot(signal: AbortSignal): Promise<{ revision: string; faces: HostFace[] }>;
  readFace(id: string, revision: string, signal: AbortSignal): Promise<{ bytes: ArrayBuffer; faceIndex?: number }>;
  subscribe(onChange: () => void): () => void;
}

interface StudioFonts {
  fonts?: { setProvider(provider: HostFontProvider | null, options?: { layout?: boolean }): unknown };
}

interface RegisteredFace {
  file: UserFontFile;
  info: FontFaceInfo;
}

type MetadataCache = Record<string, { stamp: string; faces: FontFaceInfo[] }>;

let registered: RegisteredFace[] = [];
const printLoaded = new Set<string>();

/** 등록된 글꼴 면 수를 돌려준다. 네이티브 셸이 없거나 글꼴이 없으면 0. */
export async function installUserFonts(fetcher: typeof fetch = fetch): Promise<number> {
  const files = await listFiles(fetcher);
  if (files.length === 0) return 0;

  const cache = readCache();
  const nextCache: MetadataCache = {};
  const faces: RegisteredFace[] = [];
  for (const file of files) {
    const stamp = `${file.size}:${file.modified}`;
    let infos = cache[file.id]?.stamp === stamp ? cache[file.id].faces : null;
    if (!infos) {
      const bytes = await readFile(file.id, fetcher).catch(() => null);
      infos = bytes ? readFontFaces(bytes) : [];
    }
    nextCache[file.id] = { stamp, faces: infos };
    for (const info of infos) faces.push({ file, info });
  }
  writeCache(nextCache);
  registered = faces;
  if (faces.length === 0) return 0;

  const studio = await waitForStudioFonts();
  if (!studio) return 0;
  const revision = files.map((file) => `${file.id}:${file.size}:${file.modified}`).join('|').slice(0, 1024);
  const provider: HostFontProvider = {
    getSnapshot: async () => ({ revision, faces: faces.map(toHostFace) }),
    readFace: async (id) => {
      const face = faces.find((candidate) => faceId(candidate) === id);
      if (!face) throw new Error(`unknown font face: ${id}`);
      return { bytes: await readFile(face.file.id, fetcher), faceIndex: face.info.faceIndex };
    },
    // 글꼴 목록은 편집기를 띄울 때 한 번 정해진다. 바뀌면 다음에 문서를 열 때 반영된다.
    subscribe: () => () => {},
  };
  await studio.setProvider(provider, { layout: true });
  return faces.length;
}

/**
 * 인쇄용 SVG 가 가리키는 사용자 글꼴을 실제 이름으로 CSS 에 등록하고 로드가 끝나기를 기다린다.
 * 등록한 면 수를 돌려준다.
 */
export async function loadUserFontsForPrint(svgs: readonly string[], fetcher: typeof fetch = fetch): Promise<number> {
  if (registered.length === 0 || typeof FontFace === 'undefined') return 0;
  let loaded = 0;
  for (const face of registered) {
    const names = namesOf(face.info).filter((name) => !printLoaded.has(printKey(face, name)) && svgs.some((svg) => svg.includes(name)));
    if (names.length === 0) continue;
    try {
      const source = normalizeFontFaceData(await readFile(face.file.id, fetcher), face.info.faceIndex);
      if (!source) continue;
      for (const name of names) {
        const cssFace = new FontFace(name, source, {
          weight: String(face.info.weight),
          style: face.info.slant === 'normal' ? 'normal' : face.info.slant,
        });
        await cssFace.load();
        document.fonts.add(cssFace);
        printLoaded.add(printKey(face, name));
      }
      loaded += 1;
    } catch (error) {
      console.warn(`[yeollin] 글꼴을 인쇄용으로 등록하지 못했습니다: ${face.file.name}`, error);
    }
  }
  return loaded;
}

function namesOf(info: FontFaceInfo): string[] {
  return [...new Set([info.family, ...info.aliases])];
}

function faceId(face: RegisteredFace): string {
  return `${face.file.id}#${face.info.faceIndex}`;
}

function printKey(face: RegisteredFace, name: string): string {
  return `${faceId(face)}\n${name}`;
}

function toHostFace(face: RegisteredFace): HostFace {
  const { info } = face;
  return {
    id: faceId(face),
    family: info.family,
    fullName: info.fullName,
    postscriptName: info.postscriptName,
    style: info.style,
    aliases: info.aliases,
    weight: info.weight,
    slant: info.slant,
  };
}

async function listFiles(fetcher: typeof fetch): Promise<UserFontFile[]> {
  try {
    const response = await fetcher(INDEX_URL, { cache: 'no-store' });
    if (!response.ok) return [];
    const body = (await response.json()) as { fonts?: unknown };
    if (!Array.isArray(body.fonts)) return [];
    return body.fonts.filter(isUserFontFile);
  } catch {
    // 브라우저 개발 서버처럼 네이티브 셸이 없는 환경.
    return [];
  }
}

function isUserFontFile(value: unknown): value is UserFontFile {
  const file = value as Partial<UserFontFile> | null;
  return !!file && typeof file.id === 'string' && file.id.length > 0 && !file.id.includes('/')
    && typeof file.name === 'string' && typeof file.size === 'number' && typeof file.modified === 'number';
}

async function readFile(id: string, fetcher: typeof fetch): Promise<ArrayBuffer> {
  const response = await fetcher(`${USER_FONTS_PATH}${encodeURIComponent(id)}`, { cache: 'no-store' });
  if (!response.ok) throw new Error(`font ${id}: HTTP ${response.status}`);
  return response.arrayBuffer();
}

function readCache(): MetadataCache {
  try {
    const parsed = JSON.parse(localStorage.getItem(CACHE_KEY) ?? '{}') as MetadataCache;
    return parsed && typeof parsed === 'object' ? parsed : {};
  } catch {
    return {};
  }
}

function writeCache(cache: MetadataCache): void {
  try {
    localStorage.setItem(CACHE_KEY, JSON.stringify(cache));
  } catch {
    // 저장소를 못 쓰면 다음에 다시 읽으면 된다.
  }
}

async function waitForStudioFonts(): Promise<NonNullable<StudioFonts['fonts']> | null> {
  const deadline = Date.now() + STUDIO_TIMEOUT_MS;
  while (Date.now() < deadline) {
    const fonts = (window as unknown as { rhwpStudio?: StudioFonts }).rhwpStudio?.fonts;
    if (fonts) return fonts;
    await new Promise((resolve) => setTimeout(resolve, STUDIO_POLL_MS));
  }
  return null;
}
