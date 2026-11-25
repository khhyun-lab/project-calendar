import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:today_schedule/auth/auth_config.dart';
import 'package:today_schedule/auth/auth_backend.dart';
import 'package:today_schedule/auth/auth_store.dart';
import 'package:today_schedule/widgets/account_section.dart';

const configured = AuthConfig(
  url: 'https://test-project.supabase.co',
  publishableKey: 'sb_publishable_test_key_not_a_real_credential',
);
const account = SignedInAccount(
  id: 'test-user',
  name: '테스트 사용자',
  email: 'test@example.test',
  providers: ['google'],
);

class FakeAuthBackend implements AuthBackend {
  final events = StreamController<bool>.broadcast(sync: true);
  SocialProvider? launched;
  bool session = false, launchWorks = true, deletionFails = false;
  SignedInAccount? verified;
  Object? verifyError;
  Completer<SignedInAccount?>? delayed;
  @override
  bool get hasSession => session;
  @override
  Stream<bool> get sessionChanges => events.stream;
  @override
  Future<SignedInAccount?> verifySession() async {
    if (verifyError != null) throw verifyError!;
    return delayed == null ? verified : delayed!.future;
  }

  @override
  Future<bool> startSignIn(SocialProvider provider) async {
    launched = provider;
    return launchWorks;
  }

  @override
  Future<void> signOut() async {
    session = false;
    verified = null;
    events.add(false);
  }

  @override
  Future<void> deleteAccount() async {
    if (deletionFails) throw StateError('failed');
    await signOut();
  }
}

class MemoryPkceStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

