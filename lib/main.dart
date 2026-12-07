import 'dart:async';

import 'pro/pro_services.dart';
import 'pro/pro_store.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'services/native_glass_tabs.dart';

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'widgets/app_glass.dart';
import 'theme/app_style.dart';

import 'screens/main_screen.dart';
import 'services/widget_service.dart';
import 'auth/auth_config.dart';
import 'auth/auth_store.dart';
import 'stores/schedule_store.dart';
import 'repositories/schedule_repository.dart';
import 'features/life_plan/life_plan_store.dart';
import 'stores/shift_type_store.dart';
import 'stores/day_view_store.dart';
import 'stores/appearance_store.dart';
import 'features/work/work_store.dart';
import 'services/reminders.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WidgetService.initialize();
  AuthStore.instance = await AuthStore.bootstrap(AuthConfig.environment());
  try {
    await LifePlanStore.instance.load();
  } catch (_) {
    /* Defaults remain editable if a cached preference is unavailable. */
  }
  try {
    await ShiftTypeStore.instance.load();
  } catch (_) {
    /* Keep editable defaults if a cached preset cannot load. */
  }
  try {
    await ReminderSettingsStore.instance.load();
  } catch (_) {
    /* Reminders stay off until set again. */
  }
  try {
    await WorkStore.instance.load();
  } catch (_) {
    /* Pay and leave settings start empty. */
  }
  try {
    await AppearanceStore.instance.load();
  } catch (_) {
    /* Follow the system setting. */
  }
  try {
    await DayViewStore.instance.load();
  } catch (_) {
    /* Ring view remains available if the cached preference cannot load. */
  }
  await ProStore.instance.load();
  // Store check runs in the background; offline keeps the saved state.
  unawaited(PurchaseService.instance.refresh(ProStore.instance));
  runApp(const ScheduleStartup());
}

/// Do not show an empty, editable calendar or sync it over the widget if loading fails.
class ScheduleStartup extends StatefulWidget {
  const ScheduleStartup({super.key});
  @override
  State<ScheduleStartup> createState() => _ScheduleStartupState();
}

class _ScheduleStartupState extends State<ScheduleStartup> {
  final store = ScheduleStore(repository: ScheduleDatabase());
  late Future<void> load = store.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: load,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return TodayScheduleApp(scheduleStore: store);
      }
      return MaterialApp(
        home: Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('일정을 불러오지 못했어요'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => setState(() => load = store.load()),
                        child: const Text('다시 시도'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    },
  );
}

class TodayScheduleApp extends StatelessWidget {
  const TodayScheduleApp({super.key, this.scheduleStore});
  final ScheduleStore? scheduleStore;

  static String? get _fontFamily =>
      defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS
      ? 'CupertinoSystemText'
      : null;

  /// One observer for the app's lifetime. Changing the screen mode rebuilds
  /// MaterialApp; a fresh observer there would start with no routes, count
  /// 0 after the next pop and hide the native tab bar for good.
  static final _routeObserver = NativeGlassRouteObserver();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppearanceStore.instance,
    builder: (context, _) => _app(AppearanceStore.instance.mode),
  );

  Widget _app(ThemeMode mode) {
    return MaterialApp(
      title: 'AIOS',
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorObservers: [_routeObserver],
      debugShowCheckedModeBanner: false,
      theme: AppTheme.data(Brightness.light, fontFamily: _fontFamily),
      darkTheme: AppTheme.data(Brightness.dark, fontFamily: _fontFamily),
      themeMode: mode,
      builder: (context, child) => AppTheme(
        mode: mode,
        onDarkChanged: NativeGlassTabs.setDark,
        child: AppBackdrop(child: GlassAccessibilityScope(child: child!)),
      ),
      home: MainScreen(store: scheduleStore),
    );
  }
}
