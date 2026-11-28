# AIOS 소셜 로그인 신규 등록

현재 코드에는 Google, Apple, Kakao 세 가지 실제 OAuth/OIDC 경로가 구현되어 있습니다.
아직 개발자 앱/인증 프로젝트를 등록하지 않았으므로 **실계정 로그인은 활성화되지 않았습니다.**
등록되지 않은 로그인은 비활성화하며 성공한 것처럼 처리하지 않습니다.

## 비용과 범위

- 소셜 로그인 API는 무료로 시작할 수 있습니다. 각 제공사의 사용량·권한·검수 정책이 적용됩니다.
- 인증 서버는 Supabase Free를 기준으로 합니다. 현재 월 50,000 활성 사용자 한도가 적용됩니다. 비활성 프로젝트는 일시 중지될 수 있습니다.
- Apple API 호출료와 별개로, 실제 Apple 로그인 설정/앱 배포에는 Apple Developer Program 유료 멤버십이 필요합니다(통상 연 US$99, 국가·면제 여부 확인).
- 유료 플랜 가입이나 결제는 코드에서 수행하지 않습니다. Free 한도를 넘겨 운영할 계획이면 먼저 요금을 재확인하세요.
- 로그인하면 일정·가계부·설정(생활 계획, 근무 종류, 가계부 분류)이 계정에 백업되고 같은 계정의 기기끼리 동기화됩니다(`lib/sync/`). 앱은 계속 기기 저장소를 먼저 쓰고, 로그인 직후·수정 2초 뒤·앱 복귀 시 서버와 맞춥니다. 결제 알림 원문(payment_inbox)은 서버에 보내지 않습니다.
- 처음 로그인한 기기는 로컬 데이터를 계정에 합치고(같은 항목은 계정 쪽 우선), 다른 계정으로 로그인하면 그 계정의 데이터로 바뀝니다. 로그아웃 전에 남은 변경을 올리고, 기기 데이터는 로그아웃/계정 삭제 후에도 남습니다.

