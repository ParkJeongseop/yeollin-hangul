#!/usr/bin/env node
// 앱 안의 "오픈소스 라이선스" 화면이 보여 주는 고지문(licenses.txt)을 만든다.
// 원문은 저장소에 복사해 두지 않고 upstream submodule, WASM 패키지 고지, node_modules 에서 읽어 합친다.
// 사용: pnpm run build (자동 실행) 또는 node scripts/build-licenses.mjs
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const upstream = join(root, 'third_party/rhwp');
const fonts = join(upstream, 'assets/fonts');
const notices = join(root, 'apps/web/vendor/rhwp-core/notices');
const targets = [
  join(root, 'apps/ios/YeollinHangul/Resources/licenses.txt'),
  join(root, 'apps/android/app/src/main/assets/licenses.txt'),
];

const read = (path) => readFileSync(path, 'utf8').replace(/\r\n/g, '\n').trim();
/** 웹 패키지에 설치된 의존성의 파일. `exports` 가 package.json 을 막는 패키지가 있어 경로로 직접 읽는다. */
const packageFile = (name, file) => join(root, 'apps/web/node_modules', name, file);
const rule = '='.repeat(36);
const section = (title, body) => `${rule}\n${title}\n${rule}\n\n${body}\n`;

/** Android 앱에 묶이는 라이브러리. 모두 Apache License 2.0 이며 전문은 주소로 안내한다. */
const ANDROID_LIBRARIES = [
  'AndroidX Core KTX, AppCompat, Activity, Lifecycle, WebKit, RecyclerView — The Android Open Source Project',
  'Kotlin Standard Library, kotlinx.coroutines — JetBrains s.r.o. and Kotlin Programming Language contributors',
];

const fontLicenseDir = join(fonts, 'licenses');
const fontLicenseTexts = readdirSync(fontLicenseDir)
  .filter((name) => name.endsWith('.txt'))
  .sort()
  .map((name) => section(`글꼴 라이선스 원문: ${name}`, read(join(fontLicenseDir, name))));
/** PDF 로만 배포되는 글꼴 라이선스는 본문에 싣지 못하므로 위치를 적는다. */
const fontLicensePdfs = readdirSync(fontLicenseDir).filter((name) => name.endsWith('.pdf')).sort();

const parts = [
  section(
    '열린한글 (Yeollin Hangul)',
    `${read(join(root, 'LICENSE'))}\n\n열린한글은 아래 오픈소스 소프트웨어와 글꼴을 포함합니다.`,
  ),
  section('rhwp — HWP/HWPX 문서 엔진과 편집기 (https://github.com/edwardkim/rhwp)', read(join(upstream, 'LICENSE'))),
  section('rhwp 가 사용하는 서드파티 소프트웨어', read(join(notices, 'THIRD_PARTY_LICENSES.md'))),
  section('번들 글꼴', read(join(fonts, 'FONTS.md'))),
  section(
    'PDF 로 배포되는 글꼴 라이선스',
    `다음 글꼴의 라이선스 원문은 PDF 문서입니다. rhwp 저장소의 assets/fonts/licenses 에서 볼 수 있습니다.\n\n${fontLicensePdfs.map((name) => `- ${name}`).join('\n')}`,
  ),
  ...fontLicenseTexts,
  section('CanvasKit (Skia) — canvaskit-wasm', read(packageFile('canvaskit-wasm', 'LICENSE'))),
  section('@noble/hashes', read(packageFile('@noble/hashes', 'LICENSE'))),
  section(
    'Android 라이브러리 (Android 앱에만 포함)',
    `${ANDROID_LIBRARIES.map((line) => `- ${line}`).join('\n')}\n\nLicensed under the Apache License, Version 2.0.\nhttps://www.apache.org/licenses/LICENSE-2.0`,
  ),
];

const text = `${parts.join('\n')}`;
for (const target of targets) {
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, text);
  console.log(`licenses ${(text.length / 1024).toFixed(0)}KB -> ${relative(root, target)}`);
}
if (!existsSync(targets[0])) process.exit(1);
