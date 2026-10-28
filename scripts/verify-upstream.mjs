#!/usr/bin/env node
// upstream 경계 검증: submodule 커밋, WASM 산출물 해시, 플러그인 슬롯이 기준선과 맞는지 확인한다.
// upstream 을 올린 뒤(`git -C third_party/rhwp checkout vX.Y.Z`) 반드시 실행한다.
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');

export function verifyUpstream(repoRoot = root) {
  const problems = [];
  const baseline = JSON.parse(readFileSync(join(repoRoot, 'config/rhwp-upstream.json'), 'utf8'));
  const submodule = join(repoRoot, baseline.submodule);

  const head = execFileSync('git', ['-C', submodule, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  if (head !== baseline.commit) {
    problems.push(`submodule HEAD ${head} 가 기준선 ${baseline.commit}(${baseline.tag}) 와 다릅니다.`);
  }

  const provenance = JSON.parse(readFileSync(join(repoRoot, baseline.wasm.provenance), 'utf8'));
  if (provenance.commit !== baseline.commit) {
    problems.push(`WASM PROVENANCE 커밋 ${provenance.commit} 가 기준선과 다릅니다.`);
  }
  for (const [file, meta] of Object.entries(provenance.artifacts)) {
    const bytes = readFileSync(join(repoRoot, baseline.wasm.package, file));
    const sha = createHash('sha256').update(bytes).digest('hex');
    if (sha !== meta.sha256) problems.push(`WASM 산출물 ${file} 의 해시가 PROVENANCE 와 다릅니다.`);
  }

  const mainTs = readFileSync(join(submodule, baseline.pluginSeam.upstreamFile), 'utf8');
  for (const pattern of baseline.pluginSeam.upstreamPatterns) {
    if (!mainTs.includes(pattern)) {
      problems.push(`upstream ${baseline.pluginSeam.upstreamFile} 에서 플러그인 슬롯 표식 "${pattern}" 을 찾지 못했습니다. docs/UPSTREAM.md 의 슬롯 절을 다시 검토하세요.`);
    }
  }
  return problems;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const problems = verifyUpstream();
  if (problems.length > 0) {
    for (const problem of problems) console.error(`✗ ${problem}`);
    process.exit(1);
  }
  console.log('✓ upstream 기준선, WASM 해시, 플러그인 슬롯이 모두 일치합니다.');
}
