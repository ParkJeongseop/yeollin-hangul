<p align="center">
  <img src="apps/ios/YeollinHangul/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" alt="열린한글 아이콘" width="128" />
</p>

<h1 align="center">열린한글 (Yeollin Hangul)</h1>

<p align="center">
  <strong>오픈소스 HWP·HWPX 뷰어·편집기 for iOS · Android</strong><br/>
  <a href="https://github.com/edwardkim/rhwp">rhwp</a> 엔진 위에 모바일 OS 연결을 얹은 앱
</p>

---

열린한글은 휴대폰과 태블릿에서 한글(HWP·HWPX) 문서를 열고, 고치고, 저장하고, 보내는 앱입니다.
문서는 기기 안에서만 처리합니다. 서버로 올리지 않고, Android 앱은 인터넷 권한도 요청하지 않습니다.

<p align="center">
  <img src="docs/screenshots/editor-hwp.jpg" alt="HWP 문서 편집" width="200" />
  <img src="docs/screenshots/picture-source.jpg" alt="그림 넣기: 사진 보관함·사진 찍기·파일" width="200" />
  <img src="docs/screenshots/print-sheet.jpg" alt="시스템 인쇄" width="200" />
</p>

## 할 수 있는 일

- 파일 앱에서 HWP·HWPX 를 눌러 바로 열고, 같은 자리에 저장
- 카카오톡·메일 등에서 "다른 앱으로 열기"로 받은 문서 열기
- 문서 편집 (rhwp-studio 편집기)
- HWP 또는 HWPX 로 다른 이름으로 저장
- 공유 시트로 보내기, PDF 로 내보내기, 시스템 인쇄
- 그림 넣기에서 사진 보관함·카메라·파일 선택
- 한국어·영어 화면 (기기 언어를 따름)

## 구조

| 경로 | 내용 |
| --- | --- |
| `third_party/rhwp` | upstream rhwp (submodule, 수정하지 않음) |
| `apps/web` | upstream rhwp-studio + 열린한글 플러그인 + 네이티브 브리지 |
| `apps/ios` | SwiftUI + WKWebView 앱 (XcodeGen) |
| `apps/android` | Kotlin + WebView 앱 (Gradle) |
| `docs` | [아키텍처](docs/ARCHITECTURE.md), [브리지 프로토콜](docs/BRIDGE.md), [upstream 경계](docs/UPSTREAM.md), [개발하기](docs/DEVELOPMENT.md), [출시 절차](docs/RELEASE.md), [개인정보 처리방침](docs/PRIVACY.md) |
| `store` | 스토어 등록 문구·양식 답변, 릴리스 노트, 스크린샷 |

편집 화면과 문서 엔진은 upstream 을 그대로 쓰고, 이 저장소는 OS 기능을 잇는 얇은 층만 소유합니다.
PC 판에 해당하는 [HOP](https://github.com/golbin/hop) 과 macOS 앱 [알한글](https://github.com/postmelee/alhangeul-macos) 의 구조를 참고했습니다.

## 빠른 시작

```sh
git clone --recurse-submodules https://github.com/ParkJeongseop/yeollin-hangul.git
cd yeollin-hangul
pnpm install --frozen-lockfile
pnpm run build
```

플랫폼별 빌드·테스트는 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) 를 보세요.

## Credits

열린한글은 [rhwp](https://github.com/edwardkim/rhwp) 를 기반으로 합니다. HWP 엔진을 공개해 주신 개발자분께 감사드립니다.
인쇄 화면 구성은 [HOP](https://github.com/golbin/hop) 의 구현을 참고했습니다.

License: MIT
