# today_schedule

A new Flutter project.

## 유리 디자인

iOS 26 이상(현재 iOS 27 포함)의 하단 탭 바는 `ios/Runner/AppDelegate.swift`의
SwiftUI 뷰에서 `.glassEffect(.clear.interactive())`로 표시합니다. 실제 SF Symbols와
시스템 글꼴을 사용하며, `lib/services/native_glass_tabs.dart`가 탭 선택을 Flutter로
전달합니다. 설정·팝업·시트에서는 네이티브 탭을 숨깁니다. 이전 iOS와 Android는
Flutter 탭 바로 대체합니다.

달력·일정 본문은 굴절 없이 읽을 수 있는 고정된 표면을 사용합니다. 배경은
단색으로 정리하고 일정 제목은 17pt, 시간은 15pt의 진한 글자로 표시합니다.
유리 효과는 떠 있는 하단 탭과 제어 요소에 사용합니다. 한국어 현지화와
Cupertino 시스템 글꼴을 적용했습니다.

iOS 홈 화면 위젯은 Flutter 이미지 대신 SwiftUI/WidgetKit으로 표시합니다.
Liquid Glass는 iOS 26부터 제공됩니다. iOS 26 이상에서 홈 화면을 길게 누르고
**편집 → 사용자화 → 투명**을 선택하면 WidgetKit이 위젯 배경을 시스템 유리로
교체합니다. 일반 표시 모드에서는 시스템 배경을 사용합니다. 위젯 안에서
`.ultraThinMaterial`이나 `.glassEffect`를 추가해도 일반 모드의 배경화면 투과를
강제할 수 없습니다. iOS 18에서도 위젯을 설치할 수 있지만 Liquid Glass는 적용되지
않습니다. iOS 27부터 세로 대형(4×6) 위젯을 추가로 지원하며,
그 이전 버전은 중간(4×2)·큰(4×4) 위젯을 지원합니다.

앱 안의 위젯 미리보기는 레이아웃 참고용입니다. 실제 배경화면 투과와 시스템
색조는 홈 화면에서 확인해야 합니다.

중간 위젯은 왼쪽 날짜 정보와 오른쪽 7열 달력으로 구성합니다. GeometryReader로
338×158과 360×170 등 실제 컨테이너 크기에 맞춰 같은 셀 크기를 계산합니다.
Flutter 미리보기도 같은 비율을 사용합니다. 4·5·6주 달력의 마지막 날짜와
요일/날짜의 가로·세로 정렬을 `test/glass_layout_test.dart`에서 검증합니다.

큰 원형 위젯은 하루 전체를 일정 면적으로 표시하고 현재 시각은 가는 선으로 그립니다.
4×4는 가장 가까운 일정 한 개, 4×6은 진행 중·예정 일정 3~4개를 아래에 표시합니다.
홈 화면에
이미 등록한 위젯은 크기별로 다른 뷰를 사용하므로, 중간 위젯의 레이아웃 변경이
큰 위젯에 적용되지는 않습니다.

위젯 확장의 버전은 `Flutter/Generated.xcconfig`의 앱 버전을 함께 사용합니다.
SwiftUI 위젯 디자인을 바꾼 경우 Flutter Hot Reload만으로 반영되지 않습니다.
확장을 포함해 앱을 다시 빌드·설치하고 실행해야 합니다. 앱 시작 시 전체 위젯의
타임라인 갱신을 요청하며, 수동 동기화는 실패를 성공으로 표시하지 않습니다.
달력의 스와이프 이동은 `onPageChanged`에서 헤더를 다시 그리도록 처리합니다.

일정과 근무표는 SQLite에 저장하며 앱 진입 전에 복원합니다. 위젯은 공유된
절대 시작·종료 시각에서 날짜별 일정과 월간 달력을 계산합니다. 자정과 일정 경계,
약 15분 간격의 미래 타임라인을 제공하지만 실제 갱신 시점은 iOS가 관리합니다.
SSO 활성화는 배포 전에 진행하며 로그인만으로 기기 간 동기화가 제공되지는 않습니다.
이번 점검의 수정 내용과 다음 우선순위는 [앱 점검 기록](docs/APP_REVIEW_2026-11-07.md)을 참고하세요.

하루 탭은 가운데 날짜·문구 없이 원 전체에 부채꼴로 일정을 표시합니다.
시간 라벨은 구간 안에 최대 4개 배치하며 겹치거나 짧은 구간에서는 생략합니다.
겹치는 일정은 같은 시간 구간의 반지름을 나눠 서로 덮이지 않게 그립니다.
모든 일정의 전체 시간은 하단 목록에 유지합니다.

야간 일정은 자정 기준으로 각 날짜에 나눠 표시하고, '전날'·'다음 날'을 표시합니다.
같은 날짜에 종료 시각이 시작 시각보다 이르게 저장된 기존 데이터는 다음 날
종료로 보정합니다. 위젯 데이터도 해당 날짜의 0–1440분으로 잘라 전송하며,
월간 일정 점은 시작 날짜뿐 아니라 이어지는 날짜에도 표시합니다.

오늘의 현재 시각은 얇은 바늘과 작은 점으로 표시합니다. 바늘만 매초 다시 그리며
배경에서는 타이머를 멈추고, 과거·미래 날짜에서는 바늘을 숨깁니다.
`test/schedule_dial_layout_test.dart`와 `test/day_readability_test.dart`에서
부채꼴 영역·야간 이어짐·라벨 충돌·현재 시각 갱신을 검증합니다.

