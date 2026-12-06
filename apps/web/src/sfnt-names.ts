/**
 * 글꼴 파일(TTF/OTF/TTC)의 이름 정보를 읽는다.
 *
 * 사용자가 앱에 넣은 글꼴을 upstream 의 호스트 글꼴 통로(`rhwpStudio.fonts.setProvider`)에 올리려면
 * 글꼴 이름·굵기·기울임을 알아야 한다. 문서는 글꼴을 이름으로 가리키므로("함초롬바탕", "HY헤드라인M"),
 * `name` 테이블의 한글·영문 이름을 모두 모아 어느 쪽으로 적혀 있어도 찾게 한다.
 * 글리프는 읽지 않는다. 머리와 `name`, `OS/2`, `head` 테이블만 본다.
 */

export interface FontFaceInfo {
  /** TTC 안에서의 순번. 단독 글꼴은 0. */
  faceIndex: number;
  family: string;
  fullName: string;
  postscriptName: string;
  style: string;
  /** family 외에 이 글꼴을 가리키는 이름들(다른 언어 이름, 전체 이름). */
  aliases: string[];
  weight: number;
  slant: 'normal' | 'italic' | 'oblique';
}

const TTC_TAG = 0x7474_6366; // 'ttcf'
const SFNT_VERSIONS = [0x0001_0000, 0x4f54_544f, 0x7472_7565, 0x7479_7031]; // 1.0, 'OTTO', 'true', 'typ1'
const MAX_FACES = 64;
const MAX_TABLES = 4096;
const MAX_NAME_RECORDS = 4096;
const MAX_ALIASES = 16;

const NAME_FAMILY = 1;
const NAME_SUBFAMILY = 2;
const NAME_FULL = 4;
const NAME_POSTSCRIPT = 6;
const NAME_TYPOGRAPHIC_FAMILY = 16;
const NAME_TYPOGRAPHIC_SUBFAMILY = 17;

const WINDOWS_KOREAN = 0x0412;
const WINDOWS_ENGLISH_US = 0x0409;

/** 글꼴 파일로 보이는지(서명만). 네이티브의 가져오기 검사와 같은 기준이다. */
export function looksLikeFont(buffer: ArrayBuffer): boolean {
  if (buffer.byteLength < 12) return false;
  const signature = new DataView(buffer).getUint32(0, false);
  return signature === TTC_TAG || SFNT_VERSIONS.includes(signature);
}

/** 파일에 든 글꼴 면을 모두 읽는다. 읽을 수 없는 파일이면 빈 배열. */
export function readFontFaces(buffer: ArrayBuffer): FontFaceInfo[] {
  if (!looksLikeFont(buffer)) return [];
  const view = new DataView(buffer);
  const offsets: number[] = [];
  if (view.getUint32(0, false) === TTC_TAG) {
    const count = Math.min(view.getUint32(8, false), MAX_FACES);
    for (let index = 0; index < count && 12 + index * 4 + 4 <= view.byteLength; index += 1) {
      offsets.push(view.getUint32(12 + index * 4, false));
    }
  } else {
    offsets.push(0);
  }
  const faces: FontFaceInfo[] = [];
  offsets.forEach((offset, faceIndex) => {
    try {
      const face = readFace(view, offset, faceIndex);
      if (face) faces.push(face);
    } catch {
      // 깨진 면은 건너뛴다(범위를 벗어난 읽기는 RangeError 로 온다).
    }
  });
  return faces;
}

interface NameRecord {
  nameId: number;
  platform: number;
  language: number;
  text: string;
}