void main() {
  test(
    'Supabase SDK generates PKCE authorization URLs for all three providers',
    () async {
      final storage = MemoryPkceStorage();
      final client = SupabaseClient(
        configured.url,
        configured.publishableKey,
        authOptions: AuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          autoRefreshToken: false,
          pkceAsyncStorage: storage,
        ),
      );
      try {
        for (final provider in SocialProvider.values) {
          final response = await client.auth.getOAuthSignInUrl(
            provider: OAuthProvider(provider.id),
            redirectTo: configured.redirectUrl,
          );
          final uri = Uri.parse(response.url);
          expect(uri.host, 'test-project.supabase.co');
          expect(uri.path, '/auth/v1/authorize');
          expect(uri.queryParameters['provider'], provider.id);
          expect(uri.queryParameters['redirect_to'], configured.redirectUrl);
          expect(
            uri.queryParameters['code_challenge_method']?.toLowerCase(),
            's256',
          );
          expect(uri.queryParameters['code_challenge'], isNotEmpty);
          expect(storage.values, isNotEmpty);
        }
      } finally {
        await client.dispose();
      }
    },
  );
  test('only public client configuration is accepted; service-role and secret keys are refused', () {
    expect(configured.configured, isTrue);
    expect(const AuthConfig().configured, isFalse);
    String jwt(String role) =>
        'header.${base64Url.encode(utf8.encode(jsonEncode({'role': role}))).replaceAll('=', '')}.signature';
    expect(AuthConfig.isPublicKey(jwt('anon')), isTrue);
    expect(AuthConfig.isPublicKey(jwt('service_role')), isFalse);
    expect(AuthConfig.isPublicKey('sb_secret_do_not_ship'), isFalse);
    expect(
      const AuthConfig(
        url: 'http://test.supabase.co',
        publishableKey: 'sb_publishable_test_key_not_a_real_credential',
      ).configured,
      isFalse,
    );
  });
  test('PKCE callbacks accept only the exact app route and reject implicit tokens or duplicate codes', () {
    expect(
      configured.acceptsCallback(
        Uri.parse('aios-auth://login/callback?code=code'),
      ),
      isTrue,
    );
    expect(
      configured.acceptsCallback(
        Uri.parse('aios-auth://login/callback?error=access_denied'),
      ),
      isTrue,
    );
    for (final uri in [
      'other://login/callback?code=x',
      'aios-auth://evil/callback?code=x',
      'aios-auth://login/elsewhere?code=x',
      'aios-auth://login/callback?code=a&code=b',
      'aios-auth://login/callback#access_token=token',
      'aios-auth://login/callback?access_token=token',
      'aios-auth://login/callback?code=',
    ]) {
      expect(configured.acceptsCallback(Uri.parse(uri)), isFalse, reason: uri);
    }
  });
  for (final provider in SocialProvider.values) {
    test(
      '${provider.label} launches its real provider binding; a browser launch never counts as login',
      () async {
        final backend = FakeAuthBackend();
        final auth = AuthStore(config: configured, backend: backend);
        addTearDown(() async {
          auth.dispose();
          await backend.events.close();
        });
        auth.attach();
        await auth.signIn(provider);
        expect(backend.launched, provider);
        expect(auth.account, isNull);
        expect(auth.pendingProvider, provider);
        backend.session = true;
        backend.verified = account;
        backend.events.add(true);
        await Future<void>.delayed(Duration.zero);
        expect(auth.account, account);
        expect(auth.pendingProvider, isNull);
        expect(provider.id, provider.name);
      },
    );
  }
  test(
    'cancelled login remains guest and a failed launch can be retried',
    () async {
      final backend = FakeAuthBackend()..launchWorks = false;
      final auth = AuthStore(config: configured, backend: backend);
      addTearDown(auth.dispose);
      await auth.signIn(SocialProvider.google);
      expect(auth.account, isNull);
      expect(auth.error, isNotNull);
      expect(auth.busy, isFalse);
      backend.launchWorks = true;
      await auth.signIn(SocialProvider.kakao);
      expect(auth.pendingProvider, SocialProvider.kakao);
      auth.cancelPending();
      expect(auth.pendingProvider, isNull);
      expect(auth.account, isNull);
    },
  );
  test(
    'a late verification cannot restore an account after sign-out',
    () async {
      final backend = FakeAuthBackend()
        ..session = true
        ..delayed = Completer();
      final auth = AuthStore(config: configured, backend: backend);
      addTearDown(auth.dispose);
      final pending = auth.verify();
      await auth.signOut();
      backend.delayed!.complete(account);
      await pending;
      expect(auth.account, isNull);
      expect(auth.busy, isFalse);
    },
  );
  test(
    'revoked sessions clear; network failures do not delete the saved session',
    () async {
      final backend = FakeAuthBackend()
        ..session = true
        ..verifyError = const AuthException('revoked', statusCode: '401');
      final auth = AuthStore(config: configured, backend: backend);
      addTearDown(auth.dispose);
      await auth.verify();
      expect(backend.hasSession, isFalse);
      expect(auth.account, isNull);
      backend.session = true;
      backend.verifyError = StateError('offline');
      await auth.verify();
      expect(backend.hasSession, isTrue);
      expect(auth.account, isNull);
      backend.verifyError = null;
      backend.verified = account;
      await auth.verify();
      expect(auth.account, account);
    },
  );
  test('missing profile/email is supported and deletion failures never pretend success', () async {
    final user = User(
      id: 'id',
      appMetadata: {},
      userMetadata: {},
      aud: 'authenticated',
      createdAt: '2026-10-31T00:00:00Z',
    );
    final parsed = SignedInAccount.fromUser(user);
    expect(parsed.name, 'AIOS 사용자');
    expect(parsed.email, isNull);
    final backend = FakeAuthBackend()
      ..session = true
      ..verified = account
      ..deletionFails = true;
    final auth = AuthStore(config: configured, backend: backend);
    addTearDown(auth.dispose);
    await auth.verify();
    expect(await auth.deleteAccount(), isFalse);
    expect(auth.account, account);
    backend.deletionFails = false;
    expect(await auth.deleteAccount(), isTrue);
    expect(auth.account, isNull);
  });
  testWidgets(
    'all three buttons are visible but unconfigured credentials cannot launch a fake login',
    (tester) async {
      final auth = AuthStore(config: const AuthConfig());
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AccountSection(auth: auth)),
          ),
        ),
      );
      for (final provider in SocialProvider.values) {
        final button = tester.widget<FilledButton>(
          find.byKey(ValueKey('sso-${provider.name}')),
        );
        expect(button.onPressed, isNull);
      }
      expect(find.textContaining('로그인 서비스 준비'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'profile, logout and provider buttons remain readable at compact size',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = FakeAuthBackend()
        ..session = true
        ..verified = account;
      final auth = AuthStore(config: configured, backend: backend);
      addTearDown(auth.dispose);
      await auth.verify();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(child: AccountSection(auth: auth)),
          ),
        ),
      );
      expect(find.text('테스트 사용자'), findsOneWidget);
      await tester.tap(find.text('로그아웃'));
      await tester.pumpAndSettle();
      for (final provider in SocialProvider.values) {
        expect(find.byKey(ValueKey('sso-${provider.name}')), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );
}
