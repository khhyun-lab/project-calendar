import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/shift_type.dart';
import '../services/reminders.dart';
import '../stores/shift_type_store.dart';
import '../theme/app_style.dart';

class OnboardingResult {
  const OnboardingResult({
    this.shiftWorker = false,
    this.importCalendar = false,
  });
  final bool shiftWorker;
  final bool importCalendar;
}

/// First launch only: what the app is for, shift work, reminders and the
/// calendar import. Every step can be skipped and changed later in 설정.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.requestPermission, this.types});

  /// Defaults to the system prompt; replaced in tests.
  final Future<bool> Function()? requestPermission;
  final ShiftTypeStore? types;

  static Future<OnboardingResult?> show(BuildContext context) =>
      Navigator.of(context).push<OnboardingResult>(
        CupertinoPageRoute(
          fullscreenDialog: true,
          builder: (_) => const OnboardingScreen(),
        ),
      );

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  bool _shiftWorker = false;
  bool _asking = false;

  static const _steps = 4;

  void _next() {
    if (_step < _steps - 1) {
      setState(() => _step++);
    } else {
      _finish(importCalendar: false);
    }
  }

  void _finish({required bool importCalendar}) => Navigator.pop(
    context,
    OnboardingResult(shiftWorker: _shiftWorker, importCalendar: importCalendar),
  );

  Future<void> _enableReminders() async {
    setState(() => _asking = true);
    try {
      final granted =
          await (widget.requestPermission ??
              LocalNotificationSink.instance.requestPermission)();
      if (granted) {
        final store = ReminderSettingsStore.instance;
        await store.save(store.settings.copyWith(enabled: true));
      }
    } catch (_) {
      // Reminders can be turned on later in 설정.
    }
    if (!mounted) return;
    setState(() => _asking = false);
    _next();
  }

  Widget _title(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 28,
      height: 1.25,
      fontWeight: FontWeight.w700,
      color: AppColors.label,
    ),
  );

  Widget _body(String text) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 17,
        height: 1.45,
        color: AppColors.secondaryLabel,
      ),
    ),
  );

  Widget _point(IconData icon, Color color, String title, String text) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 28, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: AppColors.secondaryLabel,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _choice(String text, bool selected, VoidCallback onTap, Key key) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(
              color: selected ? AppColors.accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(fontSize: 17, color: AppColors.label),
                    ),
                  ),
                  Icon(
                    selected
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                    color: selected
                        ? AppColors.accent
                        : AppColors.tertiaryLabel,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  static String _hm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _hours(ShiftType t) {
    if (t.isOff || t.startTime == null || t.endTime == null) return '쉬는 날';
    return '${_hm(t.startTime!)}–${t.isNextDay ? '다음 날 ' : ''}${_hm(t.endTime!)}';
  }

  List<Widget> _page() => switch (_step) {
    0 => [
      _title('근무와 일정, 지출을\n하루 단위로'),
      const SizedBox(height: 36),
      _point(
        CupertinoIcons.calendar,
        AppColors.accent,
        '근무표',
        '도장 찍듯 입력하거나 근무표 사진 한 장으로 한 달을 채워요.',
      ),
      _point(
        CupertinoIcons.clock,
        const Color(0xFFFF9500),
        '하루 시간표',
        '근무와 일정이 겹치는 시간, 다음 일정까지 남은 시간을 한눈에.',
      ),
      _point(
        CupertinoIcons.creditcard,
        const Color(0xFF34A853),
        '가계부',
        '쓴 돈을 일정과 묶어서 어디에 얼마 썼는지 봐요.',
      ),
    ],
    1 => [
      _title('교대 근무를 하시나요?'),
      _body('근무를 하면 근무표 탭에서 시작할게요.'),
      const SizedBox(height: 28),
      _choice(
        '네, 교대 근무해요',
        _shiftWorker,
        () => setState(() => _shiftWorker = true),
        const ValueKey('onboarding-shift-yes'),
      ),
      _choice(
        '아니요, 일정만 관리해요',
        !_shiftWorker,
        () => setState(() => _shiftWorker = false),
        const ValueKey('onboarding-shift-no'),
      ),
      if (_shiftWorker) ...[
        const SizedBox(height: 18),
        Text(
          '기본 근무 종류',
          style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
        ),
        const SizedBox(height: 8),
        for (final t in (widget.types ?? ShiftTypeStore.instance).types)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: t.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t.name,
                    style: TextStyle(fontSize: 17, color: AppColors.label),
                  ),
                ),
                Text(
                  _hours(t),
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.secondaryLabel,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Text(
          '이름과 시간은 근무표 탭의 근무 종류에서 바꿀 수 있어요.',
          style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
        ),
      ],
    ],
    2 => [
      _title('시작 전에 알려드릴까요?'),
      _body('일정은 10분 전, 근무는 1시간 전에 알려드려요. 시간은 설정에서 바꿀 수 있어요.'),
    ],
    _ => [
      _title('아이폰 캘린더 일정도\n가져올까요?'),
      _body('이미 등록해 둔 일정을 한 번에 가져와요. 나중에 설정에서도 할 수 있어요.'),
    ],
  };

  (String, VoidCallback?) get _primary => switch (_step) {
    0 => ('시작하기', _next),
    1 => ('다음', _next),
    2 => ('알림 켜기', _asking ? null : _enableReminders),
    _ => ('가져오기', () => _finish(importCalendar: true)),
  };

  @override
  Widget build(BuildContext context) {
    final (label, onPressed) = _primary;
    return Scaffold(
      backgroundColor: AppColors.groupedBackground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  const SizedBox(width: 20),
                  for (var i = 0; i < _steps; i++)
                    Container(
                      width: i == _step ? 18 : 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        color: i == _step
                            ? AppColors.accent
                            : AppColors.separator,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  const Spacer(),
                  CupertinoButton(
                    key: const ValueKey('onboarding-skip'),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    onPressed: () => _finish(importCalendar: false),
                    child: Text(
                      '건너뛰기',
                      style: TextStyle(color: AppColors.secondaryLabel),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Column(
                    key: ValueKey(_step),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: _page(),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  key: const ValueKey('onboarding-primary'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.onColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                  ),
                  onPressed: onPressed,
                  child: _asking
                      ? const CupertinoActivityIndicator(color: Colors.white)
                      : Text(
                          label,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: _step >= 2
                  ? CupertinoButton(
                      key: const ValueKey('onboarding-later'),
                      onPressed: _next,
                      child: const Text('나중에'),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
