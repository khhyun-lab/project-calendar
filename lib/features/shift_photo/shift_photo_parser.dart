import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/schedule.dart';
import '../../models/shift_type.dart';

class RosterWord {
  const RosterWord(
    this.text,
    this.x,
    this.y,
    this.width,
    this.height,
    this.confidence,
  );
  factory RosterWord.fromMap(Map<Object?, Object?> item) => RosterWord(
    item['text'] as String,
    (item['x'] as num).toDouble(),
    (item['y'] as num).toDouble(),
    (item['width'] as num).toDouble(),
    (item['height'] as num).toDouble(),
    (item['confidence'] as num).toDouble(),
  );
  final String text;
  final double x, y, width, height, confidence;
  double get cx => x + width / 2;
  double get cy => y + height / 2;
}

class RosterCell {
  RosterCell(this.day, this.code, {this.uncertain = false});
  final int day;
  final String code;
  final bool uncertain;
}

class ShiftPhotoParser {
  static String code(String text) =>
      text.trim().toUpperCase().replaceAll(RegExp(r'[.,]$'), '');
  static List<RosterWord> names(List<RosterWord> words) =>
      words
          .where(
            (w) =>
                w.x < 0.4 &&
                w.text.trim().length >= 2 &&
                !RegExp(r'^[\d\s./년월일]+$').hasMatch(w.text) &&
                !['OFF', '이름', '성명', '근무', '휴무'].contains(code(w.text)),
          )
          .toList()
        ..sort((a, b) => a.cy.compareTo(b.cy));

  /// Finds the row of the saved name (or employee number) among everything
  /// read from the photo. OCR often drops a space, misreads one letter or the
  /// roster masks a letter ("김*지"), so near matches count; the closest wins.
  /// Names split in two ("김 민지") are tried joined with their neighbour.
  static RosterWord? findPerson(List<RosterWord> words, String query) {
    String norm(String t) =>
        t.replaceAll(RegExp(r'[\s·.,:()\[\]]'), '').toUpperCase();
    final target = norm(query);
    if (target.length < 2) return null;
    final candidates = <RosterWord>[];
    final sorted = [...words]..sort((a, b) => a.x.compareTo(b.x));
    for (final (i, w) in sorted.indexed) {
      candidates.add(w);
      for (final next in sorted.skip(i + 1)) {
        if ((next.cy - w.cy).abs() > w.height * 0.5) continue;
        if (next.x - (w.x + w.width) > w.height * 1.5) break;
        candidates.add(
          RosterWord(
            '${w.text}${next.text}',
            w.x,
            w.y,
            next.x + next.width - w.x,
            w.height,
            w.confidence < next.confidence ? w.confidence : next.confidence,
          ),
        );
        break;
      }
    }
    RosterWord? best;
    var bestScore = 1 << 30;
    for (final c in candidates) {
      final text = norm(c.text);
      if (text.isEmpty) continue;
      int score;
      if (text == target) {
        score = 0;
      } else if (text.length >= target.length && text.contains(target)) {
        // "김민지(간호사)" or "12345김민지".
        score = 1 + text.length - target.length;
      } else {
        final distance = _distance(text, target);
        final allowed = target.length <= 3 ? 1 : 2;
        if (distance > allowed) continue;
        score = 10 + distance * 10;
      }
      if (score < bestScore) {
        bestScore = score;
        best = c;
      }
    }
    return best;
  }

