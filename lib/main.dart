import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
// Localization delegates come from material_ui's GlobalMaterialLocalizations
// (it bundles the Cupertino and widgets delegates as well).
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'controllers/cloud_session_controller.dart';
import 'controllers/companion_controller.dart';
import 'controllers/focus_controller.dart';
import 'controllers/settings_controller.dart';
import 'controllers/shield_controller.dart';
import 'controllers/tasks_controller.dart';
import 'l10n/app_strings.dart';
import 'models/companion_state.dart';
import 'services/auth_service.dart';
import 'services/cloud_context.dart';
import 'services/cloud_sync_service.dart';
import 'services/detox_platform.dart';
import 'services/local_store.dart';
import 'theme/app_theme.dart';
import 'screens/auth/auth_gate.dart';

/// Optional Google server client ID for `google_sign_in` 7.x on Android.
/// Pass with `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`; when empty the
/// plugin falls back to the Google Cloud project configured in Firebase.
const String _googleServerClientId =
    String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// `--dart-define=MENTO_DEMO=true` seeds showcase tasks, a 7-day streak and
/// weekly focus stats on first launch (for screenshots/previews).
const bool _kDemoSeed = bool.fromEnvironment('MENTO_DEMO');

/// `--dart-define=MENTO_TAB=tasks|shield` opens the app on that tab.
const String _kInitialTab = String.fromEnvironment('MENTO_TAB');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fonts ship in assets/fonts, so never reach for the network at runtime.
  GoogleFonts.config.allowRuntimeFetching = false;

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0B1120),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final store = await LocalStore.open();

  // Firebase is optional at boot: without google-services.json (or web
  // options) the app still runs and explains how to finish setup.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp();
    firebaseReady = Firebase.apps.isNotEmpty;
  } catch (error) {
    debugPrint('Mento: Firebase is not configured ($error).');
  }

  CloudSyncService cloudService = const NoopCloudSyncService();
  if (firebaseReady) {
    try {
      cloudService = FirestoreCloudSyncService();
    } catch (error) {
      debugPrint('Mento: Firestore unavailable ($error).');
    }
  }
  final cloud = CloudContext(service: cloudService);

  // `store` lets a previous "Continue offline" choice survive restarts.
  final auth = AuthService(
    googleServerClientId:
        _googleServerClientId.isEmpty ? null : _googleServerClientId,
    store: store,
  );
  await auth.bootstrap();

  final platform = MethodChannelDetoxPlatform();

  runApp(
    MentoApp(
      store: store,
      auth: auth,
      cloud: cloud,
      platform: platform,
      seedDemoData: _kDemoSeed,
      initialTab: switch (_kInitialTab) {
        'tasks' => 1,
        'shield' => 2,
        _ => 0,
      },
    ),
  );
}

/// Root widget: injects dependencies so tests can supply fakes, wires the
/// controllers together, and builds the localized MaterialApp.
class MentoApp extends StatefulWidget {
  const MentoApp({
    super.key,
    required this.store,
    required this.auth,
    required this.cloud,
    required this.platform,
    this.seedDemoData = false,
    this.initialTab = 0,
    this.animate = true,
  });

  final LocalStore store;
  final AuthService auth;
  final CloudContext cloud;
  final DetoxPlatform platform;
  final bool seedDemoData;
  final int initialTab;
  final bool animate;

  @override
  State<MentoApp> createState() => _MentoAppState();
}

class _MentoAppState extends State<MentoApp> {
  @override
  void dispose() {
    widget.auth.dispose();
    widget.cloud.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<LocalStore>.value(value: widget.store),
        Provider<DetoxPlatform>.value(value: widget.platform),
        ChangeNotifierProvider<CloudContext>.value(value: widget.cloud),
        ChangeNotifierProvider<AuthService>.value(value: widget.auth),
        ChangeNotifierProvider<SettingsController>(
          create: (_) =>
              SettingsController(store: widget.store, cloud: widget.cloud)
                ..load(),
        ),
        ChangeNotifierProvider<TasksController>(
          create: (_) => TasksController(
            store: widget.store,
            cloud: widget.cloud,
            seedDemoData: widget.seedDemoData,
          )..load(),
        ),
        ChangeNotifierProvider<ShieldController>(
          create: (_) => ShieldController(
            platform: widget.platform,
            store: widget.store,
            cloud: widget.cloud,
          ),
        ),
        ChangeNotifierProvider<FocusController>(
          create: (_) => FocusController(
            platform: widget.platform,
            store: widget.store,
          ),
        ),
        ChangeNotifierProvider<CompanionController>(
          create: (_) => CompanionController(),
        ),
        ChangeNotifierProvider<CloudSessionController>(
          create: (context) => CloudSessionController(
            auth: widget.auth,
            cloud: widget.cloud,
            store: widget.store,
            tasks: context.read<TasksController>(),
            settings: context.read<SettingsController>(),
            shield: context.read<ShieldController>(),
            focus: context.read<FocusController>(),
          ),
        ),
      ],
      child: _MentoRoot(
        initialTab: widget.initialTab,
        animate: widget.animate,
      ),
    );
  }
}

