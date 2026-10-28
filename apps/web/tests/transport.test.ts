import { describe, expect, it, vi } from 'vitest';
import { BridgeRequestError, NativeBridge } from '../src/bridge/transport';

function createBridge() {
  const posted: Array<Record<string, unknown>> = [];
  const bridge = new NativeBridge({ platform: 'android', post: (json) => posted.push(JSON.parse(json)) });
  return { bridge, posted };
}

describe('NativeBridge', () => {
  it('요청에 id 를 붙이고 같은 id 의 응답으로 끝낸다', async () => {
    const { bridge, posted } = createBridge();
    const pending = bridge.request('app.ready', { protocol: 1, studioVersion: 'x', webVersion: 'y' });
    expect(posted[0]).toMatchObject({ v: 1, kind: 'request', method: 'app.ready' });
    bridge.receive(JSON.stringify({ v: 1, kind: 'response', id: posted[0].id, ok: true, result: { platform: 'android', appVersion: '1' } }));
    await expect(pending).resolves.toEqual({ platform: 'android', appVersion: '1' });
  });

  it('오류 응답은 code 를 가진 예외가 된다', async () => {
    const { bridge, posted } = createBridge();
    const pending = bridge.request('document.print', { jobName: 'a', pageCount: 1, pageWidthMm: 210, pageHeightMm: 297 });
    bridge.receive({ v: 1, kind: 'response', id: posted[0].id, ok: false, error: { code: 'cancelled', message: '취소' } });
    const error = await pending.catch((e: unknown) => e);
    expect(error).toBeInstanceOf(BridgeRequestError);
    expect((error as BridgeRequestError).cancelled).toBe(true);
  });

  it('구독 전에 온 이벤트는 쌓아 두었다가 첫 구독자에게 준다', () => {
    const { bridge } = createBridge();
    bridge.receive({ v: 1, kind: 'event', event: 'document.opened', payload: { fileName: 'a.hwp', canSaveInPlace: true } });
    const listener = vi.fn();
    bridge.on('document.opened', listener);
    expect(listener).toHaveBeenCalledWith({ fileName: 'a.hwp', canSaveInPlace: true });
  });

  it('버전이 다르거나 깨진 메시지는 무시한다', () => {
    const { bridge } = createBridge();
    const listener = vi.fn();
    bridge.on('command', listener);
    bridge.receive('not json');
    bridge.receive({ v: 2, kind: 'event', event: 'command', payload: { id: 'save' } });
    expect(listener).not.toHaveBeenCalled();
  });

  it('notify 는 응답을 기다리지 않는다', () => {
    const { bridge, posted } = createBridge();
    bridge.notify('app.log', { level: 'info', message: 'hi' });
    expect(posted[0]).toEqual({ v: 1, kind: 'notify', method: 'app.log', params: { level: 'info', message: 'hi' } });
  });
});
