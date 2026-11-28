import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../auth/auth_config.dart';
import '../auth/auth_store.dart';
import '../sync/cloud_sync.dart';
import '../theme/app_style.dart';

class AccountSection extends StatelessWidget {
  const AccountSection({super.key, required this.auth, this.cloud});
  final AuthStore auth;
  final CloudSync? cloud;

  Future<void> _delete(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AIOS 계정을 삭제할까요?'),
        content: const Text(
          '계정과 서버에 백업된 일정·가계부·설정이 모두 삭제돼요. Google·Apple·카카오 계정 자체는 삭제되지 않아요.\n\n이 기기에 있는 데이터는 남아 있어요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              '계정 삭제',
              style: TextStyle(color: AppColors.destructive),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) await auth.deleteAccount();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([auth, ?_cloud]),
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
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    CupertinoIcons.person_fill,
                    color: AppColors.accent,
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
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.secondaryLabel,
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
              child: Text(
                '계정 삭제',
                style: TextStyle(fontSize: 13, color: AppColors.destructive),
              ),
            ),
          ] else ...[
            const Text(
              'AIOS에 로그인',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            Text(
              '사용할 계정으로 계속하세요.',
              style: TextStyle(fontSize: 14, color: AppColors.secondaryLabel),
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
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.secondaryLabel,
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
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.destructive,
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
          if (auth.account != null && _cloud != null)
            _SyncStatus(cloud: _cloud!)
          else
            Text(
              '로그인하면 일정·가계부·설정이 계정에 백업되고, 같은 계정으로 로그인한 기기끼리 맞춰져요. 로그인하지 않아도 이 기기에서는 그대로 쓸 수 있어요.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.secondaryLabel,
              ),
            ),
        ],
      ),
    ),
  );

  CloudSync? get _cloud => cloud ?? CloudSync.current;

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

class _SyncStatus extends StatelessWidget {
  const _SyncStatus({required this.cloud});
  final CloudSync cloud;

  static String _time(DateTime t) {
    final now = DateTime.now();
    final hm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (DateUtils.isSameDay(t, now)) {
      return now.difference(t).inMinutes < 1 ? '방금' : '오늘 $hm';
    }
    return '${t.month}/${t.day} $hm';
  }

  @override
  Widget build(BuildContext context) {
    final grey = AppColors.secondaryLabel;
    final (icon, color, text) = switch (cloud.status) {
      SyncStatus.syncing => (null, grey, '동기화 중…'),
      SyncStatus.failed => (
        CupertinoIcons.exclamationmark_circle,
        AppColors.destructive,
        cloud.error ?? '동기화하지 못했어요.',
      ),
      _ when cloud.lastSynced != null => (
        CupertinoIcons.checkmark_circle,
        grey,
        '백업됨 · ${_time(cloud.lastSynced!)}',
      ),
      _ => (CupertinoIcons.cloud, grey, '곧 백업해요.'),
    };
    return Row(
      key: const ValueKey('cloud-sync-status'),
      children: [
        SizedBox(
          width: 18,
          child: icon == null
              ? const CupertinoActivityIndicator(radius: 7)
              : Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, color: color)),
        ),
        if (cloud.status == SyncStatus.failed)
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 28),
            onPressed: cloud.syncNow,
            child: const Text('다시 시도', style: TextStyle(fontSize: 13)),
          ),
      ],
    );
  }
}
