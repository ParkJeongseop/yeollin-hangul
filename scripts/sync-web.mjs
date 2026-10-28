#!/usr/bin/env node
// apps/web/dist 를 iOS 앱 번들 자원과 Android assets 로 복사한다.
// 사용: pnpm run build (웹 빌드 후 자동 실행) 또는 node scripts/sync-web.mjs
import { cpSync, existsSync, mkdirSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const dist = join(root, 'apps/web/dist');
const targets = [
  join(root, 'apps/ios/YeollinHangul/Resources/web'),
  join(root, 'apps/android/app/src/main/assets/web'),
];
/** 개발용 테스트 파일은 앱에 넣지 않는다. */
const excluded = new Set(['__test']);

if (!existsSync(join(dist, 'index.html'))) {
  console.error('apps/web/dist/index.html 이 없습니다. 먼저 `pnpm run build:web` 을 실행하세요.');
  process.exit(1);
}

function listFiles(dir, base = dir) {
  return readdirSync(dir).flatMap((name) => {
    if (excluded.has(name) && dir === base) return [];
    const path = join(dir, name);
    return statSync(path).isDirectory() ? listFiles(path, base) : [relative(base, path)];
  });
}

const files = listFiles(dist).sort();
const manifest = {
  generatedAt: new Date().toISOString(),
  files: files.map((file) => ({
    path: file,
    sha256: createHash('sha256').update(readFileSync(join(dist, file))).digest('hex'),
  })),
};

for (const target of targets) {
  rmSync(target, { recursive: true, force: true });
  mkdirSync(target, { recursive: true });
  for (const name of readdirSync(dist)) {
    if (excluded.has(name)) continue;
    cpSync(join(dist, name), join(target, name), { recursive: true, dereference: true });
  }
  writeFileSync(join(target, 'web-manifest.json'), `${JSON.stringify(manifest, null, 2)}\n`);
  writeFileSync(join(target, '.gitkeep'), '');
  console.log(`synced ${files.length} files -> ${relative(root, target)}`);
}
