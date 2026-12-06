# 출시 절차

스토어 문구와 양식 답변은 [store/listing.md](../store/listing.md), 릴리스 노트는 `store/release-notes/<버전>.md` 에 둔다.
버전은 `apps/ios/project.yml`(MARKETING_VERSION, CURRENT_PROJECT_VERSION), `apps/android/app/build.gradle.kts`(versionName, versionCode),
`package.json`, `apps/web/package.json` 네 곳을 함께 올린다.

## 공통

```sh
pnpm install --frozen-lockfile
pnpm run verify:upstream && pnpm test && pnpm run typecheck
pnpm run build        # 웹 번들과 오픈소스 고지문을 iOS·Android 로 복사
```

## Android

### 서명 키 (처음 한 번)

키 저장소와 비밀번호는 저장소에 넣지 않는다. 키를 잃으면 같은 앱으로 업데이트할 수 없으니 따로 백업한다.

```sh
cd apps/android
keytool -genkeypair -v -keystore yeollin-release.jks -alias yeollin -keyalg RSA -keysize 2048 -validity 10000
```

같은 폴더에 `keystore.properties` 를 만든다(`.gitignore` 에 들어 있다).

```properties
storeFile=yeollin-release.jks
storePassword=<키 저장소 비밀번호>
keyAlias=yeollin
keyPassword=<키 비밀번호>
```

`keystore.properties` 가 없으면 릴리스 빌드는 서명 없이 만들어지고 Play 에 올릴 수 없다.

### 빌드

```sh
cd apps/android
./gradlew bundleRelease        # app/build/outputs/bundle/release/app-release.aab
```

릴리스 빌드는 R8 로 줄이고 난독화한다. 대응표(`mapping.txt`)는 AAB 안에 함께 들어가므로 따로 올리지 않는다.
리플렉션으로 찾는 클래스를 새로 쓰게 되면 `app/proguard-rules.pro` 에 유지 규칙을 넣는다.

### Play Console

1. Play Console 에서 앱을 새로 만든다(패키지 `com.parkjeongseop.hwp`). 앱 만들기는 API 가 없다.
2. 앱 콘텐츠의 데이터 보안, 콘텐츠 등급, 타겟 연령층, 광고 선언을 `store/listing.md` 의 답으로 채운다. 이것도 Console 에서만 된다.
3. 스토어 등록정보(문구, `store/android/` 의 스크린샷·아이콘·그래픽 이미지)와 AAB 업로드는 Console 또는 Publishing API 로 한다.
   API 를 쓰려면 서비스 계정(`~/.playconsole/play-publisher.json`)에 이 앱의 권한을 준다.
4. 새 개인 개발자 계정은 프로덕션 전에 비공개 테스트(테스터 12명 이상, 14일)가 필요하다.

## iOS

개발 팀은 `project.yml` 의 `DEVELOPMENT_TEAM` 에 있다. 번들 ID 는 `com.parkjeongseop.hwp`.

```sh
cd apps/ios
xcodegen generate
xcodebuild -project YeollinHangul.xcodeproj -scheme YeollinHangul -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/YeollinHangul.xcarchive archive
```

1. App Store Connect 에서 앱을 새로 만든다(번들 ID 등록 포함).
2. 아카이브를 Xcode Organizer 또는 `xcodebuild -exportArchive`(ExportOptions 의 `destination` 을 `upload` 로)로 올린다.
   서명은 Xcode 에 로그인된 계정으로 한다. API 키에는 클라우드 서명 권한이 없어 `-authenticationKey…` 로는 실패한다.
3. 문구·카테고리·연령 등급·심사 노트·스크린샷·빌드 연결은 `store/scripts/asc_release.py` 로 한다
   (`metadata`, `screenshots`, `prepare`, `submit`). API 키는 `~/.appstoreconnect` 에 둔다.
4. 앱 개인정보(수집 안 함)는 API 가 없어 App Store Connect 화면에서 답하고 게시한다.
5. 중국 본토(보안 평가·AIGC 신고·ICP 번호)와 프랑스(암호화 신고 승인서)는 판매 지역에서 뺐다.
6. 새 빌드는 올릴 때마다 TestFlight 빌드 목록에서 암호화 설문에 답한다(`store/listing.md` 의 메모). 답한 뒤 심사에 제출한다.

## 스크린샷

### iOS

UI 테스트 `StoreScreenshotTests` 가 샘플 문서를 열어 찍는다. 평소 테스트에서는 건너뛴다.

```sh
cd apps/ios
xcrun simctl status_bar <기기 ID> override --time "9:41" --batteryState charged --batteryLevel 100
TEST_RUNNER_YEOLLIN_STORE_SHOTS_DIR="$PWD/../../store/ios/iphone-6.9" xcodebuild test \
  -project YeollinHangul.xcodeproj -scheme YeollinHangul -destination 'platform=iOS Simulator,id=<기기 ID>' \
  -derivedDataPath build/DerivedData -only-testing:YeollinHangulUITests/StoreScreenshotTests
```

App Store 는 6.9형 iPhone 과 13형 iPad 스크린샷을 요구한다(iPad 를 지원하므로).

### Android

실기기나 에뮬레이터에서 `adb exec-out screencap -p` 로 찍는다. Play 는 긴 변이 짧은 변의 2배를 넘으면 받지 않으므로
1080x2160 으로 자르고, 상태 표시줄의 알림 아이콘은 가린다.
