import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/shift_type.dart';
import '../sync/cloud_sync.dart';

/// Cached editing presets; actual dated shifts remain in ScheduleRepository.
class ShiftTypeStore extends ChangeNotifier {
  ShiftTypeStore({this.key = 'aios.shift_types.v1'});
  static final instance = ShiftTypeStore();
  final String key;
  List<ShiftType> types = ShiftType.initialTypes;
  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    if (raw == null) return;
    final values = (jsonDecode(raw) as List)
        .map((item) => ShiftType.fromJson(item as Map<String, dynamic>))
        .toList();
    types = values;
  }

  Future<void> save(List<ShiftType> values) async {
    final snapshot = List<ShiftType>.of(values);
    final ok = await (await SharedPreferences.getInstance()).setString(
      key,
      jsonEncode(snapshot.map((type) => type.toJson()).toList()),
    );
    if (!ok) throw StateError('근무 설정을 저장하지 못했어요.');
    types = snapshot;
    notifyListeners();
    LocalChanges.instance.bump();
  }
}
