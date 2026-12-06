# 웹 ↔ 네이티브 브리지 (protocol v1)

열린한글의 화면은 upstream rhwp-studio(WebView)이고, 파일·사진·인쇄·공유 같은 OS 기능은 네이티브가 맡는다.
둘 사이는 JSON 문자열 한 덩어리를 주고받는 작은 프로토콜로만 연결한다.

| 구현 | 위치 |
| --- | --- |
| 정본(TypeScript 타입) | `apps/web/src/bridge/protocol.ts` |
| 웹 전송 계층 | `apps/web/src/bridge/transport.ts` |
| iOS | `apps/ios/YeollinHangul/Bridge/BridgeProtocol.swift`, `Editor/EditorController.swift` |
| Android | `apps/android/app/src/main/java/com/parkjeongseop/hwp/bridge/BridgeProtocol.kt`, `editor/EditorActivity.kt` |

필드를 바꾸면 위 세 구현과 이 문서를 같은 커밋에서 함께 고친다. 하위 호환이 깨지면 `v` 를 올린다.

## 전송 경로

| 방향 | iOS | Android |
| --- | --- | --- |
| 웹 → 네이티브 | `window.webkit.messageHandlers.yeollin.postMessage(json)` | `window.yeollinNative.postMessage(json)` (`WebViewCompat.addWebMessageListener`, 출처 `https://appassets.androidplatform.net` 만 허용) |
| 네이티브 → 웹 | `callAsyncJavaScript("window.__yeollinBridge.receive(message)")` | `JavaScriptReplyProxy.postMessage(json)` → `yeollinNative.onmessage` |
| 웹 자원 | `yeollin://app/...` (`WKURLSchemeHandler`, 앱 번들 `web/`) | `https://appassets.androidplatform.net/web/...` (`WebViewAssetLoader`, `assets/web/`) |
| 문서 바이트 | `yeollin://app/__document/<token>` | `https://appassets.androidplatform.net/__document/<token>` |
| 사용자 글꼴 | `yeollin://app/user-fonts/index.json`, `…/user-fonts/<id>` | `https://appassets.androidplatform.net/user-fonts/index.json`, `…/user-fonts/<id>` |

네이티브 셸이 없으면(데스크톱 브라우저에서 `pnpm --filter @yeollin/web dev`) 웹은 `web-fallback.ts` 로
다운로드·`window.print()` 를 흉내 낸다. 개발 확인용이다.

## 봉투

```jsonc
// 웹 → 네이티브
{ "v": 1, "kind": "request", "id": 7, "method": "document.save", "params": { ... } }
{ "v": 1, "kind": "notify", "method": "document.stateChanged", "params": { ... } }

// 네이티브 → 웹
{ "v": 1, "kind": "response", "id": 7, "ok": true, "result": { ... } }
{ "v": 1, "kind": "response", "id": 7, "ok": false, "error": { "code": "cancelled", "message": "..." } }
{ "v": 1, "kind": "event", "event": "command", "payload": { "id": "save" } }
```

사용자가 취소하면 `error.code` 는 `cancelled` 다. 웹은 이 경우 오류를 표시하지 않는다.

## 수명주기

1. 네이티브가 편집기 URL 을 연다: `index.html?chrome=embed&url=<문서 URL>&filename=<이름>`.
   `chrome=embed` 는 upstream 의 파일 열기·저장·인쇄 명령을 숨기고 문서 수명주기를 호스트에 맡기는 공식 프로파일이다.
   `url` 은 upstream 의 기존 `?url=` 로드 경로가 초기화 뒤에 읽는다. 새 문서는 `url` 없이 연다.
2. 웹 플러그인이 활성화되면 `app.ready` 를 요청한다.
3. 네이티브는 응답한 뒤 `document.opened` 또는 `document.new` 이벤트를 보낸다.
4. 이후 네이티브 툴바는 `command` 이벤트로, 웹 메뉴는 `ext:yeollin-*` 명령으로 같은 동작을 실행한다.

## 요청 (웹 → 네이티브)

