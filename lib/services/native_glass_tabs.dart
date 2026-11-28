import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The iPhone tab bar is drawn by SwiftUI, so it uses Apple's actual glass
/// material and SF Symbols instead of a Flutter approximation.
class NativeGlassTabs {
  static const channel = MethodChannel('today_schedule/native_glass_tabs');
  static bool _available = false;
  static bool _routeVisible = true;
  static bool _dark = false;

  /// The bar is native, so it must be told when the app switches between
  /// light and dark.
  static Future<void> setDark(bool dark) async {
    if (_dark == dark) return;
    _dark = dark;
    if (!_available) return;
    try {
      await channel.invokeMethod<void>('setDark', dark);
    } on PlatformException {
      // Older builds without the method keep their style.
    }
  }

  static Future<bool> attach(ValueChanged<int> onSelected) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
    try {
      _available = await channel.invokeMethod<bool>('isAvailable') ?? false;
      if (!_available) return false;
      channel.setMethodCallHandler((call) async {
        if (call.method == 'tabSelected') {
          final index = call.arguments as int;
          if (index >= 0 && index < 4) onSelected(index);
        }
      });
      return await channel.invokeMethod<bool>('show', {
            'visible': _routeVisible,
            'dark': _dark,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Keeps the native bar in step when Flutter changes the tab (deep links).
  static Future<void> select(int index) async {
    if (_available) await channel.invokeMethod<void>('select', index);
  }

  static Future<void> setRouteVisible(bool visible) async {
    _routeVisible = visible;
    if (_available) await channel.invokeMethod<void>('setVisible', visible);
  }

  static void detach() {
    if (_available) channel.invokeMethod<void>('remove');
    _available = false;
    channel.setMethodCallHandler(null);
  }
}

/// Native chrome must never sit above a Flutter dialog, sheet, or settings page.
class NativeGlassRouteObserver extends NavigatorObserver {
  final _routes = <Route<dynamic>>[];

  void _update() => NativeGlassTabs.setRouteVisible(_routes.length == 1);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0) {
      if (newRoute == null) {
        _routes.removeAt(index);
      } else {
        _routes[index] = newRoute;
      }
    }
    _update();
  }
}