  /// Edit distance where a masked letter ("*") matches anything.
  static int _distance(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = [i, ...List<int>.filled(b.length, 0)];
      for (var j = 1; j <= b.length; j++) {
        final same = a[i - 1] == b[j - 1] || a[i - 1] == '*' || b[j - 1] == '*';
        current[j] = [
          previous[j] + 1,
          current[j - 1] + 1,
          previous[j - 1] + (same ? 0 : 1),
        ].reduce((x, y) => x < y ? x : y);
      }
      previous = current;
    }
    return previous[b.length];
  }

  static List<RosterWord> columns(
    List<RosterWord> words,
    RosterWord name,
    DateTime month,
  ) {
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final expanded = <RosterWord>[];
    for (final word in words) {
      final value = int.tryParse(word.text);
      List<int>? run;
      if (value != null && value > lastDay) {
        for (var first = 1; first <= lastDay; first++) {
          var joined = '';
          final parts = <int>[];
          for (
            var day = first;
            day <= lastDay && joined.length < word.text.length;
            day++
          ) {
            parts.add(day);
            joined += '$day';
          }
          if (joined == word.text && parts.length > 1) {
            run = parts;
            break;
          }
        }
      }
      if (run == null) {
        expanded.add(word);
      } else {
        var offset = 0;
        for (final day in run) {
          final length = '$day'.length;
          expanded.add(
            RosterWord(
              '$day',
              word.x + word.width * offset / word.text.length,
              word.y,
              word.width * length / word.text.length,
              word.height,
              word.confidence,
            ),
          );
          offset += length;
        }
      }
    }
    final numbers = expanded.where((w) {
      final n = int.tryParse(w.text);
      return n != null &&
          n > 0 &&
          n <= lastDay &&
          w.cy < name.cy - name.height * 0.5 &&
          w.cx > name.cx;
    }).toList()..sort((a, b) => a.cy.compareTo(b.cy));
    final rows = <List<RosterWord>>[];
    for (final word in numbers) {
      final matching = rows.where(
        (r) =>
            (r.first.cy - word.cy).abs() < math.max(word.height * 0.7, 0.009),
      );
      if (matching.isEmpty) {
        rows.add([word]);
      } else {
        matching.first.add(word);
      }
    }
    // Pick a valid ascending date row. Never invent missing calendar columns.
    List<RosterWord> header = [];
    for (final row in rows) {
      row.sort((a, b) => a.cx.compareTo(b.cx));
      var ascending = true;
      for (var i = 1; i < row.length; i++) {
        if (int.parse(row[i].text) <= int.parse(row[i - 1].text)) {
          ascending = false;
        }
      }
      if (ascending &&
          row.length >= 2 &&
          (row.length > header.length ||
              (row.length == header.length &&
                  row.first.cy > header.first.cy))) {
        header = row;
      }
    }
    return header;
  }

  static List<RosterCell> parse(
    List<RosterWord> words,
    RosterWord name,
    DateTime month, {
    List<RosterWord>? recognizedRow,
    List<RosterWord>? validatedColumns,
  }) {
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final header = (validatedColumns ?? columns(words, name, month)).where((
      word,
    ) {
      final day = int.tryParse(word.text);
      return day != null && day >= 1 && day <= lastDay;
    }).toList();
    if (header.length < 2) return [];
    final tolerance = math.max(name.height * 0.85, 0.009);
    final rowWords = (recognizedRow ?? words)
        .where(
          (w) =>
              (w.cy - name.cy).abs() <= tolerance &&
              w.cx > name.cx + name.width / 2,
        )
        .toList();
    final cells = <RosterCell>[];
    for (var i = 0; i < header.length; i++) {
      final left = i == 0
          ? header[i].cx - (header[1].cx - header[0].cx) / 2
          : (header[i - 1].cx + header[i].cx) / 2;
      final right = i == header.length - 1
          ? header[i].cx + (header[i].cx - header[i - 1].cx) / 2
          : (header[i].cx + header[i + 1].cx) / 2;
      final hits = rowWords.where((w) => w.cx >= left && w.cx < right).toList();
      final uncertain = hits.length != 1 || hits.single.confidence < 0.55;
      cells.add(
        RosterCell(
          int.parse(header[i].text),
          hits.length == 1 ? code(hits.single.text) : '?',
          uncertain: uncertain,
        ),
      );
    }
    return cells;
  }

  /// Geometry only: every proposed missing date must be re-read from its crop.
  static List<RosterWord> proposedColumns(List<RosterWord> known) {
    if (known.length < 2) return known;
    final slopes = <double>[];
    for (var i = 0; i < known.length; i++) {
      for (var j = i + 1; j < known.length; j++) {
        final delta = int.parse(known[j].text) - int.parse(known[i].text);
        if (delta > 0) slopes.add((known[j].cx - known[i].cx) / delta);
      }
    }
    slopes.sort();
    if (slopes.isEmpty) return known;
    final pitch = slopes[slopes.length ~/ 2];
    if (pitch <= 0) return known;
    final offsets = known.map((w) => w.cx - int.parse(w.text) * pitch).toList()
      ..sort();
    final intercept = offsets[offsets.length ~/ 2];
    final residuals =
        known
            .map((w) => (w.cx - (intercept + int.parse(w.text) * pitch)).abs())
            .toList()
          ..sort();
    if (residuals[residuals.length ~/ 2] > pitch * 0.25) return known;
    final first = int.parse(known.first.text),
        last = int.parse(known.last.text);
    return [
      for (var day = first; day <= last; day++)
        RosterWord(
          '$day',
          intercept + day * pitch - pitch * 0.15,
          known.first.y,
          pitch * 0.3,
          known.first.height,
          0,
        ),
    ];
  }

  static Schedule schedule(DateTime month, int day, ShiftType type) {
    if (day < 1 || day > DateTime(month.year, month.month + 1, 0).day) {
      throw ArgumentError('선택한 월에 없는 날짜예요.');
    }
    final start = type.startTime ?? const TimeOfDay(hour: 0, minute: 0);
    final end = type.endTime ?? const TimeOfDay(hour: 23, minute: 59);
    return Schedule(
      id: 'shift_${month.year}_${month.month}_$day',
      title: type.name,
      startTime: DateTime(
        month.year,
        month.month,
        day,
        start.hour,
        start.minute,
      ),
      endTime: DateTime(
        month.year,
        month.month,
        day + (type.isNextDay ? 1 : 0),
        end.hour,
        end.minute,
      ),
      colorIndex: type.colorIndex,
      customColorValue: type.customColorValue,
      displayText: type.displayText,
      isShift: true,
      shiftTypeId: type.id,
    );
  }
}
