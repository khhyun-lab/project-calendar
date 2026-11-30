import 'dart:async';
import 'dart:io' show Platform;

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/native_glass_tabs.dart';

import '../widgets/app_glass.dart';

import '../services/widget_service.dart';
import '../stores/schedule_store.dart';
import '../widgets/calendar_import_sheet.dart';
import 'calendar_screen.dart';
import 'day_screen.dart';
import 'shift_screen.dart';
import 'settings_screen.dart';
import '../auth/auth_store.dart';
import 'ledger_screen.dart';
import 'onboarding_screen.dart';
import '../stores/ledger_store.dart';
import '../repositories/ledger_repository.dart';
import '../auth/auth_backend.dart';
import '../sync/app_collections.dart';
import '../sync/cloud_sync.dart';
import '../sync/supabase_remote.dart';
import '../sync/sync_state_database.dart';
import '../services/reminders.dart';
import '../services/calendar_export.dart';
import '../theme/app_style.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, this.store});
  final ScheduleStore? store;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _nativeTabs = false;
  late final ScheduleStore _scheduleStore = widget.store ?? ScheduleStore();
  final LedgerStore _ledgerStore = LedgerStore(LedgerDatabase());
  String? _shownError;
  StreamSubscription<Uri>? _links;
  final ValueNotifier<String?> _userId = ValueNotifier(null);
  CloudSync? _cloud;
  late final ReminderScheduler _reminders = ReminderScheduler(
    store: _scheduleStore,
    settings: ReminderSettingsStore.instance,
    sink: LocalNotificationSink.instance,
  );
  StreamSubscription<DateTime>? _reminderTaps;
  AutoExporter? _exporter;
  static const _importPromptKey = 'calendar_import_prompted';
  static const _onboardedKey = 'aios.onboarded.v1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleStore.addListener(_showSaveError);
    _autoSyncWidgets();
    _attachNativeTabs();
    _listenForWidgetLinks();
    _startCloudSync();
    _startReminders();
    if (AutoExporter.supported) {
      _exporter = AutoExporter(store: _scheduleStore);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeOnboard());
  }

  /// Keeps this device's data in step with the signed-in account.
  void _startCloudSync() {
    final auth = AuthStore.instance;
    final backend = auth.backend;
    if (backend is! SupabaseAuthBackend) return;
    final cloud = CloudSync(
      engine: CloudSyncEngine(
        remote: SupabaseCloudRemote(backend.client),
        state: SyncStateDatabase(),
        collections: [
          ScheduleCollection(_scheduleStore),
          LedgerCollection(_ledgerStore),
          PreferencesCollection(),
        ],
      ),
      userId: _userId,
      describeError: SupabaseCloudRemote.describe,
    );
    _cloud = CloudSync.current = cloud;
    auth
      ..beforeSignOut = cloud.flush
      ..afterAccountDeleted = cloud.forgetAccount
      ..addListener(_authChanged);
    _authChanged();
  }

  Future<void> _startReminders() async {
    _reminderTaps = LocalNotificationSink.instance.taps.stream.listen((_) {
      if (!mounted) return;
      setState(() => _selectedIndex = 1);
      NativeGlassTabs.select(1);
    });
    try {
      await LocalNotificationSink.instance.init();
    } catch (_) {}
    await _scheduleStore.saved;
    if (mounted) unawaited(_reminders.refresh());
  }

  void _authChanged() => _userId.value = AuthStore.instance.account?.id;

  void _showSaveError() {
    final error = _scheduleStore.persistenceError;
    // Show each failure once, not on every later store notification.
    if (error != null && error != _shownError && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
    _shownError = error;
  }

  /// Home Screen widgets open aios://calendar or aios://day.
  void _listenForWidgetLinks() {
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return;
    _links = AppLinks().uriLinkStream.listen((uri) {
      if (uri.scheme != 'aios' || !mounted) return;
      final index = switch (uri.host) {
        'calendar' => 0,
        'day' => 1,
        _ => null,
      };
      if (index == null) return;
      setState(() => _selectedIndex = index);
      NativeGlassTabs.select(index);
    }, onError: (Object _) {});
  }

  Future<void> _attachNativeTabs() async {
    final available = await NativeGlassTabs.attach((index) {
      if (mounted) setState(() => _selectedIndex = index);
    });
    if (mounted) {
      setState(() => _nativeTabs = available);
    } else {
      NativeGlassTabs.detach();
    }
  }

  @override
  void dispose() {
    NativeGlassTabs.detach();
    _links?.cancel();
    if (_cloud != null) {
      AuthStore.instance
        ..removeListener(_authChanged)
        ..beforeSignOut = null
        ..afterAccountDeleted = null;
      _cloud!.dispose();
    }
    _userId.dispose();
    _reminders.dispose();
    _exporter?.dispose();
    _reminderTaps?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _scheduleStore.removeListener(_showSaveError);
    if (widget.store == null) _scheduleStore.dispose();
    _ledgerStore.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AuthStore.instance.verify();
      _cloud?.syncNow();
      _reminders.refresh();
      _exporter?.runNow();
    }
    if (state == AppLifecycleState.paused) _autoSyncWidgets();
  }

  Future<void> _autoSyncWidgets() async {
    await _scheduleStore.saved;
    if (_scheduleStore.persistenceError == null) {
      await WidgetService.syncAllWidgets(store: _scheduleStore);
    }
  }

  /// First launch only. Earlier installs already saw the import prompt and
  /// skip it; everything here stays available in 설정.
  Future<void> _maybeOnboard() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_onboardedKey) == true ||
          prefs.getBool(_importPromptKey) == true ||
          !mounted) {
        return;
      }
      await prefs.setBool(_onboardedKey, true);
      await prefs.setBool(_importPromptKey, true);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final result = await OnboardingScreen.show(context);
    if (result == null || !mounted) return;
    if (result.shiftWorker) {
      setState(() => _selectedIndex = 2);
      NativeGlassTabs.select(2);
    }
    if (result.importCalendar) {
      CalendarImportSheet.show(context, _scheduleStore);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      CalendarScreen(store: _scheduleStore),
      DayScreen(store: _scheduleStore, active: _selectedIndex == 1),
      ShiftScreen(store: _scheduleStore, ledger: _ledgerStore),
      LedgerScreen(
        store: _ledgerStore,
        schedules: _scheduleStore,
        active: _selectedIndex == 3,
      ),
    ];

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: const AppGlass(radius: 0, child: SizedBox.expand()),
        title: Text(
          'AIOS',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 17,
            letterSpacing: -0.5,
            color: AppColors.label,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(CupertinoIcons.gear_alt, color: AppColors.label),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SettingsScreen(
                    store: _scheduleStore,
                    ledger: _ledgerStore,
                  ),
                ),
              );
            },
          ),
        ],
      ),

      body: IndexedStack(
        index: _selectedIndex,
        children: [
          for (var index = 0; index < screens.length; index++)
            TickerMode(enabled: _selectedIndex == index, child: screens[index]),
        ],
      ),

      // A single clear, refracting surface above the scrolling content.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: _nativeTabs
              ? const SizedBox(key: ValueKey("native-glass-tabs"), height: 64)
              : AppGlass(
                  chrome: true,
                  radius: 32,
                  height: 64,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildLiquidTab(
                        index: 0,
                        icon: CupertinoIcons.calendar,
                        activeIcon: CupertinoIcons.calendar,
                        label: '캘린더',
                      ),
                      _buildLiquidTab(
                        index: 1,
                        icon: CupertinoIcons.clock,
                        activeIcon: CupertinoIcons.clock_fill,
                        label: '하루',
                      ),
                      _buildLiquidTab(
                        index: 2,
                        icon: CupertinoIcons.briefcase,
                        activeIcon: CupertinoIcons.briefcase_fill,
                        label: '근무표',
                      ),
                      _buildLiquidTab(
                        index: 3,
                        icon: CupertinoIcons.creditcard,
                        activeIcon: CupertinoIcons.creditcard_fill,
                        label: '가계부',
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildLiquidTab({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final isSelected = _selectedIndex == index;

    return Expanded(
      child: Semantics(
        selected: isSelected,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _selectedIndex = index),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.all(5),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: isSelected
                  ? AppColors.accent.withValues(alpha: 0.065)
                  : Colors.transparent,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isSelected ? activeIcon : icon,
                  size: 22,
                  color: isSelected
                      ? AppColors.accent
                      : const Color(0xFF8E8E93),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? AppColors.accent
                        : const Color(0xFF8E8E93),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
