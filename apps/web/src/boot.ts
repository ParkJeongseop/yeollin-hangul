/**
 * 열린한글 부트스트랩. upstream `src/main.ts` 다음에 실행되도록 index.html 에 주입된다.
 *
 * 1. 브리지를 먼저 설치해 네이티브 이벤트를 놓치지 않는다.
 * 2. upstream 이 `window.rhwpStudio.plugins` 를 만들면 플러그인 슬롯을 로드한다.
 */
import { installBridge } from './bridge/transport';
import { STUDIO_PLUGIN_SLOT_ID } from './plugin';

interface PluginRegistry {
  load(id: string): Promise<{ id: string; methods: string[] }>;
}

const bridge = installBridge();

// 웹 오류를 네이티브 로그(iOS os_log, Android logcat)로 넘긴다. WebView 검사기 없이도 원인을 볼 수 있다.
window.addEventListener('error', (event) => {
  const where = event.filename ? ` (${event.filename}:${event.lineno}:${event.colno})` : '';
  bridge.notify('app.log', { level: 'error', message: `${event.message}${where}` });
});
window.addEventListener('unhandledrejection', (event) => {
  const reason = event.reason instanceof Error ? event.reason.stack ?? event.reason.message : String(event.reason);
  bridge.notify('app.log', { level: 'error', message: `unhandled rejection: ${reason}` });
});

async function waitForPluginRegistry(timeoutMs = 30_000): Promise<PluginRegistry> {
  const started = Date.now();
  for (;;) {
    const registry = (window as unknown as { rhwpStudio?: { plugins?: PluginRegistry } }).rhwpStudio?.plugins;
    if (registry) return registry;
    if (Date.now() - started > timeoutMs) throw new Error('rhwp-studio 플러그인 레지스트리를 찾지 못했습니다.');
    await new Promise((resolve) => setTimeout(resolve, 16));
  }
}

void (async () => {
  try {
    const registry = await waitForPluginRegistry();
    await registry.load(STUDIO_PLUGIN_SLOT_ID);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error('[yeollin] 부트스트랩 실패', error);
    bridge.notify('app.log', { level: 'error', message: `boot: ${message}` });
  }
})();
