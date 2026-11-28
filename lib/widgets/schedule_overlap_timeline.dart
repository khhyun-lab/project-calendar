import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/schedule.dart';
import '../theme/app_style.dart';

class ScheduleOverlapTimeline extends StatelessWidget {
  const ScheduleOverlapTimeline({
    super.key,
    required this.day,
    required this.schedules,
    required this.selectedId,
    required this.onSelect,
    required this.timeRange,
    this.clock,
  });
  final DateTime day;
  final ValueListenable<DateTime>? clock;
  final List<Schedule> schedules;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final String Function(Schedule) timeRange;
  @override
  Widget build(BuildContext context) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    double fraction(DateTime value) =>
        (value.difference(start).inMicroseconds /
                end.difference(start).inMicroseconds)
            .clamp(0, 1)
            .toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            '하루 일정을 시간순으로 확인하세요.',
            style: TextStyle(fontSize: 12, color: AppColors.secondaryLabel),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              height: 22,
              child: Stack(
                children: [
                  for (final hour in [0, 6, 12, 18, 24])
                    Positioned(
                      left: (constraints.maxWidth * hour / 24 - 14).clamp(
                        0,
                        constraints.maxWidth - 28,
                      ),
                      width: 28,
                      child: Text(
                        hour.toString().padLeft(2, '0'),
                        textAlign: hour == 0
                            ? TextAlign.left
                            : hour == 24
                            ? TextAlign.right
                            : TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.secondaryLabel,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        for (final item in schedules)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('timeline-event-${item.id}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelect(item.id),
                child: Semantics(
                  selected: selectedId == item.id,
                  button: true,
                  label: '${item.title}, ${timeRange(item)}',
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: selectedId == item.id
                          ? item.color.withValues(alpha: .08)
                          : AppColors.fill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selectedId == item.id
                            ? item.color
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 3,
                          children: [
                            Text(
                              item.title,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.label,
                              ),
                            ),
                            Text(
                              timeRange(item),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.secondaryLabel,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final from = fraction(item.startTime),
                                until = fraction(item.effectiveEndTime);
                            return SizedBox(
                              height: 16,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      key: ValueKey(
                                        'timeline-track-${item.id}',
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.fill,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ),
                                  for (final tick in [6, 12, 18])
                                    Positioned(
                                      left: constraints.maxWidth * tick / 24,
                                      top: 0,
                                      bottom: 0,
                                      width: 1,
                                      child: ColoredBox(
                                        color: AppColors.surface,
                                      ),
                                    ),
                                  Positioned(
                                    left: constraints.maxWidth * from,
                                    width: math.min(
                                      math.max(
                                        3.0,
                                        constraints.maxWidth * (until - from),
                                      ),
                                      constraints.maxWidth * (1 - from),
                                    ),
                                    top: 0,
                                    bottom: 0,
                                    child: DecoratedBox(
                                      key: ValueKey('timeline-bar-${item.id}'),
                                      decoration: BoxDecoration(
                                        color: item.color.withValues(
                                          alpha:
                                              selectedId == null ||
                                                  selectedId == item.id
                                              ? .9
                                              : .35,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ),
                                  if (clock != null)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: ValueListenableBuilder<DateTime>(
                                          valueListenable: clock!,
                                          builder: (context, now, _) {
                                            if (!DateUtils.isSameDay(
                                              now,
                                              day,
                                            )) {
                                              return const SizedBox.shrink();
                                            }
                                            return Stack(
                                              children: [
                                                Positioned(
                                                  left:
                                                      (constraints.maxWidth *
                                                              fraction(now))
                                                          .clamp(
                                                            0,
                                                            constraints
                                                                    .maxWidth -
                                                                1.5,
                                                          ),
                                                  top: 0,
                                                  bottom: 0,
                                                  width: 1.5,
                                                  child: ColoredBox(
                                                    color:
                                                        AppColors.destructive,
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
