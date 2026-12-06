# 개발하기

## 준비물

| 도구 | 용도 |
| --- | --- |
| Node.js, pnpm | 웹 번들 빌드와 테스트 |
| Xcode, XcodeGen | iOS 앱 (`brew install xcodegen`) |
| JDK 17 이상, Android SDK (compileSdk 36) | Android 앱 |

## 처음 한 번

```sh
git clone --recurse-submodules https://github.com/ParkJeongseop/yeollin-hangul.git
cd yeollin-hangul
pnpm install --frozen-lockfile
pnpm run build          # 웹 번들과 오픈소스 고지문을 만들어 iOS·Android 로 복사
```

## 웹 번들

```sh
pnpm --filter @yeollin/web dev     # http://127.0.0.1:7710/?chrome=embed (브라우저 대체 동작으로 확인)
pnpm test                          # 웹 단위 테스트 + upstream 기준선 검사
pnpm run verify:upstream
```

웹을 고친 뒤에는 `pnpm run build` 로 플랫폼 폴더(`Resources/web`, `assets/web`)를 다시 채운다.

## iOS

```sh
cd apps/ios
xcodegen generate
open YeollinHangul.xcodeproj
```

명령줄 빌드와 UI 테스트:

```sh
xcodebuild -project YeollinHangul.xcodeproj -scheme YeollinHangul \
  -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build/DerivedData test
```

UI 테스트(`YeollinHangulUITests`)는 upstream 샘플 문서를 `-YeollinUITest` 인자와 함께 앱에 넘기고 실제 탭·입력으로 확인한다.

| 테스트 | 확인하는 것 |
| --- | --- |
| 01 | HWP 열기(6쪽), 원본 제자리 저장 |
| 02 | HWPX 열기, 원본 제자리 저장 |
| 03 | 본문 입력 → 수정 상태, 닫을 때 저장 확인, 저장 후 홈의 최근 문서 |
| 04 | 시스템 인쇄 화면, 인쇄 범위가 문서 쪽 수(1~6쪽)와 같은지 |
| 05 | PDF 내보내기 공유 시트, PDF 쪽 수가 문서와 같은지 |
| 06 | 문서 공유 시트 |
| 07 | HWPX 로 다른 이름 저장(위치 선택기), 제목이 새 파일로 바뀌는지 |
| 08 | 새 문서 → 위치 선택기로 첫 저장 → 두 번째 저장은 제자리 |
| 09 | 그림 버튼 → 네이티브 선택기 → 사진 보관함에서 선택 → 본문에 배치 |

- `-YeollinUITest` 진입점, 화면 아래 진단 표시, 상태 파일 기록은 DEBUG 빌드에서만 동작한다.
- 앱은 진단 상태를 `apps/ios/build/uitest-state/<테스트>.txt` 에 쓰고, 테스트는 접근성 조회 대신 이 파일로 기다린다.
  upstream 편집기 DOM 이 커서 WebView 접근성 스냅샷이 매우 느리기 때문이다.
- 웹 내용이 필요 없는 테스트는 WebView 를 접근성 트리에서 숨긴다(`YEOLLIN_UITEST_HIDE_WEB_AX`).
- 편집기 커서가 계속 깜빡여 앱이 유휴 상태가 되지 않으므로 XCUITest 의 유휴 대기를 끈다(`QuiescenceBypass.swift`).
- 첫 실행은 시뮬레이터가 WebView GPU 프로세스를 띄우느라 수십 초 걸릴 수 있다.
- 위치 선택기·사진 선택기는 다른 프로세스 화면이라 접근성 조회가 불안정하다. 앱이 남기는 로그
  (`<상태 파일>.log` 의 `export picker picked`, `image picked` 등)를 기다리며 iOS 26 배치 좌표를 몇 초 간격으로 누른다.
- 같은 이름이 있어 "기존 항목 대치"가 뜨면 방해 요소 모니터가 "대치"를 누른다.

## Android

```sh
cd apps/android
./gradlew assembleDebug
./gradlew installDebug    # 연결된 기기나 에뮬레이터에 설치
```

`local.properties` 에 `sdk.dir` 이 없으면 `ANDROID_HOME` 을 쓴다.

## 앱 아이콘

임시 아이콘은 스크립트로 만든다.

```sh
swift scripts/generate-icons.swift apps/ios/YeollinHangul/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png 1024
```
