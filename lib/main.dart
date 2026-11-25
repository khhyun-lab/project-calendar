import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'services/native_glass_tabs.dart';

import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'widgets/app_glass.dart';

import 'screens/main_screen.dart';
import 'services/widget_service.dart';
import 'auth/auth_config.dart';
import 'auth/auth_store.dart';
import 'stores/schedule_store.dart';
import 'repositories/schedule_repository.dart';
import 'features/life_plan/life_plan_store.dart';
import 'stores/shift_type_store.dart';
import 'stores/day_view_store.dart';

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
    await DayViewStore.instance.load();
  } catch (_) {
    /* Ring view remains available if the cached preference cannot load. */
  }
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AIOS',
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorObservers: [NativeGlassRouteObserver()],
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        fontFamily:
            defaultTargetPlatform == TargetPlatform.iOS ||
                defaultTargetPlatform == TargetPlatform.macOS
            ? 'CupertinoSystemText'
            : null,
        cupertinoOverrideTheme: const CupertinoThemeData(
          primaryColor: Color(0xFF007AFF),
          textTheme: CupertinoTextThemeData(
            textStyle: TextStyle(
              fontFamily: 'CupertinoSystemText',
              fontSize: 17,
              color: Color(0xFF1C1C1E),
            ),
          ),
        ),
        colorSchemeSeed: const Color(0xFF007AFF),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(fontSize: 17, letterSpacing: -0.35),
          bodyMedium: TextStyle(fontSize: 15, letterSpacing: -0.2),
          bodySmall: TextStyle(fontSize: 13, letterSpacing: -0.08),
          titleLarge: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.26,
          ),
          titleMedium: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
          titleSmall: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.2,
          ),
          labelLarge: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.3,
          ),
        ),
        scaffoldBackgroundColor: Colors.transparent,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          scrolledUnderElevation: 0,
          foregroundColor: Color(0xFF1C1C1E),
        ),
      ),
      builder: (context, child) =>
          AppBackdrop(child: GlassAccessibilityScope(child: child!)),
      home: MainScreen(store: scheduleStore),
    );
  }
}
