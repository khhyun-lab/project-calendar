import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/ledger_entry.dart';
import '../stores/ledger_store.dart';
import '../widgets/app_glass.dart';
import '../widgets/ledger_entry_sheet.dart';
import '../widgets/payment_notification_sheet.dart';
import '../stores/schedule_store.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_style.dart';
import '../auth/auth_store.dart';

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({
    super.key,
    required this.store,
    this.active = true,
    this.schedules,
  });
  final LedgerStore store;
  final bool active;
  final ScheduleStore? schedules;
  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen>
    with WidgetsBindingObserver {
  late DateTime _month;
  LedgerKind? _filter;

  /// Tapping a calendar day narrows the list to it; tapping again shows the
  /// whole month.
  DateTime? _day;

  /// Tells first-time users that card messages can be recorded on their own.
  /// Hidden for good once opened or closed.
  static const tipKey = 'aios.ledger.automation_tip_seen.v1';
  bool _showTip = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    WidgetsBinding.instance.addObserver(this);
    _loadTip();
  }

  Future<void> _loadTip() async {
    try {
      final seen = (await SharedPreferences.getInstance()).getBool(tipKey);
      if (mounted && seen != true) setState(() => _showTip = true);
    } catch (_) {}
  }

  Future<void> _hideTip() async {
    setState(() => _showTip = false);
    try {
      await (await SharedPreferences.getInstance()).setBool(tipKey, true);
    } catch (_) {}
  }

  void _openAutomation() => PaymentNotificationSheet.show(
    context,
    widget.store,
    schedules: widget.schedules?.schedules ?? [],
  );

  @override
  void didUpdateWidget(covariant LedgerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) widget.store.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.active && state == AppLifecycleState.resumed) {
      widget.store.refresh();
    }
  }

  void _move(int offset) => setState(() {
    _month = DateTime(_month.year, _month.month + offset);
    _day = null;
  });
  Future<void> _edit([LedgerEntry? entry]) async {
    final now = DateTime.now();
    final day =
        _day ??
        (now.year == _month.year && now.month == _month.month ? now : _month);
    await LedgerEntrySheet.show(
      context,
      store: widget.store,
      day: day,
      entry: entry,
      schedules: widget.schedules?.schedules ?? [],
    );
  }

  static IconData _icon(String category) => switch (category) {
    '식비' => Icons.restaurant_outlined,
    '카페' => Icons.local_cafe_outlined,
    '교통' => CupertinoIcons.car,
    '쇼핑' => CupertinoIcons.bag,
    '주거' => CupertinoIcons.house,
    '건강' => CupertinoIcons.heart,
    '문화' => CupertinoIcons.ticket,
    '급여' || '용돈' || '부수입' || '환급' => CupertinoIcons.arrow_down_left,
    _ => CupertinoIcons.square_grid_2x2,
  };

  static String _plain(int value) =>
      LedgerEntry.money(value).replaceAll('원', '');

  /// Calendar cells are narrow: from 100,000 on, amounts read in 만 units
  /// ("350만", "12.5만") instead of shrinking past legibility.
  static String _cell(int value) {
    if (value < 100000) return _plain(value);
    final man = value / 10000;
    final text = man >= 100 || man == man.roundToDouble()
        ? _plain(man.round())
        : man.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
    return '$text만';
  }

  Widget _banner({
    required Key key,
    required IconData icon,
    required String text,
    required VoidCallback onTap,
    String? action,
    VoidCallback? onClose,
  }) => Material(
    color: AppColors.accentSoft,
    borderRadius: BorderRadius.circular(AppRadius.card),
    child: InkWell(
      key: key,
      borderRadius: BorderRadius.circular(AppRadius.card),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 6, onClose == null ? 12 : 4, 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  text,
                  style: TextStyle(fontSize: 14, color: AppColors.label),
                ),
              ),
            ),
            if (action != null)
              Text(
                action,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              )
            else
              Icon(
                CupertinoIcons.chevron_right,
                size: 15,
                color: AppColors.accent,
              ),
            if (onClose != null)
              IconButton(
                key: const ValueKey('ledger-automation-tip-close'),
                tooltip: '안내 닫기',
                visualDensity: VisualDensity.compact,
                onPressed: onClose,
                icon: Icon(
                  CupertinoIcons.xmark,
                  size: 14,
                  color: AppColors.secondaryLabel,
                ),
              ),
          ],
        ),
      ),
    ),
  );

  /// Month grid with each day's income (+) and spending (−).
  Widget _calendar(List<LedgerEntry> month) {
    final sums = <int, (int, int)>{};
    for (final e in month) {
      final (inc, exp) = sums[e.date.day] ?? (0, 0);
      sums[e.date.day] = e.kind == LedgerKind.income
          ? (inc + e.amount, exp)
          : (inc, exp + e.amount);
    }
    final lead = DateTime(_month.year, _month.month, 1).weekday % 7;
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final today = DateUtils.dateOnly(DateTime.now());
    final cells = lead + days;
    final rows = (cells + 6) ~/ 7;
    const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
    // Cells are narrow; past this size the amounts would not fit.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Column(
        key: const ValueKey('ledger-calendar'),
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      weekdays[i],
                      style: TextStyle(
                        fontSize: 12,
                        color: i == 0
                            ? AppColors.destructive
                            : AppColors.secondaryLabel,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var r = 0; r < rows; r++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final day = r * 7 + c - lead + 1;
                          if (day < 1 || day > days) {
                            return const SizedBox(height: 54);
                          }
                          final date = DateTime(_month.year, _month.month, day);
                          final (inc, exp) = sums[day] ?? (0, 0);
                          final selected = _day == date;
                          final isToday = date == today;
                          return Padding(
                            padding: const EdgeInsets.all(1.5),
                            child: Material(
                              color: selected
                                  ? AppColors.accentSoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                AppRadius.small,
                              ),
                              child: InkWell(
                                key: ValueKey('ledger-day-$day'),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.small,
                                ),
                                onTap: () => setState(
                                  () => _day = selected ? null : date,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 51,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                      vertical: 3,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$day',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isToday
                                                ? FontWeight.w700
                                                : FontWeight.w400,
                                            color: isToday
                                                ? AppColors.accent
                                                : c == 0
                                                ? AppColors.destructive
                                                : AppColors.label,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        if (inc > 0)
                                          _amount(
                                            '+${_cell(inc)}',
                                            AppColors.accent,
                                          ),
                                        if (exp > 0)
                                          _amount(
                                            '−${_cell(exp)}',
                                            AppColors.destructive,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static Widget _amount(String text, Color color) => SizedBox(
    height: 13,
    width: double.infinity,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
          letterSpacing: -0.3,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final store = widget.store;
      final income = store.total(_month, LedgerKind.income);
      final expense = store.total(_month, LedgerKind.expense);
      final all = store.forMonth(_month);
      final entries = all
          .where(
            (entry) =>
                (_filter == null || entry.kind == _filter) &&
                (_day == null || DateUtils.isSameDay(entry.date, _day)),
          )
          .toList();
      final groups = <DateTime, List<LedgerEntry>>{};
      for (final entry in entries) {
        groups.putIfAbsent(DateUtils.dateOnly(entry.date), () => []).add(entry);
      }
      return RefreshIndicator(
        onRefresh: store.refresh,
        child: ListView(
          key: const PageStorageKey('ledger-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 124),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '가계부',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),
                IconButton.filled(
                  key: const ValueKey('ledger-add'),
                  tooltip: '가계부 내역 추가',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed:
                      store.loading || store.saving || store.error != null
                      ? null
                      : () => _edit(),
                  icon: const Icon(CupertinoIcons.plus, size: 22),
                ),
              ],
            ),
            if (store.inbox.isNotEmpty) ...[
              const SizedBox(height: 14),
              _banner(
                key: const ValueKey('ledger-inbox'),
                icon: CupertinoIcons.exclamationmark_circle,
                text: '확인이 필요한 결제 ${store.inbox.length}건',
                onTap: _openAutomation,
              ),
            ] else if (_showTip) ...[
              const SizedBox(height: 14),
              _banner(
                key: const ValueKey('ledger-automation-tip'),
                icon: CupertinoIcons.bolt,
                text: '카드 결제 문자·알림을 자동으로 기록할 수 있어요',
                action: '설정하기',
                onTap: () {
                  _hideTip();
                  _openAutomation();
                },
                onClose: _hideTip,
              ),
            ],
            const SizedBox(height: 16),
            AppContentSurface(
              radius: 12,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: '가계부 이전 달',
                        onPressed: () => _move(-1),
                        icon: const Icon(CupertinoIcons.chevron_left, size: 18),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            '${_month.year}년 ${_month.month}월',
                            key: const ValueKey('ledger-month'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '가계부 다음 달',
                        onPressed: () => _move(1),
                        icon: const Icon(
                          CupertinoIcons.chevron_right,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text.rich(
                      key: const ValueKey('ledger-totals'),
                      textAlign: TextAlign.center,
                      TextSpan(
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.secondaryLabel,
                        ),
                        children: [
                          const TextSpan(text: '수입 '),
                          TextSpan(
                            text: '+${_plain(income)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.accent,
                            ),
                          ),
                          const TextSpan(text: '   지출 '),
                          TextSpan(
                            text: '−${_plain(expense)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.destructive,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _calendar(all),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: CupertinoSlidingSegmentedControl<int>(
                    groupValue: _filter == null
                        ? 0
                        : _filter == LedgerKind.expense
                        ? 1
                        : 2,
                    children: const {
                      0: Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Text('전체'),
                      ),
                      1: Text('지출'),
                      2: Text('수입'),
                    },
                    onValueChanged: (value) => setState(
                      () => _filter = value == 1
                          ? LedgerKind.expense
                          : value == 2
                          ? LedgerKind.income
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                if (_day case final day?)
                  TextButton.icon(
                    key: const ValueKey('ledger-day-clear'),
                    onPressed: () => setState(() => _day = null),
                    style: TextButton.styleFrom(
                      textStyle: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                      visualDensity: VisualDensity.compact,
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(
                      CupertinoIcons.xmark_circle_fill,
                      size: 15,
                    ),
                    label: Text('${day.month}월 ${day.day}일 ${entries.length}건'),
                  )
                else
                  Text(
                    '${entries.length}건',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryLabel,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (store.loading)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (store.error != null)
              AppContentSurface(
                child: Column(
                  children: [
                    Text(store.error!, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: store.refresh,
                      child: const Text('다시 시도'),
                    ),
                  ],
                ),
              ),
            if (!store.loading && store.error == null && entries.isEmpty)
              AppContentSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 34,
                ),
                child: Column(
                  children: [
                    Text(
                      _day != null
                          ? '${_day!.month}월 ${_day!.day}일 내역 없음'
                          : all.isEmpty
                          ? '이번 달 내역 없음'
                          : '이 분류의 내역 없음',
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.tertiaryLabel,
                      ),
                    ),
                    if (all.isEmpty || _day != null)
                      TextButton(
                        onPressed: () => _edit(),
                        child: const Text('내역 추가'),
                      ),
                  ],
                ),
              ),
            for (final group in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                child: Text(
                  '${group.key.month}월 ${group.key.day}일 · ${['월', '화', '수', '목', '금', '토', '일'][group.key.weekday - 1]}요일',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.secondaryLabel,
                  ),
                ),
              ),
              AppContentSurface(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < group.value.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 18),
                          child: Divider(height: 1, color: AppColors.fill),
                        ),
                      _entryRow(group.value[i]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 14),
            Text(
              AuthStore.instance.account != null
                  ? '내역은 로그인한 계정에 백업돼요.'
                  : '내역은 이 기기에 저장돼요. 로그인하면 계정에 백업돼요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
            ),
          ],
        ),
      );
    },
  );

  Widget _entryRow(LedgerEntry entry) => InkWell(
    key: ValueKey('ledger-row-${entry.id}'),
    borderRadius: BorderRadius.circular(12),
    onTap: widget.store.saving ? null : () => _edit(entry),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: entry.kind == LedgerKind.income
                  ? AppColors.accentSoft
                  : AppColors.fill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _icon(entry.category),
              size: 20,
              color: entry.kind == LedgerKind.income
                  ? AppColors.accent
                  : AppColors.secondaryLabel,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${entry.category} · ${entry.paymentMethod}${entry.source == 'notification_auto'
                      ? ' · 자동'
                      : entry.source == 'notification'
                      ? ' · 알림'
                      : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel,
                  ),
                ),
                if (entry.scheduleId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '일정 · ${entry.scheduleTitle ?? '연결된 일정'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.accent),
                    ),
                  ),
                if (entry.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      entry.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.secondaryLabel,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            fit: FlexFit.tight,
            child: Text(
              '${entry.kind == LedgerKind.income ? '+' : '−'}${LedgerEntry.money(entry.amount)}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: entry.kind == LedgerKind.income
                    ? AppColors.accent
                    : AppColors.label,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
