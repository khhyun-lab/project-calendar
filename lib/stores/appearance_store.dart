import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light/dark choice for this device; follows the system by default.
class AppearanceStore extends ChangeNotifier {
  AppearanceStore({this.key = 'aios.appearance.v1'});
  static final instance = AppearanceStore();
  final String key;
  ThemeMode mode = ThemeMode.system;

  static String label(ThemeMode m) => switch (m) {
    ThemeMode.system => '시스템 설정',
    ThemeMode.light => '라이트',
    ThemeMode.dark => '다크',
  };

  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    final saved = ThemeMode.values.where((m) => m.name == raw).firstOrNull;
    if (saved != null && saved != mode) {
      mode = saved;
      notifyListeners();
    }
  }

  Future<void> save(ThemeMode value) async {
    mode = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(key, value.name);
  }
}
