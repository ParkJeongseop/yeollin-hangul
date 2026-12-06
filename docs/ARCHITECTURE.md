# 아키텍처

열린한글은 세 층으로 나뉜다. 문서 엔진과 편집 화면은 upstream 을 그대로 쓰고, 이 저장소는 OS 와 잇는 얇은 층만 소유한다.

```text
┌────────────────────────── iOS (SwiftUI) / Android (Kotlin) ──────────────────────────┐
│ 홈·최근 문서 · 파일 앱/카카오톡에서 열기 · 저장 위치 선택 · 공유 · 인쇄/PDF · 사진 선택  │
│                         WKWebView / Android WebView                                   │
│ ┌──────────────────────────── 웹 번들 (apps/web) ───────────────────────────────────┐ │
│ │ upstream rhwp-studio (?chrome=embed)  +  열린한글 플러그인 (ext:yeollin-* 명령)      │ │
│ │ rhwp WASM 엔진 (파싱·조판·렌더링·HWP/HWPX 직렬화)                                    │ │
│ └────────────────────────────────────────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────────────────────────────┘
```

| 층 | 위치 | 소유 |
| --- | --- | --- |
| 문서 엔진, 편집 화면 | `third_party/rhwp` (submodule) | upstream, 수정하지 않음 |
| 웹 번들 | `apps/web` | 열린한글: 빌드 설정, 브리지, 플러그인 |
| iOS 셸 | `apps/ios` | 열린한글 |
| Android 셸 | `apps/android` | 열린한글 |

## 왜 이렇게 나눴나

- **엔진은 WebView 안 WASM 하나만 쓴다.** upstream studio 는 `WasmBridge` 를 같은 프로세스에서 직접 부르도록
  짜여 있다. 엔진을 네이티브 FFI 로 옮기면 편집 명령 전체를 브리지로 넘겨야 한다. 앱이 맡을 일은 OS 연결뿐이므로
  편집은 upstream 에 맡기고 브리지는 파일 바이트와 인쇄만 다룬다.
- **플랫폼별 순수 네이티브 셸.** 구현할 기능(문서 선택기, 제자리 열기, 인텐트 필터, 공유, 인쇄, 사진 선택)이
  모두 OS API 라 크로스플랫폼 프레임워크로 얻는 이득이 작다. 공유는 웹 번들과 브리지 계약으로 한다.
- **upstream 무수정.** `chrome=embed` 프로파일, `?url=` 로드, 플러그인 API, 확장 명령 같은 공개 접점만 쓴다.
  upstream 을 올릴 때 할 일은 submodule 포인터, WASM, 검증 스크립트 실행으로 줄어든다. 자세한 내용은 [UPSTREAM.md](UPSTREAM.md).

## 데이터 흐름

**열기**: 네이티브가 파일 바이트를 메모리에 읽고 일회용 토큰 URL(`/__document/<token>`)로 내어 준다.
upstream studio 가 `?url=` 로 그 바이트를 읽어 연다. 문서는 앱 밖으로 나가지 않는다.
Android 앱은 `INTERNET` 권한이 없다.

