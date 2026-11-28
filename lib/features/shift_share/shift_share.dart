import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/schedule.dart';
import '../../theme/app_style.dart';
import '../../widgets/day_dial.dart';
import '../../widgets/schedule_list.dart' show isOffShift;

const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

/// The shift that starts on each day of [month].
Map<int, Schedule> shiftsByDay(DateTime month, Iterable<Schedule> schedules) {
  final out = <int, Schedule>{};
  for (final s in schedules) {
    if (!s.isShift) continue;
    final t = s.startTime;
    if (t.year == month.year && t.month == month.month) out[t.day] = s;
  }
  return out;
}

String shiftLabel(Schedule s) {
  final text = s.displayText?.trim();
  return text == null || text.isEmpty ? s.title : text;
}

/// Plain text that reads well in a chat message.
String shiftShareText(DateTime month, Iterable<Schedule> schedules) {
  final byDay = shiftsByDay(month, schedules);
  final lines = ['${month.year}년 ${month.month}월 근무표'];
  for (final day in byDay.keys.toList()..sort()) {
    final s = byDay[day]!;
    final weekday =
        _weekdays[DateTime(month.year, month.month, day).weekday % 7];
    final hours = isOffShift(s)
        ? ''
        : ' ${DayDial.rangeText(s, DateTime(month.year, month.month, day))}';
    lines.add('$day($weekday) ${s.title}$hours');
  }
  if (byDay.isEmpty) lines.add('등록된 근무가 없어요.');
  return lines.join('\n');
}

/// Light-only card so the image looks the same in every chat app.
class ShiftShareCard extends StatelessWidget {
  const ShiftShareCard({
    super.key,
    required this.month,
    required this.schedules,
  });
  final DateTime month;
  final List<Schedule> schedules;

  static const _ink = Color(0xFF1C1C1E);
  static const _muted = Color(0xFF8E8E93);

  @override
  Widget build(BuildContext context) {
    final byDay = shiftsByDay(month, schedules);
    final first = DateTime(month.year, month.month, 1).weekday % 7;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final cells = ((first + days + 6) ~/ 7) * 7;
    final counts = <String, (int, Color)>{};
    for (final s in byDay.values) {
      final c = counts[s.title];
      counts[s.title] = ((c?.$1 ?? 0) + 1, s.color);
    }
    return Container(
      width: 360,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
      child: DefaultTextStyle(
        style: const TextStyle(color: _ink, decoration: TextDecoration.none),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${month.year}년 ${month.month}월 근무',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Text(
                      _weekdays[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: i == 0
                            ? const Color(0xFFFF3B30)
                            : i == 6
                            ? const Color(0xFF007AFF)
                            : _muted,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (var row = 0; row < cells ~/ 7; row++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _cell(row * 7 + col - first + 1, days, byDay),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final e in counts.entries)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: e.value.$2,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${e.key} ${e.value.$1}일',
                        style: const TextStyle(fontSize: 12, color: _ink),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
            const Align(
              alignment: Alignment.centerRight,
              child: Text(
                'AIOS 근무표',
                style: TextStyle(fontSize: 11, color: _muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(int day, int days, Map<int, Schedule> byDay) {
    if (day < 1 || day > days) return const SizedBox(height: 50);
    final s = byDay[day];
    final weekday = DateTime(month.year, month.month, day).weekday % 7;
    return SizedBox(
      height: 50,
      child: Column(
        children: [
          Text(
            '$day',
            style: TextStyle(
              fontSize: 12,
              color: weekday == 0
                  ? const Color(0xFFFF3B30)
                  : weekday == 6
                  ? const Color(0xFF007AFF)
                  : _ink,
            ),
          ),
          const SizedBox(height: 3),
          if (s != null)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              width: double.infinity,
              decoration: BoxDecoration(
                color: s.color,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                shiftLabel(s),
                maxLines: 1,
                overflow: TextOverflow.clip,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: s.color.computeLuminance() > 0.5 ? _ink : Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

typedef ShareAction = Future<void> Function(ShareParams params);

/// Preview with "share as image" and "share as text".
class ShiftShareSheet extends StatefulWidget {
  const ShiftShareSheet({
    super.key,
    required this.month,
    required this.schedules,
    this.share,
  });
  final DateTime month;
  final List<Schedule> schedules;

  /// Replaced in tests; defaults to the system share sheet.
  final ShareAction? share;

  static Future<void> show(
    BuildContext context,
    DateTime month,
    List<Schedule> schedules, {
    ShareAction? share,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.groupedBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
    ),
    builder: (_) =>
        ShiftShareSheet(month: month, schedules: schedules, share: share),
  );

  @override
  State<ShiftShareSheet> createState() => _ShiftShareSheetState();
}

class _ShiftShareSheetState extends State<ShiftShareSheet> {
  final _card = GlobalKey();
  bool _busy = false;

  Rect? _origin() {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _send(ShareParams params) async {
    final share =
        widget.share ??
        (p) async {
          await SharePlus.instance.share(p);
        };
    await share(params);
  }

  Future<void> _shareImage() async {
    setState(() => _busy = true);
    try {
      final boundary =
          _card.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/aios_shift_${widget.month.year}_${widget.month.month}.png',
      );
      await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      await _send(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          sharePositionOrigin: _origin(),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('이미지를 만들지 못했어요. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareText() => _send(
    ShareParams(
      text: shiftShareText(widget.month, widget.schedules),
      sharePositionOrigin: _origin(),
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 52,
          child: Row(
            children: [
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: () => Navigator.pop(context),
                child: const Text('닫기'),
              ),
              Expanded(
                child: Text(
                  '근무표 공유',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label,
                  ),
                ),
              ),
              const SizedBox(width: 72),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _card,
                    child: ShiftShareCard(
                      month: widget.month,
                      schedules: widget.schedules,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('share-text'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: _busy ? null : _shareText,
                  child: const Text('텍스트로 공유'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('share-image'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: AppColors.accent,
                  ),
                  onPressed: _busy ? null : _shareImage,
                  child: _busy
                      ? const CupertinoActivityIndicator(color: Colors.white)
                      : const Text('이미지로 공유'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
