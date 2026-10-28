import {
  BRIDGE_PROTOCOL_VERSION,
  isInboundEnvelope,
  type BridgeErrorBody,
  type BridgeEvents,
  type BridgeNotifications,
  type BridgeRequests,
  type EventEnvelope,
  type EventName,
  type NativePlatform,
  type NotifyMethod,
  type OutboundEnvelope,
  type RequestMethod,
} from './protocol';
import { handleWebFallbackRequest } from './web-fallback';

/** iOS `WKScriptMessageHandler` 이름. Swift 쪽 `BridgeProtocol.iosHandlerName` 과 같아야 한다. */
export const IOS_HANDLER_NAME = 'yeollin';
/** Android `WebViewCompat.addWebMessageListener` 의 JS 객체 이름. Kotlin 쪽과 같아야 한다. */
export const ANDROID_OBJECT_NAME = 'yeollinNative';

interface AndroidWebMessagePort {
  postMessage(message: string): void;
  onmessage: ((event: { data: unknown }) => void) | null;
}

interface YeollinWindow extends Window {
  webkit?: { messageHandlers?: Record<string, { postMessage(message: unknown): void } | undefined> };
  yeollinNative?: AndroidWebMessagePort;
  __yeollinBridge?: NativeBridge;
}

export class BridgeRequestError extends Error {
  readonly code: string;

  constructor(body: BridgeErrorBody) {
    super(body.message);
    this.name = 'BridgeRequestError';
    this.code = body.code;
  }

  get cancelled(): boolean {
    return this.code === 'cancelled';
  }
}

interface Sink {
  platform: NativePlatform;
  post(json: string): void;
}

interface Pending {
  resolve(value: unknown): void;
  reject(error: Error): void;
  timer?: ReturnType<typeof setTimeout>;
}

type AnyListener = (payload: never) => void;

export class NativeBridge {
  private nextId = 1;
  private readonly pending = new Map<number, Pending>();
  private readonly listeners = new Map<EventName, Set<AnyListener>>();
  /** 구독자가 붙기 전에 도착한 이벤트. 첫 구독자가 붙을 때 순서대로 흘려보낸다. */
  private readonly queued: EventEnvelope[] = [];

  constructor(private readonly sink: Sink | null) {}

  get platform(): NativePlatform {
    return this.sink?.platform ?? 'web';
  }

  get isNative(): boolean {
    return this.sink !== null;
  }

  request<M extends RequestMethod>(
    method: M,
    params: BridgeRequests[M]['params'],
    options: { timeoutMs?: number } = {},
  ): Promise<BridgeRequests[M]['result']> {
    if (!this.sink) {
      return handleWebFallbackRequest(method, params);
    }
    const id = this.nextId++;
    const envelope: OutboundEnvelope = { v: BRIDGE_PROTOCOL_VERSION, kind: 'request', id, method, params };
    return new Promise((resolve, reject) => {
      const entry: Pending = { resolve: resolve as (value: unknown) => void, reject };
      if (options.timeoutMs) {
        entry.timer = setTimeout(() => {
          this.pending.delete(id);
          reject(new BridgeRequestError({ code: 'timeout', message: `${method} 응답 시간이 초과되었습니다.` }));
        }, options.timeoutMs);
      }
      this.pending.set(id, entry);
      try {
        this.sink!.post(JSON.stringify(envelope));
      } catch (error) {
        this.pending.delete(id);
        if (entry.timer) clearTimeout(entry.timer);
        reject(error instanceof Error ? error : new Error(String(error)));
      }
    });
  }

  notify<M extends NotifyMethod>(method: M, params: BridgeNotifications[M]): void {
    if (!this.sink) return;
    const envelope: OutboundEnvelope = { v: BRIDGE_PROTOCOL_VERSION, kind: 'notify', method, params };
    try {
      this.sink.post(JSON.stringify(envelope));
    } catch (error) {
      console.warn('[yeollin] notify 실패', method, error);
    }
  }

  on<E extends EventName>(event: E, listener: (payload: BridgeEvents[E]) => void): () => void {
    let set = this.listeners.get(event);
    if (!set) {
      set = new Set();
      this.listeners.set(event, set);
    }
    set.add(listener as AnyListener);
    this.flushQueued(event);
    return () => {
      set?.delete(listener as AnyListener);
    };
  }

  /** 네이티브가 호출하는 진입점. JSON 문자열과 객체를 모두 받는다. */
  receive(raw: unknown): void {
    let message: unknown = raw;
    if (typeof raw === 'string') {
      try {
        message = JSON.parse(raw);
      } catch {
        console.warn('[yeollin] JSON 이 아닌 브리지 메시지를 무시합니다.');
        return;
      }
    }
    if (!isInboundEnvelope(message)) {
      console.warn('[yeollin] 알 수 없는 브리지 메시지를 무시합니다.', message);
      return;
    }
    if (message.kind === 'response') {
      const entry = this.pending.get(message.id);
      if (!entry) return;
      this.pending.delete(message.id);
      if (entry.timer) clearTimeout(entry.timer);
      if (message.ok) entry.resolve(message.result);
      else entry.reject(new BridgeRequestError(message.error));
      return;
    }
    this.dispatchEvent(message);
  }

  private dispatchEvent(envelope: EventEnvelope): void {
    const set = this.listeners.get(envelope.event);
    if (!set || set.size === 0) {
      this.queued.push(envelope);
      return;
    }
    for (const listener of [...set]) {
      try {
        (listener as (payload: unknown) => void)(envelope.payload);
      } catch (error) {
        console.error('[yeollin] 이벤트 처리 실패', envelope.event, error);
      }
    }
  }

  private flushQueued(event: EventName): void {
    const ready = this.queued.filter((item) => item.event === event);
    if (ready.length === 0) return;
    for (const item of ready) this.queued.splice(this.queued.indexOf(item), 1);
    for (const item of ready) this.dispatchEvent(item);
  }
}

function detectSink(win: YeollinWindow): Sink | null {
  const iosHandler = win.webkit?.messageHandlers?.[IOS_HANDLER_NAME];
  if (iosHandler) {
    return { platform: 'ios', post: (json) => iosHandler.postMessage(json) };
  }
  const androidPort = win.yeollinNative;
  if (androidPort && typeof androidPort.postMessage === 'function') {
    return { platform: 'android', post: (json) => androidPort.postMessage(json) };
  }
  return null;
}

/**
 * 브리지 싱글턴을 설치한다. 가능한 한 일찍(문서 파싱 직후) 불러야 네이티브가 보내는 이벤트를 놓치지 않는다.
 * iOS 는 `window.__yeollinBridge.receive(json)` 을 evaluateJavaScript 로 부르고,
 * Android 는 WebMessageListener 의 reply 로 `yeollinNative.onmessage` 에 전달한다.
 */
export function installBridge(win: Window = window): NativeBridge {
  const target = win as YeollinWindow;
  if (target.__yeollinBridge) return target.__yeollinBridge;
  const bridge = new NativeBridge(detectSink(target));
  target.__yeollinBridge = bridge;
  if (target.yeollinNative) {
    target.yeollinNative.onmessage = (event) => bridge.receive(event.data);
  }
  return bridge;
}