**저장**: 웹 플러그인이 upstream `exportHwpWithReport`/`exportHwpxWithReport` 로 바이트와 내용 손실 보고를 만들고,
base64 로 네이티브에 넘긴다. 네이티브가 원본 덮어쓰기 또는 위치 선택기를 결정한다([BRIDGE.md](BRIDGE.md#저장-규칙)).
저장이 끝나면 웹이 `rhwpStudio.notifySaved` 로 upstream 의 변경 상태를 정리한다.

**인쇄·PDF**: 웹이 upstream 인쇄와 같은 계약으로 쪽 SVG 를 만들어 `@media print` 전용 DOM 에 붙인다.
iOS 는 이 DOM 을 문서 쪽 크기 PDF 로 만든 뒤 인쇄하거나 공유하고, Android 는 WebView 인쇄 어댑터로 인쇄 대화상자에 넘긴다.

## 외부에서 열기

| 경로 | iOS | Android |
| --- | --- | --- |
| 파일 앱에서 탭 | `LSSupportsOpeningDocumentsInPlace` + `onOpenURL`, 원본에 제자리 저장 | `ACTION_VIEW` 인텐트, 쓰기 권한이 있으면 제자리 저장 |
| 카카오톡·메일의 "다른 앱으로 열기" | `Documents/Inbox` 사본을 `받은 문서` 폴더로 옮겨 연다 | `ACTION_VIEW`/`ACTION_SEND`, 읽기 전용이면 다른 이름으로 저장 |
| 앱 안에서 열기 | `fileImporter` | `ACTION_OPEN_DOCUMENT` + 영구 접근권 |

파일 형식은 확장자를 먼저 보고, 없거나 다르면 서명(OLE, ZIP, `<HWPML`)으로 판정한다.
메신저가 `application/octet-stream` 으로 넘긴 파일도 서명이 맞으면 연다.

## 썸네일

홈의 최근 문서 목록과 iOS 파일 앱 목록은 문서 첫 쪽 그림을 보여 준다. 한글이 저장할 때 문서에 넣어 둔 미리보기 그림
(HWP 는 OLE 스트림 `PrvImage`, HWPX 는 ZIP 항목 `Preview/PrvImage.*`)을 `EmbeddedThumbnail` 이 꺼내 쓰고 엔진은 띄우지 않는다.
같은 추출 코드가 iOS(`EmbeddedThumbnail.swift`)와 Android(`EmbeddedThumbnail.kt`)에 하나씩 있다.

그림이 없는 문서(다른 프로그램이 만든 파일 등)는 앱에서 한 번 열면 채워진다. 편집기가 문서를 연 뒤와 저장한 뒤에
첫 쪽을 작게 그려 `document.thumbnail` 알림으로 보내고(`apps/web/src/thumbnail.ts`), 네이티브가 캐시 폴더에 보관한다
(iOS `StoredThumbnails.swift`, Android `StoredThumbnails.kt`). 홈은 문서에 든 그림을 먼저 쓰고, 없거나 자리표시 그림이면(rhwp 는 HWPX 로 저장할 때 1x1 그림을 넣는다) 보관한 그림,
그것도 없으면(아직 열어 본 적 없거나 시스템이 캐시를 비운 경우) 기본 아이콘을 보여 준다.

- iOS 파일 앱: 썸네일 확장(`YeollinHangulThumbnail`)이 앱과 같은 코드를 쓴다.
- Android 파일 앱: 넣을 수 없다. Android 는 앱이 파일 형식별 썸네일을 시스템에 내어 주는 장치가 없고,
  삼성 내 파일도 썸네일을 만드는 형식(이미지·동영상·오디오·APK·PDF)이 앱 안에 고정돼 있다.
- iOS 파일 앱의 썸네일 확장은 보관한 그림을 쓰지 않는다(문서에 든 그림만 쓴다).
- 홈 목록: 목록형과 아이콘형을 더 보기 메뉴에서 바꾼다. 고른 방식은 기기에 저장한다
  (iOS `@AppStorage("home.layout")`, Android `home` 환경설정의 `layout.grid`).
- 홈 목록은 이름으로 검색하고, 최근 연 순서와 이름순으로 정렬한다. 정렬 방식도 기기에 저장한다
  (iOS `@AppStorage("home.sort")`, Android `home` 환경설정의 `sort.name`).

## 글꼴

문서에 쓰인 글꼴이 기기에 없으면 번들 글꼴로 바꿔 보여 준다. 사용자가 가진 글꼴 파일(TTF, OTF, TTC)을 홈의
"글꼴 관리"에서 넣으면 그 글꼴로 보이고 인쇄된다. 한컴 글꼴처럼 재배포할 수 없는 글꼴은 앱에 넣지 않고 이 길로만 쓴다.

- 보관: 앱 전용 폴더에 파일 그대로 둔다(iOS `Application Support/Fonts`, Android `filesDir/fonts`).
  가져올 때 서명(SFNT, `OTTO`, `true`, `ttcf`)과 크기(64MB 이하)만 확인한다. iOS `UserFonts.swift`, Android `UserFontStore.kt`.
- 전달: 브리지 메시지가 아니라 웹 자원 경로다. `/user-fonts/index.json` 이 목록(`{ fonts: [{ id, name, size, modified }] }`),
  `/user-fonts/<id>` 가 파일 바이트다.
- 화면: `apps/web/src/user-fonts.ts` 가 파일마다 이름 테이블을 읽어(`sfnt-names.ts`, 결과는 localStorage 에 캐시)
  upstream 의 호스트 글꼴 통로 `window.rhwpStudio.fonts.setProvider` 에 올린다. 한글·영문 이름을 모두 별칭으로 넣어
  문서가 어느 이름으로 가리켜도 찾는다. 글꼴 바이트는 upstream 이 필요한 면만 가져간다.
- 인쇄·PDF: 인쇄용 SVG 는 CSS 글꼴에서 이름을 찾으므로, 인쇄 직전에 SVG 에 이름이 나오는 글꼴만
  `document.fonts` 에 실제 이름으로 등록한다(`loadUserFontsForPrint`).
- 글꼴 목록은 편집기를 띄울 때 한 번 읽는다. 추가·삭제는 다음에 문서를 열 때 반영된다.

## 언어

한국어와 영어를 지원한다. 기기 언어가 한국어면 한국어, 그 밖에는 영어로 보인다.

| 층 | 문구가 있는 곳 |
| --- | --- |
| 편집기 본체 | upstream i18n (ko, en). upstream 은 기기 언어를 스스로 따르지 않으므로 네이티브 셸이 주소에 `?lang=ko|en` 을 붙인다 |
| 플러그인이 넣는 메뉴·알림 | `apps/web/src/messages.ts` (upstream 과 같은 로케일을 읽는다) |
| iOS 셸 | 코드의 한국어 문구가 키. `Resources/en.lproj/Localizable.strings`(영어)와 `ko.lproj/Localizable.strings`(키 그대로)에 같은 키를 둔다. 한국어 파일이 없으면 기본 언어인 영어로 넘어간다. 권한 문구는 `InfoPlist.strings` |
| Android 셸 | `res/values/strings.xml`(영어, 기본), `res/values-ko/strings.xml`(한국어) |

문구를 추가할 때는 위 네 곳 중 해당하는 곳에 두 언어를 함께 넣는다. iOS 에서 `String` 으로 넘기는 문구는
`String(localized:)` 로 감싸야 번역된다(SwiftUI 의 `Text("…")`, `Button("…")` 은 자동).

## 오픈소스 고지

홈 화면의 "오픈소스 라이선스"가 `licenses.txt` 를 보여 준다. `scripts/build-licenses.mjs` 가 upstream, WASM 패키지 고지,
번들 글꼴 라이선스, 웹·Android 라이브러리 고지를 합쳐 만들고 `pnpm run build` 에 포함된다. 의존성을 추가하면 이 스크립트에도 넣는다.

## 아직 없는 것

- iOS Quick Look 미리보기 확장. 파일을 누르면 앱이 바로 열리므로 두지 않았다.
- 모바일 터치 편집 UX(선택 핸들, 모바일 도구 모음). upstream studio 위에 웹 쪽 개선으로 얹는다.
  upstream 메뉴 막대와 도구 상자는 마우스 전제라 iOS 에서 두 번 눌러야 하는 곳이 있었고, `apps/web/src/touch-menu.ts` 가
  메뉴 제목·항목과 도구 상자·서식 도구 버튼의 탭을 한 번에 처리한다. 하위 메뉴(▸)를 펼치는 줄은 아직 브라우저 기본 동작에 맡긴다.
- 앱 크기 최적화. 웹 번들 약 67MB(rhwp v0.9.1 기준) 중 글꼴 30MB, rhwp WASM 28MB, CanvasKit WASM 7MB 다.
  rhwp WASM 은 v0.9.0 에서 PDF 가져오기가 들어가며 12MB 에서 28MB 로 늘었다.
