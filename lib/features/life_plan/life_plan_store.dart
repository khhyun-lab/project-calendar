import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sync/cloud_sync.dart';
import 'life_plan.dart';

class LifePlanStore extends ChangeNotifier {
  LifePlanStore({this.storageKey = key});
  final String storageKey;
  static final instance = LifePlanStore();
  LifePlanSettings settings = const LifePlanSettings();
  static const key = 'aios.life_plan.v1';
  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(storageKey);
    if (raw != null) {
      settings = LifePlanSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    }
    notifyListeners();
  }

  Future<void> save(LifePlanSettings value) async {
    final ok = await (await SharedPreferences.getInstance()).setString(
      storageKey,
      jsonEncode(value.toJson()),
    );
    if (!ok) throw StateError('설정을 저장하지 못했어요.');
    settings = value;
    notifyListeners();
    LocalChanges.instance.bump();
  }
}
