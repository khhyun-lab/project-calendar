import 'dart:convert';

enum SocialProvider {
  google('Google', 'google'),
  apple('Apple', 'apple'),
  kakao('카카오', 'kakao');

  const SocialProvider(this.label, this.id);
  final String label, id;
}

class AuthConfig {
  const AuthConfig({
    this.url = '',
    this.publishableKey = '',
    this.redirectUrl = 'aios-auth://login/callback',
    this.enabledProviders = const {
      SocialProvider.google,
      SocialProvider.apple,
      SocialProvider.kakao,
    },
  });
  final String url, publishableKey, redirectUrl;
  final Set<SocialProvider> enabledProviders;
  factory AuthConfig.environment() => AuthConfig(
    url: const String.fromEnvironment('SUPABASE_URL'),
    publishableKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    redirectUrl: const String.fromEnvironment(
      'AUTH_REDIRECT_URL',
      defaultValue: 'aios-auth://login/callback',
    ),
    enabledProviders: SocialProvider.values
        .where(
          (p) => const String.fromEnvironment(
            'AUTH_PROVIDERS',
            defaultValue: 'google,apple,kakao',
          ).split(',').map((s) => s.trim()).contains(p.name),
        )
        .toSet(),
  );
  bool get configured {
    final uri = Uri.tryParse(url);
    final redirect = Uri.tryParse(redirectUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        isPublicKey(publishableKey) &&
        redirect != null &&
        redirect.scheme == 'aios-auth' &&
        redirect.host == 'login' &&
        redirect.path == '/callback' &&
        redirect.query.isEmpty &&
        redirect.fragment.isEmpty;
  }

  // A service-role/secret key must never be compiled into a mobile application.
  static bool isPublicKey(String key) {
    if (key.startsWith('sb_publishable_') && key.length > 25) return true;
    try {
      final pieces = key.split('.');
      if (pieces.length != 3) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(pieces[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }

  bool acceptsCallback(Uri uri) {
    final expected = Uri.tryParse(redirectUrl);
    if (expected == null ||
        uri.scheme != expected.scheme ||
        uri.host != expected.host ||
        uri.path != expected.path ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return false;
    }
    try {
      final query = uri.queryParametersAll;
      final fragments = Uri.splitQueryString(uri.fragment);
      if (fragments.containsKey('access_token') ||
          query.containsKey('access_token')) {
        return false;
      }
      return (query['code']?.length == 1 && query['code']!.single.isNotEmpty) ||
          query.containsKey('error') ||
          fragments.containsKey('error');
    } catch (_) {
      return false;
    }
  }
}
