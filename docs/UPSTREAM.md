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
- embed 모드(또는 `?url=` 열기)에서 "로컬 글꼴 감지" 확인창을 끄는 옵션. 지금은 `rhwpStudio.loadFile` 의 `suppressDialogs` 에만 있어
  `apps/web/src/font-prompt.ts` 가 창이 뜨는 순간 "대체 글꼴로 보기"를 대신 누른다. 창의 클래스(`modal-overlay`, `dialog-title`,
  `dialog-footer .dialog-btn`)와 제목 문구 키에 기대므로 upstream 을 올릴 때 `tests/font-prompt.test.ts` 가 깨지는지 본다.
- 터치 기기에서 메뉴·도구 상자를 한 번 탭으로 쓰는 처리. 지금은 `apps/web/src/touch-menu.ts` 가 탭을 마우스 순서로 바꿔 보낸다.
- 호스트 글꼴을 인쇄용 SVG 에서도 실제 이름으로 쓰게 하는 처리. 사용자 글꼴은 `window.rhwpStudio.fonts.setProvider` 로 올리는데
  (`apps/web/src/user-fonts.ts`), 인쇄 경로는 CSS 글꼴 이름으로 찾아서 `@/core/sfnt-face.ts` 의 `normalizeFontFaceData` 로
  면을 뽑아 한 번 더 등록한다. upstream 을 올릴 때 이 두 곳(`fonts.setProvider` 의 계약, `normalizeFontFaceData`)이 그대로인지 본다.

## WASM

`apps/web/vendor/rhwp-core` 는 upstream 이 npm 에 게시한 `@rhwp/core` 의 같은 버전 패키지에서 가져온다.
패키지의 `gitHead` 가 submodule 태그 커밋과 같은지 확인하고, 파일 해시를 `PROVENANCE.json` 에 적어 대조한다.

```sh
npm view @rhwp/core@X.Y.Z gitHead        # submodule 의 태그 커밋과 같아야 한다
npm pack @rhwp/core@X.Y.Z                # rhwp_bg.wasm, rhwp.js, *.d.ts, LICENSE, package.json, notices/ 를 vendor 로 복사
```

직접 만들 때는 upstream 전체 소스가 필요하다(아래 "좁힌 체크아웃"을 풀어야 한다).

```sh
rustup target add wasm32-unknown-unknown
cargo install wasm-pack --version 0.14.0 --locked
(cd third_party/rhwp && wasm-pack build --target web --release --out-dir ../../apps/web/vendor/rhwp-core)
```

## 빌드가 읽는 upstream 경로

웹 번들은 upstream 에서 아래만 읽는다. upstream 을 올렸을 때 빌드가 새 경로를 못 찾으면 이 목록이 늘어난 것이다.

| 경로 | 쓰는 곳 |
| --- | --- |
| `rhwp-studio/` | 편집기 본체 (Vite root) |
| `rhwp-shared/` | 편집기가 상대 경로로 가져오는 PDF 가져오기·서식 동작 모듈 |
| `assets/` | 글꼴(`rhwp-studio/public/fonts` 가 가리킨다)과 글꼴 메트릭 |
| `src/renderer/square_gradient.sksl` | CanvasKit 렌더러 셰이더 |
| `samples/biz_plan.hwp`, `samples/표-텍스트.hwpx` | iOS UI 테스트 문서 |

`rhwp-shared/pdf/import-worker.js` 는 저장소 루트의 `pkg/rhwp.js` 를 상대 경로로 읽으므로 `vite.config.ts` 의 별칭이 vendor 로 돌린다.
upstream 의 AI 도우미 패널(`__RHWP_AI__`)은 외부 API 를 부르므로 빌드에서 끈다.

### 좁힌 체크아웃 (디스크가 작을 때)

upstream 저장소는 샘플·기준 PDF·작업 문서가 커서 전체 이력이 5GB 를 넘고, 태그 하나만 얕게 받아도 4GB 넘게 내려온다.
파일 내용 없이 목록만 받은 뒤 위 경로만 풀면 수십 MB 로 끝난다. 이 설정은 로컬에만 남고 커밋되는 것은 submodule 커밋뿐이다.

```sh
cd third_party/rhwp
git config remote.origin.promisor true
git config remote.origin.partialclonefilter blob:none
git sparse-checkout init --no-cone
git sparse-checkout set '/*' '!/*/' '/rhwp-studio/' '/rhwp-shared/' '/assets/' \
  '/src/renderer/square_gradient.sksl' '/samples/biz_plan.hwp' '/samples/표-텍스트.hwpx'
git fetch --filter=blob:none --depth 1 --no-tags origin tag vX.Y.Z
git checkout --detach vX.Y.Z
```

## 업데이트 절차

```sh
git -C third_party/rhwp fetch --tags origin        # 디스크가 작으면 위 "좁힌 체크아웃"의 fetch 를 쓴다
git -C third_party/rhwp checkout vX.Y.Z
# WASM 교체(위 절차) 후 PROVENANCE.json 과 config/rhwp-upstream.json 의 version/tag/commit 갱신
pnpm run verify:upstream
pnpm run typecheck
pnpm test
pnpm run build
```

그 뒤 iOS UI 테스트와 Android 빌드를 다시 돌리고, 문서 열기·저장·인쇄를 실제 기기에서 확인한다.
