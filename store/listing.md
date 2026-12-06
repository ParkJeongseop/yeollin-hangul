# 스토어 등록 자료 (App Store + Play Store)

콘솔 입력용 마스터. 영어(기본) + 한국어. 글자 수 제한은 각 항목에 표기.

기본 언어를 영어로 두는 이유: 스토어는 사용자 언어의 번역이 없으면 기본 언어 문구를 보여 준다.
영어를 기본으로 하고 한국어 번역을 추가하면 한국어 사용자는 한국어를, 나머지는 영어를 본다(앱 화면과 같은 규칙).

---

## 공통 기본 정보

| 항목 | 값 |
|---|---|
| 앱 이름 (App Store name / Play title, ≤30) | **Yeollin Hangul - HWP Editor** (en, 기본) / **열린한글 - HWP 뷰어·편집기** (ko) |
| 홈 화면 표시명 | Yeollin Hangul (en) / 열린한글 (ko) |
| 번들 ID / applicationId | com.parkjeongseop.hwp |
| App Store Connect 앱 ID | 6843547733 (SKU `yeollin-hangul`) |
| Play Console 앱 ID | 4973768986000151007 (개발자 계정 6551172354029235645) |
| 버전 | 1.0.0 (build 1) |
| 카테고리 | Productivity (생산성) |
| 지원 언어 | English (기본), 한국어 |
| 개발자 연락 이메일 | parkjeongseop+hwp@parkjeongseop.com |
| 개인정보처리방침 URL | https://github.com/ParkJeongseop/yeollin-hangul/blob/main/docs/PRIVACY.md |
| 마케팅/지원 URL | https://github.com/ParkJeongseop/yeollin-hangul |
| 가격 | 무료 (무광고, 인앱결제 없음) |

> 위 두 URL 은 저장소가 공개여야 열린다. 저장소를 비공개로 둘 경우 방침을 공개된 곳에 따로 올리고 주소를 바꾼다.

이름에 "HWP" 를 넣는 이유: rhwp 계열 앱이 이미 스토어에 있어(오픈한글, 한뷰) 검색에서 용도가 바로 보여야 한다.
"한글", "HWP" 는 한글과컴퓨터의 제품·형식 이름이므로 설명 끝에 무관함을 밝힌다.

---

## 짧은 설명

### App Store — Subtitle (≤30자)
- KO: `HWP·HWPX 문서 보기와 편집`
- EN: `View and edit HWP documents`

### App Store — Promotional Text (≤170자, 언제든 갱신 가능)
- KO: `카카오톡이나 메일로 받은 한글 문서, 이제 휴대폰에서 바로 열고 고치세요. 문서는 기기 밖으로 나가지 않습니다. 광고도 계정도 없습니다.`
- EN: `Open and edit Hangul (HWP/HWPX) documents right on your phone. Your documents never leave your device. No ads, no accounts.`

### Play Store — 간단한 설명 (≤80자)
- KO: `한글(HWP·HWPX) 문서를 열고, 고치고, 저장하는 오픈소스 앱. 광고·계정 없음.`
- EN: `Open, edit, and save Hangul (HWP/HWPX) documents. Open source, no ads.`

---

## 전체 설명 (App Store ≤4000 / Play ≤4000)

### 한국어

```
열린한글은 휴대폰과 태블릿에서 한글 문서(HWP·HWPX)를 열고, 고치고, 저장하고,
보내는 오픈소스 앱입니다.

카카오톡이나 메일로 받은 공문, 신청서, 과제 파일을 PC 없이 바로 확인하고
수정하세요.

주요 기능
- HWP·HWPX 문서 열기: 파일 앱, 카카오톡, 메일의 "다른 앱으로 열기"에서 바로
- 편집: 글자 입력과 서식, 표, 그림, 도형, 수식, 쪽 설정
- 저장: 원래 자리에 저장하거나 HWP·HWPX 로 다른 이름으로 저장
- 내보내기: PDF 로 내보내기, 공유, 인쇄
- 그림 넣기: 사진 보관함, 카메라, 파일에서 선택
- 최근 문서 목록에서 다시 열기

개인정보
- 문서는 기기 안에서만 처리합니다. 서버로 올리지 않습니다.
- 계정, 광고, 추적, 데이터 수집이 없습니다.
- Android 앱은 인터넷 권한을 요청하지 않습니다.

알아두기
- 편집 화면은 PC 용 문서 편집기와 같은 메뉴 구성을 사용합니다. 작은 화면에서는
  가로로 돌리거나 태블릿에서 쓰면 더 편합니다.
- 문서에 쓰인 글꼴이 기기에 없으면 비슷한 글꼴로 대신 표시하므로, 줄바꿈과 쪽
  나눔이 원본과 조금 다를 수 있습니다.

오픈소스
열린한글은 오픈소스 HWP 엔진 rhwp 를 기반으로 하며 MIT 라이선스로 배포됩니다.
https://github.com/ParkJeongseop/yeollin-hangul

열린한글은 독립적으로 만든 앱이며 ㈜한글과컴퓨터와 관련이 없습니다. "한글",
"HWP" 는 각 권리자의 상표입니다.
```

### English