검증: `flutter test`, `flutter analyze`, `flutter build ios --simulator`.

실제 네이티브 탭과 화면 이동을 검증하고 PNG를 저장하려면 iOS 26 이상
시뮬레이터에서 다음을 실행합니다. 결과는 `build/visual_qc/`에 저장됩니다.

```sh
flutter drive --driver=test_driver/glass_visual_driver.dart --target=integration_test/glass_visual_test.dart -d <simulator-id>
```

- [Apple: 위젯의 accented 모드와 Liquid Glass](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.


## AIOS 가계부

하단의 ‘가계부’에서 원화 수입·지출을 추가합니다. 금액, 내역, 날짜, 분류, 결제 수단,
선택 메모를 기록하며, 월별 수입·지출 합계와 차액을 확인할 수 있습니다. 내역을 눌러
수정하거나 삭제할 수 있고, 월 이동과 수입·지출 필터를 지원합니다.

가계부는 기기의 Application Support/AIOS/ledger.sqlite에 SQLite로 저장됩니다.
서버 전송, 카드사 계정 연결, 클라우드 동기화는 없습니다. 앱 삭제 시 로컬 내역도 삭제됩니다.

### 은행·카드사 알림 자동 기록

iOS 단축어의 ‘결제 알림 자동 기록’ App Intent가 알림 수신 시 Swift에서 즉시 분석하고
같은 SQLite 파일에 기록합니다. Flutter 실행이나 앱 화면 진입을 기다리지 않습니다.
분명한 원화 승인/결제 완료와 단일 금액·사용처만 지출로 저장하고 분류는 ‘기타’입니다.
외화·취소·환불·청구·불명확한 문구·입금/일반 계좌이체는 확인 대기로 보관합니다.
다른 금융사 형식도 공통 규칙으로 처리하되 모든 형식의 인식을 보장하지 않습니다.

명확한 결제는 ledger_entries와 원문 없는 auto_saved 수신 기록을 하나의 SQLite
트랜잭션에 저장합니다. 실패 시 둘 다 롤백합니다. 수신 이벤트 식별자 또는 원래 수신
시각이 제공되면 재전달을 멱등 처리합니다. 고유 값이 없고 동일 문구가 반복되면
다른 결제일 수 있으므로 버리거나 이중 합산하지 않고 확인 대기로 남깁니다.
날짜가 없는 결제는 알림 수신일을 사용합니다. 금액·수입지출 구분이 불확실한 알림은
기존 편집 가능한 분석 화면에서 사용자가 확인·저장할 수 있습니다.

### 처음 한 번 설치하기

`shortcuts/AIOS-Payment-Auto.shortcut`은 Apple 공식 `shortcuts sign --mode anyone`으로
서명한 설치 파일이며 같은 파일을 앱의 assets/shortcuts에 포함했습니다. 가계부 알림
버튼의 ‘단축어 설치 파일 열기’에서 공유/파일 열기로 추가합니다.

사용자는 iOS 27에서 단축어 편집 → 자동화 → 알림을 추가해 본인의 금융 앱을 선택하고,
결제 관련 필터와 제목/부제/본문의 단축어 입력을 연결한 뒤 활성화해야 합니다.
자동화/알림 접근 승인과 금융 앱 선택은 앱이 대신할 수 없습니다. 이 연결은 첫 설정에만
필요하며, 이후 결제마다 텍스트를 붙여넣을 필요는 없습니다. 알림 본문이 비공개이거나
공통 규칙에 맞지 않는 경우 자동 저장하지 않습니다. 알림 식별자는 거래별 고유 값이어야
하며 카드번호·앱 이름 등 고정 값을 연결하면 안 됩니다. 가능하면 원래 수신 시각도 연결합니다.

설치 파일은 **현재 개발용 Bundle ID**에 맞춰 생성했습니다. App Store 배포 시 최종
Bundle ID와 Team ID로 아래 명령을 실행해 다시 서명하고 assets의 파일도 교체해야 합니다.

```sh
python3 tool/build_payment_shortcut.py --bundle-id YOUR_BUNDLE_ID --team-id YOUR_TEAM_ID --sign
cp shortcuts/AIOS-Payment-Auto.shortcut assets/shortcuts/AIOS-Payment-Auto.shortcut
```

생성기는 붙여넣기·클립보드·매번 입력 요청 없이 단축어 입력을 App Intent에 전달하는
동작 체인을 만듭니다. 사용자별 금융 앱 선택은 포함하지 않습니다. 실제 설치, 알림 내용의
변수 연결, 잠금 상태 실행과 각 금융사의 실제 푸시는 iOS 27 실기기에서 검증해야 합니다.
시뮬레이터에서는 App Intent 경로의 즉시 저장·파싱·멱등 처리·롤백 및 파일 포함을 검사합니다.
서버 전송이나 유료 카드사 API는 사용하지 않습니다.

## 생활 계획과 일정별 지출

하루 탭에서 근무에 따른 이동·수면과 여유 시간을 설정할 수 있습니다. 근무표 탭의 사진 가져오기는 iPhone Vision으로 이름 행과 날짜별 근무를 읽고 확인 후 저장합니다. 가계부 내역을 일정에 연결하면 월별 일정 지출을 모아볼 수 있습니다. 지원 형식·저장 범위·검증 결과는 [기능 안내](docs/LIFE_FEATURES.md)에 정리했습니다. Supabase 스키마는 준비본이며 실제 서버 동기화는 프로젝트 설정 후 별도 연결이 필요합니다.
