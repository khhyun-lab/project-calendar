import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/schedule_color.dart';

class ScheduleColorPicker extends StatelessWidget {
  final int? selectedIndex;
  final bool evenlySpaced;
  final ValueChanged<int> onChanged;

  const ScheduleColorPicker({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
    this.evenlySpaced = false,
  });

  @override
  Widget build(BuildContext context) {
    final swatches = List.generate(ScheduleColor.colors.length, (index) {
      final selected = selectedIndex == index;

      return Tooltip(
        message: ScheduleColor.names[index],
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: () => onChanged(index),
          child: Semantics(
            label: '${ScheduleColor.names[index]} 색상',
            selected: selected,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? ScheduleColor.colors[index].withValues(alpha: 0.7)
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              padding: const EdgeInsets.all(3),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: ScheduleColor.colors[index],
                  shape: BoxShape.circle,
                ),
                child: selected
                    ? const Icon(
                        CupertinoIcons.checkmark_alt,
                        color: Colors.white,
                        size: 18,
                      )
                    : null,
              ),
            ),
          ),
        ),
      );
    });
    return evenlySpaced
        ? Row(
            children: [
              for (final swatch in swatches)
                Expanded(child: Center(child: swatch)),
            ],
          )
        : Wrap(spacing: 8, runSpacing: 10, children: swatches);
  }
}