| method | params | result | 네이티브 동작 |
| --- | --- | --- | --- |
| `app.ready` | `protocol`, `studioVersion`, `webVersion` | `platform`, `appVersion` | 응답 뒤 첫 이벤트 전송 |
| `document.save` | `mode`(`save`/`saveAs`), `format`(`hwp`/`hwpx`), `fileName`, `data`(base64), `contentLoss`, `dropsPassword` | `saved`, `fileName?`, `canSaveInPlace?` | 아래 저장 규칙 |
| `document.share` | `format`, `fileName`, `data`, `contentLoss` | `completed` | 임시 파일을 공유 시트로 보냄 |
| `document.print` | `jobName`, `pageCount`, `pageWidthMm`, `pageHeightMm` | `completed` | iOS: 문서 쪽 크기 PDF 를 만들어 시스템 인쇄. Android: WebView 인쇄 어댑터 |
| `document.exportPdf` | `fileName`, `pageCount`, `pageWidthMm`, `pageHeightMm` | `completed` | iOS: PDF 생성 후 공유 시트. Android: 인쇄 대화상자(PDF로 저장) |
| `media.pickImage` | `purpose`(`insert`) | `name`, `mimeType`, `data`(base64) | 사진 보관함·사진 찍기·파일에서 선택. PNG/JPEG/GIF/BMP/WebP 로 넘기고 HEIC·카메라 사진은 방향을 반영한 JPEG 로 바꾼다 |

### 저장 규칙

- `mode=save` 이고, 열린 파일의 형식이 `format` 과 같고, 원본에 쓸 수 있으면 원본에 덮어쓴다.
  - `contentLoss.count > 0` 이거나 `dropsPassword` 이면 덮어쓰기 전에 확인을 받는다.
- 그 밖에는 위치 선택기(iOS 문서 내보내기, Android `ACTION_CREATE_DOCUMENT`)로 다른 이름으로 저장한다.
  저장한 위치가 이후 제자리 저장의 대상이 된다.
- 내용 손실 보고(`contentLoss`)는 upstream `exportHwpWithReport`/`exportHwpxWithReport` 의 결과다.
  다른 이름으로 저장한 뒤 손실이 있으면 upstream 문구(`notice`)를 알림으로 보여 준다.

### 인쇄 규칙

웹은 `#yeollin-print-root` 에 `@media print` 전용 쪽 SVG 를 붙인 뒤 요청한다.
쪽 SVG 는 upstream 인쇄와 같은 계약(`withPortableMetrics` + `renderPageSvgWithProfile(i, 'print')`)으로 만든다.
네이티브는 출력이 끝날 때까지 응답을 미룬다. 응답을 받으면 웹이 인쇄용 DOM 을 지운다.

iOS 는 인쇄 포매터를 프린터 용지에 바로 맞추지 않는다. 포매터 기본 여백 때문에 A4 한 쪽이 두 장으로 나뉘기 때문이다.
대신 `pageWidthMm`×`pageHeightMm`, 여백 0 으로 PDF 를 만든 뒤(`PrintService.makePDF`) 그 PDF 를 인쇄 시스템에
넘긴다. 같은 PDF 가 "PDF로 내보내기" 결과이기도 하다. 만든 PDF 의 쪽 수가 `pageCount` 와 다르면 오류 로그를 남긴다.

## 알림 (웹 → 네이티브)

| method | params | 용도 |
| --- | --- | --- |
| `document.stateChanged` | `dirty`, `hasDocument`, `pageCount`, `fileName`, `sourceFormat` | 제목, 저장 버튼 활성화, 닫기 전 확인 |
| `document.thumbnail` | `mimeType`(`image/jpeg`), `data`(base64) | 문서 첫 쪽의 작은 그림. 문서를 연 뒤와 저장한 뒤에 보낸다. 네이티브는 파일이 있는 문서일 때 보관해 홈 썸네일로 쓴다 |
| `app.log` | `level`, `message` | 웹 오류를 네이티브 로그로 남김 |

## 이벤트 (네이티브 → 웹)

| event | payload | 의미 |
| --- | --- | --- |
| `document.opened` | `fileName`, `canSaveInPlace` | 열린 파일 정보 |
| `document.new` | `{}` | 빈 문서를 만든다 |
| `command` | `id`: `save`, `saveAs`, `saveAsHwp`, `saveAsHwpx`, `share`, `print`, `exportPdf` | 네이티브 툴바 명령 |

## 사진 가져오기

upstream 의 그림 넣기(`insert:image`)는 DOM 에 붙지 않은 `<input type=file>` 을 코드로 누른다. iOS WKWebView 에서는
이 방식으로 사진 선택기가 뜨지 않았다. 그래서 네이티브 셸에서는 웹 플러그인이 도구 상자·메뉴의 그림 넣기 버튼을
capture 단계에서 가로채 `media.pickImage` 로 이미지를 받고, upstream `InputHandler.enterImagePlacementMode` 로
그림 배치 모드에 넘긴다. 사용자는 본문을 눌러 그림을 놓는다.

upstream 의 다른 파일 입력(글꼴 등)은 그대로 둔다. Android 는 `WebChromeClient.onShowFileChooser` 로 시스템 파일 선택기에 잇는다.