function readFace(view: DataView, offset: number, faceIndex: number): FontFaceInfo | null {
  if (!SFNT_VERSIONS.includes(view.getUint32(offset, false))) return null;
  const tableCount = view.getUint16(offset + 4, false);
  if (tableCount === 0 || tableCount > MAX_TABLES) return null;
  const tables = new Map<string, { offset: number; length: number }>();
  for (let index = 0; index < tableCount; index += 1) {
    const record = offset + 12 + index * 16;
    const tag = String.fromCharCode(
      view.getUint8(record), view.getUint8(record + 1), view.getUint8(record + 2), view.getUint8(record + 3),
    );
    tables.set(tag, { offset: view.getUint32(record + 8, false), length: view.getUint32(record + 12, false) });
  }
  const nameTable = tables.get('name');
  if (!nameTable) return null;
  const records = readNameRecords(view, nameTable.offset, nameTable.length);

  const families = uniqueNames([...pickAll(records, NAME_FAMILY), ...pickAll(records, NAME_TYPOGRAPHIC_FAMILY)]);
  // 한글 문서는 글꼴을 한글 이름으로 적는 일이 많다. 한글 이름이 있으면 그것을 대표 이름으로 쓴다.
  const family = pick(records, NAME_FAMILY, WINDOWS_KOREAN)
    ?? pick(records, NAME_FAMILY, WINDOWS_ENGLISH_US)
    ?? families[0];
  if (!family) return null;
  const fullNames = uniqueNames(pickAll(records, NAME_FULL));
  const fullName = pick(records, NAME_FULL, WINDOWS_KOREAN) ?? pick(records, NAME_FULL, WINDOWS_ENGLISH_US) ?? fullNames[0] ?? family;
  const style = pick(records, NAME_SUBFAMILY, WINDOWS_ENGLISH_US)
    ?? pickAll(records, NAME_SUBFAMILY)[0]
    ?? pickAll(records, NAME_TYPOGRAPHIC_SUBFAMILY)[0]
    ?? 'Regular';
  const postscriptName = pickAll(records, NAME_POSTSCRIPT).find((name) => /^[\x21-\x7e]+$/.test(name)) ?? '';
  const aliases = uniqueNames([...families, ...fullNames]).filter((name) => name !== family).slice(0, MAX_ALIASES);

  let weight = 400;
  let slant: FontFaceInfo['slant'] = 'normal';
  const os2 = tables.get('OS/2');
  if (os2 && os2.length >= 64) {
    const weightClass = view.getUint16(os2.offset + 4, false);
    if (weightClass >= 1 && weightClass <= 1000) weight = weightClass;
    const selection = view.getUint16(os2.offset + 62, false);
    if (selection & 0x0200) slant = 'oblique';
    if (selection & 0x0001) slant = 'italic';
  } else {
    const head = tables.get('head');
    if (head && head.length >= 46) {
      const macStyle = view.getUint16(head.offset + 44, false);
      if (macStyle & 0x0001) weight = 700;
      if (macStyle & 0x0002) slant = 'italic';
    }
  }
  return { faceIndex, family, fullName, postscriptName, style, aliases, weight, slant };
}

function readNameRecords(view: DataView, start: number, length: number): NameRecord[] {
  if (length < 6) return [];
  const count = Math.min(view.getUint16(start + 2, false), MAX_NAME_RECORDS);
  const storage = start + view.getUint16(start + 4, false);
  const end = start + length;
  const records: NameRecord[] = [];
  for (let index = 0; index < count; index += 1) {
    const record = start + 6 + index * 12;
    if (record + 12 > end) break;
    const platform = view.getUint16(record, false);
    const encoding = view.getUint16(record + 2, false);
    const language = view.getUint16(record + 4, false);
    const nameId = view.getUint16(record + 6, false);
    const byteLength = view.getUint16(record + 8, false);
    const offset = storage + view.getUint16(record + 10, false);
    if (nameId > NAME_TYPOGRAPHIC_SUBFAMILY || byteLength === 0 || offset + byteLength > view.byteLength) continue;
    const text = decodeName(view, offset, byteLength, platform, encoding);
    if (text) records.push({ nameId, platform, language, text });
  }
  return records;
}

function decodeName(view: DataView, offset: number, length: number, platform: number, encoding: number): string | null {
  const bytes = new Uint8Array(view.buffer, view.byteOffset + offset, length);
  let text: string;
  if (platform === 0 || platform === 3) {
    text = '';
    for (let index = 0; index + 1 < length; index += 2) text += String.fromCharCode((bytes[index] << 8) | bytes[index + 1]);
  } else if (platform === 1 && encoding === 0) {
    // Mac Roman. 글꼴 이름에 쓰이는 범위는 ASCII 와 같다. 그 밖의 글자가 있으면 믿지 않는다.
    if (bytes.some((byte) => byte >= 0x80)) return null;
    text = String.fromCharCode(...bytes);
  } else if (platform === 1 && encoding === 3) {
    try {
      text = new TextDecoder('euc-kr', { fatal: true }).decode(bytes);
    } catch {
      return null;
    }
  } else {
    return null;
  }
  text = text.replace(/\0/g, '').trim();
  return text.length > 0 && text.length <= 255 ? text : null;
}

function pick(records: NameRecord[], nameId: number, windowsLanguage: number): string | undefined {
  return records.find((record) => record.nameId === nameId && record.platform === 3 && record.language === windowsLanguage)?.text;
}

function pickAll(records: NameRecord[], nameId: number): string[] {
  return records.filter((record) => record.nameId === nameId).map((record) => record.text);
}

function uniqueNames(names: string[]): string[] {
  return [...new Set(names)];
}
