import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/ledger_entry.dart';
import '../stores/ledger_store.dart';
import '../widgets/app_glass.dart';
import '../widgets/ledger_entry_sheet.dart';
import '../widgets/payment_notification_sheet.dart';
import '../stores/schedule_store.dart';
import '../features/event_spending/event_spending_screen.dart';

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
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    WidgetsBinding.instance.addObserver(this);
  }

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

  void _move(int offset) =>
      setState(() => _month = DateTime(_month.year, _month.month + offset));
  Future<void> _edit([LedgerEntry? entry]) async {
    final now = DateTime.now();
    final day = now.year == _month.year && now.month == _month.month
        ? now
        : _month;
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

  Widget _total(String label, int value, Color color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF747B87)),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            LedgerEntry.money(value),
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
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
          .where((entry) => _filter == null || entry.kind == _filter)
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
                Tooltip(
                  message: '결제 알림 가져오기',
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('ledger-payment-automation'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: store.loading
                        ? null
                        : () => PaymentNotificationSheet.show(
                            context,
                            store,
                            schedules: widget.schedules?.schedules ?? [],
                          ),
                    icon: Badge(
                      isLabelVisible: store.inbox.isNotEmpty,
                      label: Text('${store.inbox.length}'),
                      child: const Icon(CupertinoIcons.bolt, size: 18),
                    ),
                    label: const Text('자동화', maxLines: 1, softWrap: false),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const ValueKey('ledger-add'),
                  tooltip: '가계부 내역 추가',
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF007AFF),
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
            const SizedBox(height: 20),
            AppContentSurface(
              radius: 12,
              padding: const EdgeInsets.all(22),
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
                  const SizedBox(height: 18),
                  const Text(
                    '이번 달 수입 − 지출',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Color(0xFF747B87)),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      LedgerEntry.money(income - expense),
                      key: const ValueKey('ledger-balance'),
                      style: const TextStyle(
                        fontSize: 33,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                        color: Color(0xFF202632),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  const Divider(height: 1, color: Color(0xFFEEF0F4)),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      _total('수입', income, const Color(0xFF007AFF)),
                      const SizedBox(width: 20),
                      _total('지출', expense, const Color(0xFFE5484D)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            AppContentSurface(
              padding: EdgeInsets.zero,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                  key: const ValueKey('event-spending-open'),
                  leading: const Icon(
                    CupertinoIcons.calendar,
                    color: Color(0xFF007AFF),
                  ),
                  title: const Text(
                    '일정별 지출',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    '일정별로 쓴 돈',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EventSpendingScreen(
                        ledger: widget.store,
                        schedules: widget.schedules,
                        month: _month,
                      ),
                    ),
                  ),
                ),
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
                Text(
                  '${entries.length}건',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF747B87),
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
                      all.isEmpty ? '이번 달 내역 없음' : '이 분류의 내역 없음',
                      style: const TextStyle(
                        fontSize: 15,
                        color: Color(0xFFA1A1A6),
                      ),
                    ),
                    if (all.isEmpty)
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
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF747B87),
                  ),
                ),
              ),
              AppContentSurface(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < group.value.length; i++) ...[
                      if (i > 0)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 18),
                          child: Divider(height: 1, color: Color(0xFFF0F0F3)),
                        ),
                      _entryRow(group.value[i]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 14),
            const Text(
              '내역은 이 기기에 저장돼요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF8E95A1)),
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
                  ? const Color(0xFFEAF2FF)
                  : const Color(0xFFF0F2F6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _icon(entry.category),
              size: 20,
              color: entry.kind == LedgerKind.income
                  ? const Color(0xFF007AFF)
                  : const Color(0xFF606E83),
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
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF747B87),
                  ),
                ),
                if (entry.scheduleId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '일정 · ${entry.scheduleTitle ?? '연결된 일정'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF007AFF),
                      ),
                    ),
                  ),
                if (entry.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      entry.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF747B87),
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
                    ? const Color(0xFF007AFF)
                    : const Color(0xFF292D35),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
