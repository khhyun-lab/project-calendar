import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/ledger_entry.dart';
import '../../stores/ledger_store.dart';
import '../../stores/schedule_store.dart';
import '../../widgets/app_glass.dart';
import '../../widgets/ledger_entry_sheet.dart';
import 'event_spending.dart';
import '../../theme/app_style.dart';

class EventSpendingScreen extends StatefulWidget {
  const EventSpendingScreen({
    super.key,
    required this.ledger,
    this.schedules,
    required this.month,
  });
  final LedgerStore ledger;
  final ScheduleStore? schedules;
  final DateTime month;
  @override
  State<EventSpendingScreen> createState() => _EventSpendingScreenState();
}

class _EventSpendingScreenState extends State<EventSpendingScreen> {
  late DateTime month = widget.month;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppBackdrop.backgroundColor,
    appBar: AppBar(title: const Text('일정별 지출')),
    body: AnimatedBuilder(
      animation: widget.ledger,
      builder: (context, _) {
        final report = EventSpendingReport(widget.ledger.entries, month);
        final change = report.linked - report.previousLinked;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => setState(
                    () => month = DateTime(month.year, month.month - 1),
                  ),
                  icon: const Icon(CupertinoIcons.chevron_back),
                ),
                Expanded(
                  child: Text(
                    '${month.year}년 ${month.month}월',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(
                    () => month = DateTime(month.year, month.month + 1),
                  ),
                  icon: const Icon(CupertinoIcons.chevron_forward),
                ),
              ],
            ),
            const SizedBox(height: 18),
            AppContentSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '일정에 연결한 지출',
                    style: TextStyle(color: AppColors.secondaryLabel),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    LedgerEntry.money(report.linked),
                    style: const TextStyle(
                      fontSize: 29,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    change == 0
                        ? '지난달과 같아요'
                        : '지난달보다 ${LedgerEntry.money(change.abs())} ${change > 0 ? '늘었어요' : '줄었어요'}',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '연결하지 않은 지출 ${LedgerEntry.money(report.unlinked)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            if (report.groups.isEmpty)
              const AppContentSurface(
                child: Text(
                  '연결된 지출이 없어요. 가계부 내역에서 약속·여행·근무 일정을 선택해 보세요.',
                  style: TextStyle(height: 1.5),
                ),
              ),
            for (final group in report.groups)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppContentSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        group.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${LedgerEntry.money(group.total)} · ${group.entries.length}건',
                        style: TextStyle(color: AppColors.accent),
                      ),
                      for (final entry in group.entries)
                        Material(
                          color: Colors.transparent,
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${entry.date.month}.${entry.date.day} · ${entry.category}',
                            ),
                            trailing: Text(LedgerEntry.money(entry.amount)),
                            onTap: () => LedgerEntrySheet.show(
                              context,
                              store: widget.ledger,
                              day: entry.date,
                              entry: entry,
                              schedules: widget.schedules?.schedules ?? [],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '해당 월에 기록한 지출만 집계해요. 일정이 여러 달에 걸쳐 있어도 결제 날짜를 기준으로 나눠요.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.secondaryLabel,
              ),
            ),
          ],
        );
      },
    ),
  );
}
