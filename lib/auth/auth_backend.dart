import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_config.dart';
import 'secure_auth_storage.dart';

class SignedInAccount {
  const SignedInAccount({
    required this.id,
    required this.name,
    this.email,
    this.providers = const [],
  });
  final String id, name;
  final String? email;
  final List<String> providers;
  factory SignedInAccount.fromUser(User user) {
    final meta = user.userMetadata ?? {};
    String? usable(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    final name =
        usable(meta['full_name']) ??
        usable(meta['name']) ??
        usable(meta['nickname']) ??
        'AIOS 사용자';
    return SignedInAccount(
      id: user.id,
      name: name,
      email: usable(user.email),
      providers:
          user.identities?.map((identity) => identity.provider).toList() ??
          const [],
    );
  }
}

abstract class AuthBackend {
  bool get hasSession;
  Stream<bool> get sessionChanges;
  Future<SignedInAccount?> verifySession();
  Future<bool> startSignIn(SocialProvider provider);
  Future<void> signOut();
  Future<void> deleteAccount();
}

class SupabaseAuthBackend implements AuthBackend {
  SupabaseAuthBackend(this.client, this.config, this.storage);
  final SupabaseClient client;
  final AuthConfig config;
  final SecureAuthStorage storage;
  SocialProvider? _lastRequestedProvider;
  @override
  bool get hasSession => client.auth.currentSession != null;
  @override
  Stream<bool> get sessionChanges =>
      client.auth.onAuthStateChange.map((event) => event.session != null);
  @override
  Future<SignedInAccount?> verifySession() async {
    if (!hasSession) return null;
    if (client.auth.currentSession!.isExpired) {
      await client.auth.refreshSession();
    }
    final user = (await client.auth.getUser()).user;
    if (user == null) return null;
    final session = client.auth.currentSession;
    if (_lastRequestedProvider == SocialProvider.apple &&
        session?.providerRefreshToken?.isNotEmpty == true) {
      await storage.rememberAppleToken(user.id, session!.providerRefreshToken!);
    }
    return SignedInAccount.fromUser(user);
  }

  @override
  Future<bool> startSignIn(SocialProvider provider) {
    _lastRequestedProvider = provider;
    return client.auth.signInWithOAuth(
      OAuthProvider(provider.id),
      redirectTo: config.redirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  @override
  Future<void> signOut() async {
    final userId = client.auth.currentUser?.id;
    // Clear only the session on this device. Local schedule/ledger data is independent.
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } finally {
      if (userId != null) await storage.clearAppleToken(userId);
    }
  }

  @override
  Future<void> deleteAccount() async {
    final user = (await client.auth.getUser()).user;
    if (user == null) throw const AuthException('로그인이 필요해요.');
    final token = await storage.appleToken(user.id);
    final result = await client.functions.invoke(
      'delete-account',
      body: {'apple_refresh_token': ?token},
    );
    if (result.status != 200 ||
        result.data is! Map ||
        result.data['deleted'] != true) {
      throw const AuthException('계정을 삭제하지 못했어요.');
    }
    await signOut();
  }
}