/// Wires cross-controller callbacks, restores the running focus session, and
/// owns the app-wide MaterialApp so language/theme changes apply instantly.
class _MentoRoot extends StatefulWidget {
  const _MentoRoot({required this.initialTab, required this.animate});

  final int initialTab;
  final bool animate;

  @override
  State<_MentoRoot> createState() => _MentoRootState();
}

class _MentoRootState extends State<_MentoRoot> with WidgetsBindingObserver {
  bool _wired = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_wire());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unwire();
    super.dispose();
  }

  Future<void> _wire() async {
    if (_wired || !mounted) return;
    _wired = true;

    final settings = context.read<SettingsController>();
    final tasks = context.read<TasksController>();
    final focus = context.read<FocusController>();
    final companion = context.read<CompanionController>();
    final shield = context.read<ShieldController>();
    final cloud = context.read<CloudContext>();
    final platform = context.read<DetoxPlatform>();

    // ---- Cloud upload providers ----------------------------------------
    cloud.tasksProvider = () => tasks.tasks;
    cloud.statsProvider = () => tasks.exportStats();
    cloud.settingsProvider = () => settings.settings.toJson();
    cloud.allowedProvider = () => shield.allowedPackages;

    // ---- Focus <-> tasks / companion -----------------------------------
    focus.onFocusRecorded = (seconds, {required completed}) {
      tasks.recordFocusSession(seconds, completed: completed);
    };
    focus.onSessionCompleted = () {
      companion.celebrate(CelebrationKind.focus);
    };
    tasks.onTaskCompleted = () {
      companion.celebrate(CelebrationKind.task);
    };

    // ---- Native block events -------------------------------------------
    platform.onBlockedCallback = (packageName) {
      unawaited(focus.handleBlockedEvent(packageName));
    };

    // ---- Keep the companion in sync ------------------------------------
    tasks.addListener(_onTasksChanged);
    focus.addListener(_onFocusChanged);
    _onTasksChanged();
    _onFocusChanged();

    // ---- Restore persisted state ---------------------------------------
    focus.applyDefaults(
      focusMinutes: settings.defaultFocusMinutes,
      breakMinutes: settings.defaultBreakMinutes,
      focusLockEnabled: settings.focusLockEnabled,
    );
    try {
      await focus.restore();
    } catch (error) {
      debugPrint('Mento: focus restore failed ($error).');
    }
    if (!mounted) return;
    try {
      await shield.load();
    } catch (error) {
      debugPrint('Mento: shield load failed ($error).');
    }
  }

  void _unwire() {
    if (!_wired) return;
    _wired = false;
    try {
      final tasks = context.read<TasksController>();
      final focus = context.read<FocusController>();
      final platform = context.read<DetoxPlatform>();
      tasks.removeListener(_onTasksChanged);
      focus.removeListener(_onFocusChanged);
      tasks.onTaskCompleted = null;
      focus.onFocusRecorded = null;
      focus.onSessionCompleted = null;
      platform.onBlockedCallback = null;
    } catch (_) {
      // Providers are already tearing down.
    }
  }

  void _onTasksChanged() {
    if (!mounted) return;
    final tasks = context.read<TasksController>();
    context.read<CompanionController>().updateFromTasks(
          pendingCount: tasks.pendingCount,
          overdueCount: tasks.overdueCount,
          hasUrgentDeadline: tasks.hasUrgentDeadline,
        );
  }

  void _onFocusChanged() {
    if (!mounted) return;
    final focus = context.read<FocusController>();
    context
        .read<CompanionController>()
        .updateFocusActive(active: focus.isFocusing);
    // Allowed apps are frozen for the whole session: they can only be chosen
    // before locking.
    context.read<ShieldController>().setSessionLocked(focus.isSessionActive);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted || !_wired) return;
    final focus = context.read<FocusController>();
    final shield = context.read<ShieldController>();
    final cloud = context.read<CloudContext>();
    unawaited(focus.syncWithPlatform());
    unawaited(shield.refreshPermissions());
    if (cloud.phase == SyncPhase.pending) unawaited(cloud.flush());
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return MaterialApp(
      title: 'Mento',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppStringsDelegate(),
        // Plural: includes the Cupertino + widgets delegates so RTL locales
        // such as Arabic are fully supported.
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: AuthGate(
        initialTab: widget.initialTab,
        animate: widget.animate,
      ),
    );
  }
}
