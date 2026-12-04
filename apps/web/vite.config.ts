/**
 * 열린한글 웹 번들 빌드.
 *
 * upstream `third_party/rhwp/rhwp-studio` 를 root 로 그대로 빌드하고, 아래 두 가지만 덧붙인다.
 *  1. `@rhwp/hwpctrl/studio-plugin` 별칭을 열린한글 플러그인으로 돌린다 (upstream 소스 무수정).
 *  2. index.html 끝에 열린한글 부트스트랩 스크립트를 주입한다.
 * upstream 의 PWA(service worker) 플러그인은 앱 셸에 맞지 않아 쓰지 않는다.
 */
import { defineConfig, type Plugin } from 'vite';
import { existsSync, readFileSync, realpathSync, rmSync } from 'node:fs';
import { resolve } from 'node:path';

const here = import.meta.dirname;
const upstreamStudio = resolve(here, '../../third_party/rhwp/rhwp-studio');
const vendorDir = resolve(here, 'vendor/rhwp-core');
const wasmPackage = JSON.parse(readFileSync(resolve(vendorDir, 'package.json'), 'utf8')) as { version: string };
const webPackage = JSON.parse(readFileSync(resolve(here, 'package.json'), 'utf8')) as { version: string };
const nodeModules = resolve(here, 'node_modules');
const BOOT_ENTRY = '/@yeollin/boot.ts';
/** upstream public/ 에서 복사되지만 앱에는 필요 없는 개발·데모용 파일. */
const PRUNED_PUBLIC_PATHS = ['samples', 'rhwp.js', 'rhwp.d.ts', 'rhwp_bg.wasm.d.ts'];

function injectYeollinBoot(): Plugin {
  return {
    name: 'yeollin-boot',
    transformIndexHtml: {
      order: 'pre',
      handler(html) {
        return {
          html,
          tags: [{ tag: 'script', attrs: { type: 'module', src: BOOT_ENTRY }, injectTo: 'body' }],
        };
      },
    },
  };
}

function pruneUpstreamPublic(outDir: string): Plugin {
  return {
    name: 'yeollin-prune-upstream-public',
    apply: 'build',
    closeBundle() {
      for (const path of PRUNED_PUBLIC_PATHS) {
        const target = resolve(outDir, path);
        if (existsSync(target)) rmSync(target, { recursive: true, force: true });
      }
    },
  };
}

const outDir = resolve(here, 'dist');

export default defineConfig({
  root: upstreamStudio,
  base: './',
  plugins: [injectYeollinBoot(), pruneUpstreamPublic(outDir)],
  define: {
    __APP_VERSION__: JSON.stringify(wasmPackage.version),
    // 앱은 오프라인에서도 같아야 하므로 CDN 웹폰트를 쓰지 않고 번들 글꼴만 쓴다.
    __RHWP_DISABLE_EXTERNAL_WEBFONTS__: 'true',
    // 플러그인 슬롯(hwpctrl)을 살려 둔다. 내용물은 아래 별칭이 열린한글 플러그인으로 바꾼다.
    __RHWP_HWPCTRL__: 'true',
    // upstream AI 도우미 패널은 외부 API 를 부른다. 앱은 문서를 기기 밖으로 내보내지 않으므로 뺀다.
    __RHWP_AI__: 'false',
    __YEOLLIN_WEB_VERSION__: JSON.stringify(webPackage.version),
  },
  resolve: {
    alias: [
      { find: /^\/@yeollin\/(.*)$/, replacement: `${resolve(here, 'src')}/$1` },
      { find: '@rhwp/hwpctrl/studio-plugin', replacement: resolve(here, 'src/studio-plugin-slot.ts') },
      { find: '@wasm/rhwp.js', replacement: resolve(vendorDir, 'rhwp.js') },
      // upstream PDF 가져오기 워커(rhwp-shared/pdf/import-worker.js)는 저장소 루트의 wasm-pack 출력 `pkg/` 를 상대 경로로 읽는다.
      { find: /^\.\.\/\.\.\/pkg\/(.*)$/, replacement: `${vendorDir}/$1` },
      { find: '@wasm', replacement: vendorDir },
      { find: '@yeollin', replacement: resolve(here, 'src') },
      { find: '@', replacement: resolve(upstreamStudio, 'src') },
      // upstream 소스는 저장소 바깥 경로라 bare import 가 이 패키지의 node_modules 를 찾지 못한다.
      { find: /^@noble\/hashes\/(.*)$/, replacement: `${nodeModules}/@noble/hashes/$1` },
      { find: /^canvaskit-wasm$/, replacement: resolve(nodeModules, 'canvaskit-wasm/bin/canvaskit.js') },
      { find: /^canvaskit-wasm\/(.*)$/, replacement: `${nodeModules}/canvaskit-wasm/$1` },
    ],
  },
  build: {
    outDir,
    emptyOutDir: true,
    target: 'es2022',
    sourcemap: false,
    chunkSizeWarningLimit: 4096,
  },
  server: {
    host: '127.0.0.1',
    port: 7710,
    fs: {
      allow: [here, upstreamStudio, realpathSync(resolve(upstreamStudio, 'public/fonts'))],
    },
  },
});
