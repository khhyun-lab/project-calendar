import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DayScheduleView { rings, timeline }

class DayViewStore extends ChangeNotifier {
  DayViewStore({this.key = 'aios.day_view.v1'});
  static final instance = DayViewStore();
  final String key;
  DayScheduleView view = DayScheduleView.rings;
  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    view = DayScheduleView.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => DayScheduleView.rings,
    );
    notifyListeners();
  }

  Future<void> save(DayScheduleView value) async {
    final ok = await (await SharedPreferences.getInstance()).setString(
      key,
      value.name,
    );
    if (!ok) throw StateError('보기 방식을 저장하지 못했어요.');
    view = value;
    notifyListeners();
  }
}
