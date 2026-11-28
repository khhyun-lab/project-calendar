import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_config.dart';
import 'auth_backend.dart';
import 'secure_auth_storage.dart';

class AuthStore extends ChangeNotifier {
  AuthStore({required this.config, this.backend, this.startupError});
  static AuthStore instance = AuthStore(config: const AuthConfig());
  final AuthConfig config;
  final AuthBackend? backend;
  final String? startupError;
  SignedInAccount? account;
  SocialProvider? pendingProvider;
  bool checking = false, working = false;
  String? error;
  StreamSubscription<bool>? _subscription;
  Timer? _loginTimer;

  /// Lets cloud sync upload pending edits before the session ends.
  Future<void> Function()? beforeSignOut;
  Future<void> Function()? afterAccountDeleted;
  bool _disposed = false;
  int _revision = 0;
  bool get available => config.configured && backend != null;
  bool canUse(SocialProvider provider) =>
      available && config.enabledProviders.contains(provider);
  bool get busy => working || checking || pendingProvider != null;
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  static Future<AuthStore> bootstrap(AuthConfig config) async {
    if (!config.configured) return AuthStore(config: config);
    if (kIsWeb) {
      return AuthStore(config: config, startupError: '모바일 앱에서 로그인해 주세요.');
    }
    try {
      final storage = SecureAuthStorage(
        'aios.auth.${Uri.parse(config.url).host}',
      );
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.publishableKey,
        debug: false,
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          localStorage: storage,
          pkceAsyncStorage: storage,
          detectSessionInUriPredicate: config.acceptsCallback,
        ),
      );
      final store = AuthStore(
        config: config,
        backend: SupabaseAuthBackend(Supabase.instance.client, config, storage),
      );
      store.attach();
      return store;
    } catch (_) {
      return AuthStore(
        config: config,
        startupError: '로그인 서비스를 시작하지 못했어요. 앱을 다시 실행해 주세요.',
      );
    }
  }

  void attach() {
    _subscription ??= backend?.sessionChanges.listen(
      (hasSession) {
        if (hasSession) {
          unawaited(verify());
        } else {
          ++_revision;
          account = null;
          checking = false;
          _endLogin();
          _changed();
        }
      },
      onError: (Object _) {
        _endLogin();
        error = '로그인을 완료하지 못했어요. 다시 시도해 주세요.';
        _changed();
      },
    );
    unawaited(verify());
  }

  Future<void> verify() async {
    if (!available || working) return;
    final revision = ++_revision;
    if (!backend!.hasSession) {
      account = null;
      checking = false;
      _changed();
      return;
    }
    checking = true;
    _changed();
    try {
      final verified = await backend!.verifySession();
      if (_disposed || revision != _revision) return;
      account = verified;
      error = null;
      _endLogin();
    } on AuthException catch (e) {
      if (_disposed || revision != _revision) return;
      account = null;
      if (e.statusCode == '401' || e.statusCode == '403') {
        try {
          await backend!.signOut();
        } catch (_) {}
        error = '로그인이 만료됐어요. 다시 로그인해 주세요.';
      } else {
        error = '로그인을 확인하지 못했어요. 연결 상태를 확인해 주세요.';
      }
      _endLogin();
    } catch (_) {
      if (_disposed || revision != _revision) return;
      account = null;
      error = '로그인을 확인하지 못했어요. 연결 상태를 확인해 주세요.';
      _endLogin();
    } finally {
      if (revision == _revision) {
        checking = false;
        _changed();
      }
    }
  }

  Future<void> signIn(SocialProvider provider) async {
    if (!canUse(provider) || busy) return;
    error = null;
    pendingProvider = provider;
    _changed();
    // Opening a browser isn't a successful login. Only a verified callback is.
    try {
      final launched = await backend!.startSignIn(provider);
      if (_disposed || pendingProvider == null) return;
      if (!launched) {
        _endLogin();
        error = '로그인 화면을 열지 못했어요.';
      } else {
        _loginTimer?.cancel();
        _loginTimer = Timer(const Duration(minutes: 3), () {
          _endLogin();
          error = '로그인이 완료되지 않았어요. 다시 시도해 주세요.';
          _changed();
        });
      }
    } catch (_) {
      _endLogin();
      error = '로그인 화면을 열지 못했어요. 다시 시도해 주세요.';
    }
    _changed();
  }

  void cancelPending() {
    _endLogin();
    _changed();
  }

  void _endLogin() {
    pendingProvider = null;
    _loginTimer?.cancel();
    _loginTimer = null;
  }

  Future<bool> signOut() async {
    if (!available || working) return false;
    ++_revision;
    working = true;
    _endLogin();
    _changed();
    try {
      try {
        await beforeSignOut?.call();
      } catch (_) {}
      await backend!.signOut();
      account = null;
      error = null;
      return true;
    } catch (_) {
      if (!backend!.hasSession) {
        account = null;
        error = '이 기기에서는 로그아웃했어요. 서버 연결 종료는 다시 확인해 주세요.';
        return true;
      }
      error = '로그아웃하지 못했어요. 다시 시도해 주세요.';
      return false;
    } finally {
      working = false;
      checking = false;
      _changed();
    }
  }

  Future<bool> deleteAccount() async {
    if (!available || working || account == null) return false;
    ++_revision;
    working = true;
    _changed();
    try {
      await backend!.deleteAccount();
      account = null;
      error = null;
      try {
        await afterAccountDeleted?.call();
      } catch (_) {}
      return true;
    } catch (_) {
      error = '계정을 삭제하지 못했어요. Apple로 가입했다면 Apple로 다시 로그인한 뒤 시도해 주세요.';
      return false;
    } finally {
      working = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _loginTimer?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