공식 정보: [Supabase 가격](https://supabase.com/pricing), [Apple 멤버십](https://developer.apple.com/programs/).

## 1. Supabase 프로젝트

1. 본인 계정으로 Free 프로젝트를 만듭니다. 유료 업그레이드 없이 시작합니다.
   SQL Editor에서 `supabase/migrations/202611070001_user_planning_data.sql`을 한 번 실행합니다(테이블·RLS).
2. Project URL과 **Publishable key**를 확인합니다. 기존 프로젝트의 anon key도 지원합니다.
3. Authentication → URL Configuration → Redirect URLs에 다음 **정확한** URI를 등록합니다.

   `aios-auth://login/callback`

4. Site URL, 앱 이름, 공개된 개인정보처리방침/약관 URL을 실제 서비스에 맞게 준비합니다.
5. 프로젝트를 무료 플랜으로 유지하고 사용량/일시 중지 정책을 확인합니다.

앱 리디렉트 URI와 제공사 OAuth Callback은 서로 다릅니다. 제공사 콘솔에는 아래 2번의
Supabase HTTPS Callback을, Supabase Redirect allowlist에는 위 앱 URI를 넣습니다.

## 2. Google / Apple / Kakao 등록

각 제공사에는 Supabase Dashboard에서 표시하는 Callback URL을 그대로 등록합니다.
일반적인 형식은 `https://<PROJECT_REF>.supabase.co/auth/v1/callback`입니다.

| 제공사 | 신규 등록 및 활성화 |
|---|---|
| Google | Google Cloud에서 OAuth 동의 화면과 **Web application** OAuth Client를 생성합니다. Supabase callback을 승인된 리디렉트 URI로 등록하고 ID/Secret을 Supabase Google 공급자에 입력합니다. 테스트 사용자 및 배포 상태/필요 검수를 확인합니다. |
| Apple | Apple Developer에서 Sign in with Apple을 활성화한 App ID와 연결된 Services ID를 준비합니다. Supabase 도메인 및 Return URL을 등록하고 서명키로 만든 Client Secret을 Supabase Apple 공급자에 입력합니다. 브라우저 OAuth 방식이므로 Secret은 최대 6개월 만료 전에 갱신해야 합니다. `.p8`은 앱·저장소·채팅에 넣지 않습니다. |
| Kakao | Kakao Developers에서 앱을 만들고 카카오 로그인 및 OIDC를 활성화합니다. Callback을 등록하고 REST API Key 및 Client Secret을 Supabase Kakao 공급자에 입력합니다. 기본 로그인에는 필요한 프로필 동의항목만 설정하고 `account_email`은 요청하지 않습니다. Supabase Kakao 설정의 **Allow users without an email**을 켭니다. |

키 외에도 다음 설정과 제한이 적용됩니다.

- Google: `openid`, `email`, `profile`의 기본 로그인 범위만 사용합니다. 공개 서비스는 External 대상의 배포 상태, 동의 화면, 개인정보처리방침 및 승인된 callback을 설정합니다. 앱 이름·로고를 표시하기 위한 브랜드 인증과 민감/제한 권한을 위한 검수는 별개입니다. 향후 Google Calendar·Gmail 접근을 추가하면 별도 권한 검수가 필요할 수 있습니다.
- Kakao: 로그인/OIDC 활성화, callback, 동의항목 설정이 필요합니다. 이메일 등 추가 개인정보 동의항목은 비즈 앱 전환 및 권한 심사가 필요할 수 있습니다. 현재 앱은 이메일이 없는 계정도 지원하므로 기본 로그인에 이메일 권한을 요구하지 않습니다.
- Kakao는 현재 전체 API 월 3,000,000건의 무료 쿼터와 사용자별 토큰 발급 요청 제한이 있습니다. 이를 로그인 사용자 수 한도로 해석하면 안 됩니다. 별도 인증 서버인 Supabase의 무료 한도도 적용됩니다.

공식 정책: [Google 배포·검수](https://developers.google.com/identity/protocols/oauth2/production-readiness/overview), [Kakao 설정](https://developers.kakao.com/docs/ko/kakaologin/prerequisite), [Kakao 쿼터](https://developers.kakao.com/docs/ko/getting-started/quota).

이번 구현은 세 제공사 모두 외부 시스템 브라우저를 통한 OAuth입니다. Apple의 네이티브
인증 시트에 직접 연결하는 구현이 아니므로 네이티브 전용 entitlement만 추가해 해결되지 않습니다.

공식 가이드: [Google](https://supabase.com/docs/guides/auth/social-sign-in/auth-google), [Apple](https://supabase.com/docs/guides/auth/social-sign-in/auth-apple), [Kakao](https://supabase.com/docs/guides/auth/social-sign-in/auth-kakao).

## 3. 앱 실행 설정

`config/auth.example.json`을 `config/auth.local.json`으로 복사하고 공개 설정만 입력합니다.

```json
{
  "SUPABASE_URL": "https://<PROJECT_REF>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "<PUBLISHABLE_KEY>",
  "AUTH_REDIRECT_URL": "aios-auth://login/callback",
  "AUTH_PROVIDERS": "google,apple,kakao"
}
```

준비된 제공사만 `AUTH_PROVIDERS`에 넣을 수 있습니다. 앱 등록과 서버 공급자 활성화가
모두 끝난 뒤 세 가지를 모두 넣습니다. 앱의 Client Secret 필드는 없습니다.

```sh
flutter run --dart-define-from-file=config/auth.local.json
flutter build ios --dart-define-from-file=config/auth.local.json
```

- 모바일 앱에는 URL·Publishable/anon key만 포함합니다. Service-role/secret API key는 거부합니다.
- iOS/Android 앱 URL scheme과 외부 브라우저 callback 처리가 추가되어 있습니다. Flutter 기본 딥링크는 비활성화하고 Supabase의 경로 제한 및 PKCE 검증을 사용합니다.
- 세션과 PKCE verifier는 flutter_secure_storage로 보관합니다. iOS Keychain은 앱 전용 그룹을 사용하고 위젯 App Group에 토큰을 쓰지 않습니다.
- 앱에 로그인 성공 프로필은 서버에서 `getUser`로 확인한 뒤 표시합니다. 취소/실패 시 로그인 성공으로 표시하지 않습니다.
- 이 설정의 웹 로그인은 지원하지 않습니다. 웹에는 HTTPS callback과 별도 웹 인증 저장 설계가 필요합니다.
- 서로 다른 제공사 계정을 클라이언트에서 이메일 문자열만 비교해 합치지 않습니다. 공급자 계정 연결과 데이터 동기화는 별도 기능입니다.

## 4. 계정 삭제 서버 함수

가입 계정을 앱 안에서 삭제하는 경로로 `supabase/functions/delete-account/index.ts`를 준비했습니다.
실제 계정을 받기 전에 본인 프로젝트에 배포하고 검증해야 합니다.

```sh
supabase link --project-ref <PROJECT_REF>
supabase functions deploy delete-account
```

함수는 Authorization bearer를 서버에서 확인해 **현재 사용자 자신의** Auth 계정만 삭제합니다.
Service-role key는 서버 환경에만 있습니다. 요청 JSON의 임의 user ID는 사용하지 않습니다.
Apple 연결 계정은 Apple refresh token을 먼저 폐기합니다. 다음 서버 secrets가 필요합니다.

- `APPLE_SERVICE_ID`: Apple 공급자의 Services ID
- `APPLE_CLIENT_SECRET`: 현재 유효한 Apple Client Secret

비밀값은 Dashboard의 Edge Function Secrets 등 안전한 경로로 입력합니다. 명령행 인수,
Git, 채팅에 붙여넣지 않습니다. Apple 토큰이 없으면 Apple로 다시 로그인하도록 안내합니다.
앱에서 provider refresh token은 해당 사용자가 Apple 로그인을 시작한 경우에만 별도 보안
저장하고 로그아웃 시 지웁니다. 제공사의 실제 토큰 반환/폐기까지 실계정으로 검증해야 합니다.
함수의 HTTP 반환 실패 시 앱은 탈퇴가 완료된 것으로 표시하지 않습니다.

## 검증 범위 / 활성화 전 남은 일

로컬 테스트는 provider 매핑, 구성 오류/비밀키 차단, PKCE callback 경로, 로그인 취소,
세션 검증·만료·로그아웃 경합, 프로필 누락, 삭제 실패 UI를 검증합니다. iOS에서 보안
저장소 실제 읽기/쓰기와 callback 등록·화면 빌드도 확인합니다.

실제 세 제공사 인증 및 서버 함수의 운영 검증은 아직 불가능합니다. 개발자 앱 등록,
Supabase 공급자 설정, Apple 멤버십/Services ID, Google·Kakao 동의 화면, callback 성공·취소,
재실행·토큰 갱신·로그아웃·회원탈퇴를 본인 실계정으로 검증한 뒤 공개 활성화합니다.
이번 작업에서 외부 계정을 만들거나 유료 플랜을 가입/배포한 것은 아닙니다.
