# upstream 경계

열린한글은 [edwardkim/rhwp](https://github.com/edwardkim/rhwp) 를 읽기 전용 upstream 으로 쓴다.
rhwp ROADMAP 이 iOS·Android 앱을 다운스트림 영역으로 두므로, 제품 코드는 이 저장소에만 둔다.

- submodule: `third_party/rhwp`
- 기준선(SSOT): `config/rhwp-upstream.json` (태그, 커밋, WASM 출처, 플러그인 슬롯 표식)
- 검증: `pnpm run verify:upstream`

## 원칙

1. `third_party/rhwp` 아래 파일은 고치지 않는다. 빌드에서 upstream 소스를 바꾸는 변환(transform)도 쓰지 않는다.
2. upstream 공개 접점만 쓴다: `?chrome=embed`, `?url=&filename=`, `window.rhwpStudio.notifySaved`,
   플러그인 API v1(`PluginHost`), 확장 명령(`ext:` + `CommandServices`).
3. upstream 에 범용 결함이나 부족한 공개 API 가 있으면 여기서 우회하지 말고 upstream 에 이슈·PR 로 제안한다.

## 플러그인 슬롯

upstream `rhwp-studio/src/main.ts` 의 플러그인 allowlist 는 프로덕션에서 `hwpctrl` 하나만 받는다.
이 id 는 Vite 별칭 `@rhwp/hwpctrl/studio-plugin` 을 동적 import 해서 해석된다.

열린한글 빌드(`apps/web/vite.config.ts`)는 이 별칭 하나를 `apps/web/src/studio-plugin-slot.ts` 로 돌려
열린한글 플러그인을 등록한다. 모바일 앱에는 hwpctl 호환 API 가 필요 없으므로 잃는 기능이 없다.
`apps/web/src/boot.ts` 가 `window.rhwpStudio.plugins.load('hwpctrl')` 로 활성화한다.

이 연결은 upstream 의 내부 구현에 기대므로 `config/rhwp-upstream.json` 의 `pluginSeam.upstreamPatterns` 로 고정하고,
`pnpm run verify:upstream` 이 upstream 갱신 때마다 표식을 확인한다. 표식이 사라지면 빌드는 되더라도 플러그인이
활성화되지 않으므로 반드시 원인을 확인한다.

### upstream 에 제안할 것

- 호스트 플러그인을 등록하는 공개 훅(예: `window.rhwpStudio.registerHostPlugin` 또는 빌드 옵션). 생기면 슬롯 별칭을 없앤다.
- 초기화 완료 신호(예: `window.rhwpStudio.ready()`). 지금은 새 문서를 만들 때 `InputHandler` 생성 여부로 판정한다
  (`apps/web/src/plugin.ts` 의 `createBlankDocumentWhenReady`).

## WASM

`apps/web/vendor/rhwp-core` 는 upstream 같은 태그에서 `wasm-pack build --target web --release` 로 만든 산출물이다.
현재 파일은 HOP(golbin/hop)가 같은 태그로 만든 빌드를 가져왔고, `PROVENANCE.json` 의 SHA-256 과 대조한다.
직접 다시 만들 때:

```sh
rustup target add wasm32-unknown-unknown
cargo install wasm-pack --version 0.14.0 --locked
(cd third_party/rhwp && wasm-pack build --target web --release --out-dir ../../apps/web/vendor/rhwp-core)
```

그 뒤 `PROVENANCE.json` 의 해시를 새 산출물로 갱신한다.

## 업데이트 절차

```sh
git -C third_party/rhwp fetch --tags origin
git -C third_party/rhwp checkout vX.Y.Z
# WASM 재생성(위 절차) 후 config/rhwp-upstream.json 의 version/tag/commit 갱신
pnpm run verify:upstream
pnpm test
pnpm run build
```

그 뒤 iOS UI 테스트와 Android 빌드를 다시 돌리고, 문서 열기·저장·인쇄를 실제 기기에서 확인한다.
