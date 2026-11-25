import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Session and PKCE verifier both use OS-protected storage, never SQLite.
class SecureAuthStorage extends LocalStorage implements GotrueAsyncStorage {
  const SecureAuthStorage(this.namespace, {FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          );
  final String namespace;
  final FlutterSecureStorage _storage;
  String get _sessionKey => '$namespace.session';
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async =>
      await _storage.containsKey(key: _sessionKey);
  @override
  Future<String?> accessToken() => _storage.read(key: _sessionKey);
  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _sessionKey, value: persistSessionString);
  @override
  Future<void> removePersistedSession() => _storage.delete(key: _sessionKey);
  @override
  Future<String?> getItem({required String key}) =>
      _storage.read(key: '$namespace.pkce.$key');
  @override
  Future<void> setItem({required String key, required String value}) =>
      _storage.write(key: '$namespace.pkce.$key', value: value);
  @override
  Future<void> removeItem({required String key}) =>
      _storage.delete(key: '$namespace.pkce.$key');
  Future<void> rememberAppleToken(String userId, String token) =>
      _storage.write(key: '$namespace.apple.$userId', value: token);
  Future<String?> appleToken(String userId) =>
      _storage.read(key: '$namespace.apple.$userId');
  Future<void> clearAppleToken(String userId) =>
      _storage.delete(key: '$namespace.apple.$userId');
}
