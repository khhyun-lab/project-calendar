import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sync/cloud_sync.dart';
import 'work_models.dart';

/// Pay settings, leave allowance and swap notes. Saved on the device and,
/// when signed in, backed up with the other settings.
class WorkStore extends ChangeNotifier {
  WorkStore({this.prefix = 'aios.work'});
  static final instance = WorkStore();
  final String prefix;

  PaySettings pay = const PaySettings();
  LeaveSettings leave = const LeaveSettings();
  List<ShiftSwap> swaps = const [];

  String get _payKey => '$prefix.pay.v1';
  String get _leaveKey => '$prefix.leave.v1';
  String get _swapsKey => '$prefix.swaps.v1';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    Object? read(String key) {
      final raw = prefs.getString(key);
      if (raw == null) return null;
      try {
        return jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }

    if (read(_payKey) case final Map json) pay = PaySettings.fromJson(json);
    if (read(_leaveKey) case final Map json) {
      leave = LeaveSettings.fromJson(json);
    }
    if (read(_swapsKey) case final List json) swaps = swapsFromJson(json);
    notifyListeners();
  }

  static List<ShiftSwap> swapsFromJson(List json) =>
      [for (final item in json) ?ShiftSwap.fromJson(item)]
        ..sort((a, b) => b.date.compareTo(a.date));

  List<Map<String, Object?>> get swapsJson => [
    for (final s in swaps) s.toJson(),
  ];

  Future<void> _write(String key, Object value) async {
    final ok = await (await SharedPreferences.getInstance()).setString(
      key,
      jsonEncode(value),
    );
    if (!ok) throw StateError('저장하지 못했어요.');
  }

  Future<void> savePay(PaySettings value, {bool fromCloud = false}) async {
    await _write(_payKey, value.toJson());
    pay = value;
    _changed(fromCloud);
  }

  Future<void> saveLeave(LeaveSettings value, {bool fromCloud = false}) async {
    await _write(_leaveKey, value.toJson());
    leave = value;
    _changed(fromCloud);
  }

  Future<void> saveSwaps(
    List<ShiftSwap> value, {
    bool fromCloud = false,
  }) async {
    final sorted = [...value]..sort((a, b) => b.date.compareTo(a.date));
    await _write(_swapsKey, [for (final s in sorted) s.toJson()]);
    swaps = sorted;
    _changed(fromCloud);
  }

  Future<void> addSwap(ShiftSwap swap) =>
      saveSwaps([...swaps.where((s) => s.id != swap.id), swap]);

  Future<void> removeSwap(String id) =>
      saveSwaps([...swaps.where((s) => s.id != id)]);

  void _changed(bool fromCloud) {
    notifyListeners();
    if (!fromCloud) LocalChanges.instance.bump();
  }
}
