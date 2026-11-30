import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a home screen widget shows. The iPhone widget reads the same names
/// from the App Group (`widget_config_v1`).
enum WidgetLayout {
  twoDay('오늘·내일'),
  today('오늘 일정'),
  dial('원형 하루'),
  dialList('원형 + 일정');

  const WidgetLayout(this.label);
  final String label;
}

enum WidgetSize {
  medium('4×2', [
    WidgetLayout.twoDay,
    WidgetLayout.today,
    WidgetLayout.dialList,
  ]),
  large('4×4', WidgetLayout.values),
  extraLarge('4×6', WidgetLayout.values);

  const WidgetSize(this.label, this.layouts);
  final String label;
  final List<WidgetLayout> layouts;
}

class WidgetSettings {
  const WidgetSettings({
    this.medium = WidgetLayout.twoDay,
    this.large = WidgetLayout.dial,
    this.extraLarge = WidgetLayout.dialList,
    this.hideFinished = true,
    this.showShifts = true,
  });

  final WidgetLayout medium, large, extraLarge;

  /// Today's list drops what has already ended.
  final bool hideFinished;
  final bool showShifts;

  WidgetLayout layout(WidgetSize size) => switch (size) {
    WidgetSize.medium => medium,
    WidgetSize.large => large,
    WidgetSize.extraLarge => extraLarge,
  };

  WidgetSettings copyWith({
    WidgetSize? size,
    WidgetLayout? layout,
    bool? hideFinished,
    bool? showShifts,
  }) => WidgetSettings(
    medium: size == WidgetSize.medium ? layout! : medium,
    large: size == WidgetSize.large ? layout! : large,
    extraLarge: size == WidgetSize.extraLarge ? layout! : extraLarge,
    hideFinished: hideFinished ?? this.hideFinished,
    showShifts: showShifts ?? this.showShifts,
  );

  Map<String, Object> toJson() => {
    'medium': medium.name,
    'large': large.name,
    'extraLarge': extraLarge.name,
    'hideFinished': hideFinished,
    'showShifts': showShifts,
  };

  factory WidgetSettings.fromJson(Map<String, dynamic> json) {
    WidgetLayout pick(WidgetSize size, WidgetLayout fallback) {
      final found = WidgetLayout.values
          .where((l) => l.name == json[size.name])
          .firstOrNull;
      return found != null && size.layouts.contains(found) ? found : fallback;
    }

    const d = WidgetSettings();
    return WidgetSettings(
      medium: pick(WidgetSize.medium, d.medium),
      large: pick(WidgetSize.large, d.large),
      extraLarge: pick(WidgetSize.extraLarge, d.extraLarge),
      hideFinished: json['hideFinished'] as bool? ?? d.hideFinished,
      showShifts: json['showShifts'] as bool? ?? d.showShifts,
    );
  }
}

class WidgetSettingsStore extends ChangeNotifier {
  WidgetSettingsStore({this.key = 'aios.widget.settings.v1'});
  static final instance = WidgetSettingsStore();
  final String key;
  WidgetSettings value = const WidgetSettings();
  Future<void>? _loading;

  Future<void> load() => _loading ??= () async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return;
      value = WidgetSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      notifyListeners();
    } catch (_) {}
  }();

  Future<void> save(WidgetSettings next) async {
    value = next;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      key,
      jsonEncode(next.toJson()),
    );
  }
}
