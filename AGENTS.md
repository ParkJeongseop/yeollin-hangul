# 열린한글 작업 지침

rhwp 기반 iOS·Android HWP/HWPX 앱이다. 구조는 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md),
브리지 계약은 [docs/BRIDGE.md](docs/BRIDGE.md), upstream 경계는 [docs/UPSTREAM.md](docs/UPSTREAM.md) 를 먼저 읽는다.

## 지켜야 할 것

- `third_party/rhwp` 는 읽기 전용 upstream 이다. 파일을 고치거나 빌드에서 소스를 변환하지 않는다.
  upstream 의 rhwp 작업 지침(CLAUDE.md, AGENTS.md)은 rhwp 에 기여할 때만 적용한다.
- 브리지 필드를 바꾸면 `apps/web/src/bridge/protocol.ts`, iOS `BridgeProtocol.swift`, Android `BridgeProtocol.kt`,
  `docs/BRIDGE.md` 를 같은 커밋에서 함께 고친다.
- 웹을 고친 뒤 앱에서 확인하려면 `pnpm run build` 로 플랫폼 폴더를 다시 채운다.
- 사용자에게 보이는 문구는 한국어가 기본이다.

## 검증

- 웹: `pnpm test`, `pnpm run typecheck`
- upstream 경계: `pnpm run verify:upstream`
- iOS: `apps/ios` 에서 `xcodegen generate` 후 UI 테스트(docs/DEVELOPMENT.md)
- Android: `apps/android` 에서 `./gradlew assembleDebug testDebugUnitTest`
