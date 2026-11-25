import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../auth/auth_config.dart';
import '../auth/auth_store.dart';

class AccountSection extends StatelessWidget {
  const AccountSection({super.key, required this.auth});
  final AuthStore auth;

  Future<void> _delete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AIOS 계정을 삭제할까요?'),
        content: const Text(
          '로그인 계정과 서버의 계정 정보가 삭제돼요. Google·Apple·카카오 계정 자체는 삭제되지 않아요.\n\n현재 기기에 별도로 저장된 일정·가계부는 유지돼요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              '계정 삭제',
              style: TextStyle(color: Color(0xFFBF343A)),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) await auth.deleteAccount();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: auth,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (auth.account case final account?) ...[
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    CupertinoIcons.person_fill,
                    color: Color(0xFF007AFF),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (account.email != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            account.email!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF737780),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: auth.busy ? null : auth.signOut,
              child: const Text('로그아웃'),
            ),
            TextButton(
              onPressed: auth.busy ? null : () => _delete(context),
              child: const Text(
                '계정 삭제',
                style: TextStyle(fontSize: 13, color: Color(0xFFBF343A)),
              ),
            ),
          ] else ...[
            const Text(
              'AIOS에 로그인',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            const Text(
              '사용할 계정으로 계속하세요.',
              style: TextStyle(fontSize: 14, color: Color(0xFF737780)),
            ),
            const SizedBox(height: 20),
            for (final provider in SocialProvider.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _providerButton(provider),
              ),
            if (!auth.available)
              Text(
                auth.startupError ?? '로그인 서비스 준비 중이에요. 로그인 없이도 앱을 사용할 수 있어요.',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: Color(0xFF737780),
                ),
              ),
            if (auth.pendingProvider != null)
              TextButton(
                onPressed: auth.cancelPending,
                child: const Text('로그인 대기 취소'),
              ),
          ],
          if (auth.checking || auth.working)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (auth.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    auth.error!,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: Color(0xFFBF343A),
                    ),
                  ),
                  if (auth.available)
                    TextButton(
                      onPressed: auth.busy ? null : auth.verify,
                      child: const Text('로그인 상태 다시 확인'),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          const Text(
            '일정·가계부는 이 기기에 저장돼요. 로그인만으로 다른 기기와 동기화되지는 않아요.',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: Color(0xFF737780),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _providerButton(SocialProvider provider) {
    final (background, foreground) = switch (provider) {
      SocialProvider.google => (Colors.white, const Color(0xFF1F1F1F)),
      SocialProvider.apple => (const Color(0xFF111111), Colors.white),
      SocialProvider.kakao => (
        const Color(0xFFFEE500),
        const Color(0xFF191919),
      ),
    };
    Widget icon = switch (provider) {
      SocialProvider.google => Image.asset(
        'assets/auth/google-g.png',
        width: 20,
        height: 20,
      ),
      SocialProvider.apple => const Icon(Icons.apple, size: 24),
      SocialProvider.kakao => const Icon(
        CupertinoIcons.chat_bubble_fill,
        size: 20,
      ),
    };
    return SizedBox(
      height: 52,
      child: FilledButton(
        key: ValueKey('sso-${provider.name}'),
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: background.withValues(alpha: 0.5),
          disabledForegroundColor: foreground.withValues(alpha: 0.45),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: provider == SocialProvider.google
                ? const BorderSide(color: Color(0xFFDADCE0))
                : BorderSide.none,
          ),
        ),
        onPressed: auth.canUse(provider) && !auth.busy
            ? () => auth.signIn(provider)
            : null,
        child: Row(
          children: [
            SizedBox(width: 24, child: Center(child: icon)),
            Expanded(
              child: Text(
                '${provider.label}로 로그인',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            SizedBox(
              width: 24,
              child: auth.pendingProvider == provider
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
