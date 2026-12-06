/**
 * 열린한글 웹 ↔ 네이티브 브리지 계약 (protocol v1).
 *
 * 이 파일이 계약의 정본이다. iOS(`apps/ios/.../BridgeProtocol.swift`)와
 * Android(`apps/android/.../BridgeProtocol.kt`)는 같은 메서드 이름과 필드를 그대로 구현한다.
 * 필드를 바꾸면 docs/BRIDGE.md 와 두 네이티브 구현을 같은 커밋에서 함께 고친다.
 *
 * 전송은 모두 JSON 문자열 한 덩어리다.
 *  - 웹 → 네이티브: `request`(응답 필요) 또는 `notify`(응답 없음)
 *  - 네이티브 → 웹: `response`(request 의 짝) 또는 `event`
 */

export const BRIDGE_PROTOCOL_VERSION = 1 as const;

export type SourceFormat = 'hwp' | 'hwpx' | 'hml' | 'unknown';
export type SaveFormat = 'hwp' | 'hwpx';
export type NativePlatform = 'ios' | 'android' | 'web';

/** 저장 직전 upstream content-loss 보고서의 요약. 네이티브는 count > 0 이면 확인을 받는다. */
export interface ContentLossSummary {
  count: number;
  /** upstream `buildContentLossNotice()` 의 사용자용 문장. 손실이 없으면 null. */
  notice: string | null;
}

/** 웹이 네이티브에 요청하는 메서드와 그 입출력. */
export interface BridgeRequests {
  /** 플러그인 활성화 직후 1회. 네이티브는 이 응답 뒤에만 event 를 보낸다. */
  'app.ready': {
    params: { protocol: number; studioVersion: string; webVersion: string };
    result: { platform: NativePlatform; appVersion: string };
  };
  /**
   * 내보낸 문서 바이트를 저장한다.
   * mode=save 이고 원본에 덮어쓸 수 없으면 네이티브가 다른 이름으로 저장으로 전환한다.
   */
  'document.save': {
    params: {
      mode: 'save' | 'saveAs';
      format: SaveFormat;
      fileName: string;
      /** base64 로 인코딩한 문서 바이트 */
      data: string;
      contentLoss: ContentLossSummary;
      /** 암호 문서를 평문으로 저장하게 되는 경우 true. 네이티브가 경고한다. */
      dropsPassword: boolean;
    };
    result: { saved: boolean; fileName?: string; canSaveInPlace?: boolean };
  };
  /** 내보낸 문서를 OS 공유 시트로 보낸다(카카오톡, 메일, 파일 앱 등). */
  'document.share': {
    params: { format: SaveFormat; fileName: string; data: string; contentLoss: ContentLossSummary };
    result: { completed: boolean };
  };
  /** 웹이 인쇄용 DOM(#yeollin-print-root)을 준비한 뒤 호출한다. 네이티브는 WebView 인쇄 포매터로 출력한다. */
  'document.print': {
    params: { jobName: string; pageCount: number; pageWidthMm: number; pageHeightMm: number };
    result: { completed: boolean };
  };
  /** 인쇄용 DOM 을 PDF 로 만든다. iOS 는 PDF 파일 공유, Android 는 인쇄 대화상자의 PDF 저장. */
  'document.exportPdf': {
    params: { fileName: string; pageCount: number; pageWidthMm: number; pageHeightMm: number };
    result: { completed: boolean };
  };
  /**
   * 그림 넣기: 네이티브 선택기(사진 보관함·카메라·파일)로 이미지 하나를 받는다.
   * 네이티브는 rhwp 가 읽는 형식(PNG, JPEG, GIF, BMP, WebP)으로 넘긴다. HEIC 등은 JPEG 로 바꾼다.
   */
  'media.pickImage': {
    params: { purpose: 'insert' };
    result: { name: string; mimeType: SupportedImageMime; data: string };
  };
}

export type SupportedImageMime = 'image/png' | 'image/jpeg' | 'image/gif' | 'image/bmp' | 'image/webp';

/** 웹 → 네이티브 단방향 알림. */
export interface BridgeNotifications {
  'document.stateChanged': {
    dirty: boolean;
    hasDocument: boolean;
    pageCount: number;
    fileName: string;
    sourceFormat: SourceFormat;
  };
  /**
   * 열린 문서 첫 쪽의 작은 그림(base64 JPEG). 문서를 연 뒤와 저장한 뒤에 보낸다.
   * 네이티브는 파일이 있는 문서일 때 보관해 두고, 미리보기 그림이 없는 문서의 썸네일로 쓴다.
   */
  'document.thumbnail': { mimeType: 'image/jpeg'; data: string };
  'app.log': { level: 'debug' | 'info' | 'warn' | 'error'; message: string };
}

/** 네이티브가 웹 메뉴·툴바 대신 실행을 요청할 수 있는 명령. */
export type NativeCommandId =
  | 'save'
  | 'saveAs'
  | 'saveAsHwp'
  | 'saveAsHwpx'
  | 'share'
  | 'print'
  | 'exportPdf';

/** 네이티브 → 웹 이벤트. */
export interface BridgeEvents {
  /** 앱 실행 뒤 문서 정보. 문서 바이트 자체는 `?url=` 로 upstream 이 직접 읽는다. */
  'document.opened': { fileName: string; canSaveInPlace: boolean };
  /** 새 문서 화면으로 진입했다. */
  'document.new': Record<string, never>;
  'command': { id: NativeCommandId };
}

export type RequestMethod = keyof BridgeRequests;
export type NotifyMethod = keyof BridgeNotifications;
export type EventName = keyof BridgeEvents;

export interface RequestEnvelope<M extends RequestMethod = RequestMethod> {
  v: typeof BRIDGE_PROTOCOL_VERSION;
  kind: 'request';
  id: number;
  method: M;
  params: BridgeRequests[M]['params'];
}

export interface NotifyEnvelope<M extends NotifyMethod = NotifyMethod> {
  v: typeof BRIDGE_PROTOCOL_VERSION;
  kind: 'notify';
  method: M;
  params: BridgeNotifications[M];
}

export interface BridgeErrorBody {
  /** 사용자가 취소했으면 `cancelled`. 그 밖의 값은 네이티브 구현이 정한다. */
  code: string;
  message: string;
}

export type ResponseEnvelope =
  | { v: typeof BRIDGE_PROTOCOL_VERSION; kind: 'response'; id: number; ok: true; result: unknown }
  | { v: typeof BRIDGE_PROTOCOL_VERSION; kind: 'response'; id: number; ok: false; error: BridgeErrorBody };

export interface EventEnvelope<E extends EventName = EventName> {
  v: typeof BRIDGE_PROTOCOL_VERSION;
  kind: 'event';
  event: E;
  payload: BridgeEvents[E];
}

export type InboundEnvelope = ResponseEnvelope | EventEnvelope;
export type OutboundEnvelope = RequestEnvelope | NotifyEnvelope;

export function isInboundEnvelope(value: unknown): value is InboundEnvelope {
  if (typeof value !== 'object' || value === null) return false;
  const record = value as Record<string, unknown>;
  if (record.v !== BRIDGE_PROTOCOL_VERSION) return false;
  if (record.kind === 'response') {
    return Number.isSafeInteger(record.id) && typeof record.ok === 'boolean';
  }
  if (record.kind === 'event') {
    return typeof record.event === 'string';
  }
  return false;
}