```
Yeollin Hangul is an open-source app for opening, editing, saving, and sharing
Hangul word-processor documents (HWP and HWPX) on your phone and tablet.

Check and fix the official forms, applications, and assignments you receive
over KakaoTalk or mail — without a PC.

FEATURES
- Open HWP and HWPX documents from the Files app, KakaoTalk, or mail
- Edit text and formatting, tables, pictures, shapes, equations, page setup
- Save in place, or save a copy as HWP or HWPX
- Export to PDF, share, and print
- Insert pictures from your photo library, camera, or files
- Reopen documents from the recent list

PRIVACY
- Documents are processed only on your device and are never uploaded.
- No accounts, no ads, no tracking, and no data collection.
- The Android app does not request the internet permission.

GOOD TO KNOW
- The editor uses the same menu layout as a desktop word processor. On small
  screens it is more comfortable in landscape or on a tablet.
- If a document uses a font your device does not have, a similar font is used
  instead, so line and page breaks may differ slightly from the original.

OPEN SOURCE
Built on the open-source rhwp engine and released under the MIT license.
https://github.com/ParkJeongseop/yeollin-hangul

Yeollin Hangul is an independent app and is not affiliated with Hancom Inc.
"Hangul" and "HWP" are trademarks of their respective owners.
```

---

## 키워드 (App Store, ≤100자, 쉼표 구분·공백 최소화)

```
hwp,hwpx,한글,한글뷰어,한컴,문서,뷰어,편집기,한글파일,공문,pdf변환,오피스,hangul,viewer
```

---

## 심사 노트 (App Review Notes / Play 테스트 안내)

```
Yeollin Hangul is a viewer and editor for HWP/HWPX documents, the standard
word-processor format in Korea. No login is required.

To verify the main flow:
1. Open the app and tap the "New document" button (top right) to create a
   blank document, or tap "Open" to pick an .hwp/.hwpx file.
   A sample file is available at:
   https://github.com/edwardkim/rhwp/raw/main/samples/biz_plan.hwp
2. Tap the page and type. Use the menu bar (File, Edit, Insert, ...) and the
   toolbar to edit.
3. Tap "Save". A new document asks where to save; an opened document is saved
   in place.
4. From the More menu (top right): Save as HWP/HWPX, Share, Export to PDF,
   Print.
5. Insert > Picture asks for the photo library, camera, or a file. This is the
   only use of the camera and photo permissions.

The app works fully offline and collects no data.
Privacy policy:
https://github.com/ParkJeongseop/yeollin-hangul/blob/main/docs/PRIVACY.md

Thank you for reviewing.
```

---

## App Store — 앱 개인정보 (App Privacy)

| 질문 | 답 |
|---|---|
| 이 앱에서 데이터를 수집합니까? | **아니요 (Data Not Collected)** |
| 추적(Tracking) | 없음 |

앱 번들의 `PrivacyInfo.xcprivacy` 와 같은 내용이다: 추적 없음, 수집 데이터 없음, 필수 사유 API 는 UserDefaults(CA92.1, 최근 문서 목록) 하나.

수출 규정(암호화): Info.plist 에 `ITSAppUsesNonExemptEncryption` 키를 두지 않고, 빌드를 올릴 때마다 App Store Connect(TestFlight 빌드 목록의 "관리")에서 설문에 답한다. rhwp 가 암호 걸린 문서를 열고 저장할 때 자체 AES 구현(`aes`, `pbkdf2`)을 쓰므로 "Apple 운영 체제 내 암호화를 대체하거나 이와 병행하여 사용하는 표준 암호화 알고리즘"을 고르고, 프랑스 배포는 "아니요"로 답한다. 프랑스는 암호화 신고 승인서가 있어야 해서 판매 지역에서 뺐다. 키를 `true` 로 넣으면 문서 코드가 없어 업로드가 거절된다.

---

## Google Play — 데이터 보안 (Data safety)

| 질문 | 답 |
|---|---|
| 앱이 필수 사용자 데이터 유형을 수집하거나 공유합니까? | **아니요** |
| 수집하는 데이터 | 없음 |
| 공유하는 데이터 | 없음 |
| 전송 중 암호화 | 해당 없음 (전송하지 않음, INTERNET 권한 없음) |
| 데이터 삭제 요청 방법 | 해당 없음 (수집하지 않음) |

사진·파일은 사용자가 고른 것만 기기 안에서 문서에 넣는다. 기기 밖으로 보내지 않으므로 Play 정의상 "수집"이 아니다.

기타 Play 선언:
- 광고 포함: 아니요
- 앱 액세스 권한: 모든 기능을 로그인 없이 사용 가능
- 타겟 연령층: 만 13세 이상 (어린이 대상 아님)
- 뉴스 앱 / 건강 앱 / 금융 기능 / 정부 앱: 모두 아니요

---

## 콘텐츠 등급 설문

앱 자체에는 폭력·성적·도박 콘텐츠가 없는 문서 편집 도구다. 카테고리는 "유틸리티, 생산성, 커뮤니케이션 또는 기타".

| 항목 | 답 |
|---|---|
| 폭력 / 성적 콘텐츠 / 욕설 / 약물 / 도박 / 공포 | 없음 |
| 사용자 간 소통·콘텐츠 공유 기능 | 없음 (공유는 시스템 공유 시트로 사용자가 직접 보내는 것뿐) |
| 위치 공유 / 개인정보 공유 | 없음 |
| 디지털 상품 구매 | 없음 |
| 제한 없는 웹 접근 | 없음 (문서 속 링크는 외부 브라우저로 넘김) |

예상 결과: App Store 4+, Play "만 3세 이상(Everyone)".

---

## 스크린샷

`store/android/`, `store/ios/` 에 둔다. 만드는 방법과 규격은 `docs/RELEASE.md` 를 본다.
