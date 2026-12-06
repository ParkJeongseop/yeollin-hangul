/** 테스트용 최소 글꼴 바이트. 글리프 없이 `name`·`OS/2` 테이블만 넣는다(실제 글꼴 파일을 저장소에 두지 않는다). */

export interface FixtureName {
  nameId: number;
  text: string;
  /** Windows 언어 ID. 기본 0x0409(영어). */
  language?: number;
}

export interface FixtureFace {
  names: FixtureName[];
  weight?: number;
  italic?: boolean;
}

function nameTable(names: FixtureName[]): Uint8Array {
  const strings = names.map(({ text }) => {
    const bytes = new Uint8Array(text.length * 2);
    for (let index = 0; index < text.length; index += 1) {
      bytes[index * 2] = text.charCodeAt(index) >> 8;
      bytes[index * 2 + 1] = text.charCodeAt(index) & 0xff;
    }
    return bytes;
  });
  const header = 6 + names.length * 12;
  const table = new Uint8Array(header + strings.reduce((sum, bytes) => sum + bytes.length, 0));
  const view = new DataView(table.buffer);
  view.setUint16(2, names.length);
  view.setUint16(4, header);
  let offset = 0;
  names.forEach((name, index) => {
    const record = 6 + index * 12;
    view.setUint16(record, 3); // Windows
    view.setUint16(record + 2, 1); // Unicode BMP
    view.setUint16(record + 4, name.language ?? 0x0409);
    view.setUint16(record + 6, name.nameId);
    view.setUint16(record + 8, strings[index].length);
    view.setUint16(record + 10, offset);
    table.set(strings[index], header + offset);
    offset += strings[index].length;
  });
  return table;
}

function os2Table(weight: number, italic: boolean): Uint8Array {
  const table = new Uint8Array(96);
  const view = new DataView(table.buffer);
  view.setUint16(4, weight);
  view.setUint16(62, italic ? 0x0001 : 0x0040);
  return table;
}

/** 한 면의 SFNT 를 `base` 위치에 놓인 것으로 보고 만든다(TTC 안에서는 테이블 위치가 파일 기준이다). */
function sfnt(face: FixtureFace, base: number): Uint8Array {
  const tables: Array<[string, Uint8Array]> = [
    ['OS/2', os2Table(face.weight ?? 400, face.italic ?? false)],
    ['name', nameTable(face.names)],
  ];
  const directory = 12 + tables.length * 16;
  const total = directory + tables.reduce((sum, [, data]) => sum + Math.ceil(data.length / 4) * 4, 0);
  const bytes = new Uint8Array(total);
  const view = new DataView(bytes.buffer);
  view.setUint32(0, 0x0001_0000);
  view.setUint16(4, tables.length);
  let offset = directory;
  tables.forEach(([tag, data], index) => {
    const record = 12 + index * 16;
    for (let char = 0; char < 4; char += 1) bytes[record + char] = tag.charCodeAt(char);
    view.setUint32(record + 8, base + offset);
    view.setUint32(record + 12, data.length);
    bytes.set(data, offset);
    offset += Math.ceil(data.length / 4) * 4;
  });
  return bytes;
}

export function buildFont(face: FixtureFace): ArrayBuffer {
  return sfnt(face, 0).buffer as ArrayBuffer;
}

export function buildCollection(faces: FixtureFace[]): ArrayBuffer {
  const header = 12 + faces.length * 4;
  const parts: Uint8Array[] = [];
  let offset = header;
  for (const face of faces) {
    const part = sfnt(face, offset);
    parts.push(part);
    offset += part.length;
  }
  const bytes = new Uint8Array(offset);
  const view = new DataView(bytes.buffer);
  view.setUint32(0, 0x7474_6366);
  view.setUint32(4, 0x0001_0000);
  view.setUint32(8, faces.length);
  let position = header;
  parts.forEach((part, index) => {
    view.setUint32(12 + index * 4, position);
    bytes.set(part, position);
    position += part.length;
  });
  return bytes.buffer as ArrayBuffer;
}
