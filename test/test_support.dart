import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mento/main.dart';
import 'package:mento/models/installed_app.dart';
import 'package:mento/models/task.dart';
import 'package:mento/services/auth_service.dart';
import 'package:mento/services/cloud_context.dart';
import 'package:mento/services/cloud_sync_service.dart';
import 'package:mento/services/detox_platform.dart';
import 'package:mento/services/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory [DetoxPlatform] that simulates an Android device on demand.
class FakeDetoxPlatform implements DetoxPlatform {
  FakeDetoxPlatform({
    this.android = true,
    this.usageStats = true,
    this.overlay = true,
    this.notifications = true,
    this.accessibility = false,
  });

  bool android;
  bool usageStats;
  bool overlay;
  bool notifications;
  bool accessibility;

  bool startResult = true;
  bool launchResult = true;
  bool installed = true;
  bool failNext = false;

  DateTime? endAt;
  DateTime? breakUntil;
  int blockedCount = 0;
  List<String> allowed = <String>[];
  List<InstalledApp> apps = <InstalledApp>[
    const InstalledApp(name: 'Phone', packageName: 'com.android.dialer'),
    const InstalledApp(name: 'Notes', packageName: 'com.example.notes'),
  ];

  final List<String> launched = <String>[];
  final List<String> openedSettings = <String>[];
  int startCalls = 0;
  int stopCalls = 0;
  int rescheduleCalls = 0;
  void Function(String packageName)? _onBlocked;

  @override
  set onBlockedCallback(void Function(String packageName)? callback) {
    _onBlocked = callback;
  }

  void Function(String)? get blockedCallback => _onBlocked;

  @override
  Future<List<InstalledApp>> getInstalledApps() async =>
      installed ? List<InstalledApp>.of(apps) : <InstalledApp>[];

  @override
  Future<List<String>> setAllowedApps(List<String> packages) async {
    if (failNext) throw const DetoxPlatformException('PERSIST_FAILED');
    allowed = List<String>.of(packages);
    return allowed;
  }

  @override
  Future<List<String>> getAllowedPackages() async => List<String>.of(allowed);

  @override
  Future<bool> launchApp(String packageName) async {
    if (!allowed.contains(packageName)) {
      throw const DetoxPlatformException('APP_NOT_ALLOWED');
    }
    launched.add(packageName);
    return launchResult;
  }

  @override
  Future<PermissionStatus> getPermissionStatus() async {
    return PermissionStatus(
      isAndroid: android,
      usageStats: usageStats,
      overlay: overlay,
      notifications: notifications,
      accessibility: accessibility,
    );
  }

  @override
  Future<bool> openPermissionSettings(String type) async {
    if (!android) return false;
    openedSettings.add(type);
    return true;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    if (!android) return false;
    notifications = true;
    return true;
  }

  @override
  Future<bool> startDetox(DateTime endAt) async {
    startCalls++;
    if (!android || !startResult) return false;
    this.endAt = endAt;
    breakUntil = null;
    blockedCount = 0;
    return true;
  }

  @override
  Future<bool> stopDetox() async {
    stopCalls++;
    endAt = null;
    breakUntil = null;
    return android;
  }

  @override
  Future<bool> rescheduleDetox(DateTime endAt) async {
    rescheduleCalls++;
    if (!android) return false;
    this.endAt = endAt;
    return true;
  }

  @override
  Future<bool> setBreak({required bool enabled, DateTime? until}) async {
    if (!android) return false;
    breakUntil = enabled ? until : null;
    return true;
  }

  @override
  Future<DetoxState> getDetoxState() async {
    if (!android) return DetoxState.unsupported;
    return DetoxState(
      supported: true,
      // The fake has no wall clock of its own: a session stays active until
      // `stopDetox` or a test clears `endAt` (controllers use injectable
      // clocks that do not match DateTime.now()).
      active: endAt != null,
      endAt: endAt,
      breakUntil: breakUntil,
      blockedCount: blockedCount,
      allowedPackages: List<String>.of(allowed),
    );
  }
}

/// AuthService stand-in that reports whatever state a test needs without
/// touching Firebase.
class FakeAuthService extends AuthService {
  FakeAuthService._(this._status, this._user);

  factory FakeAuthService.signedOut() =>
      FakeAuthService._(AuthStatus.signedOut, null);

  /// Signed out in a build where Firebase is missing: the login screen offers
  /// "Continue offline" instead of the email/Google form.
  factory FakeAuthService.notConfigured() =>
      FakeAuthService._(AuthStatus.signedOut, null)
        .._initMessage = 'auth.notConfigured';

  factory FakeAuthService.verified({
    String uid = 'user_1',
    String email = 'omar@mento.app',
    String name = 'Omar',
  }) {
    return FakeAuthService._(
      AuthStatus.verified,
      MentoAuthUser(
        uid: uid,
        email: email,
        displayName: name,
        emailVerified: true,
      ),
    );
  }

  factory FakeAuthService.unverified({
    String uid = 'user_1',
    String email = 'new@mento.app',
  }) {
    return FakeAuthService._(
      AuthStatus.unverified,
      MentoAuthUser(uid: uid, email: email),
    );
  }

  AuthStatus _status;
  MentoAuthUser? _user;
  DateTime? _resendAt;
  String? _initMessage;
  bool _offline = false;

  @override
  AuthStatus get status => _status;

  @override
  String? get initializationMessage => _initMessage;

  @override
  bool get isOffline => _offline;

  @override
  Future<void> continueOffline() async {
    _offline = true;
    _user = MentoAuthUser.offlineLocal;
    _status = AuthStatus.verified;
    notifyListeners();
  }

  @override
  Duration get resendCooldownRemaining {
    final last = _resendAt;
    if (last == null) return Duration.zero;
    const cooldown = Duration(seconds: 60);
    final elapsed = DateTime.now().difference(last);
    return elapsed >= cooldown ? Duration.zero : cooldown - elapsed;
  }

  @override
  MentoAuthUser? get user => _user;

  @override
  bool get isVerified => _user?.emailVerified ?? false;

  @override
  bool get isEmailVerified => _user?.emailVerified ?? false;

  @override
  bool get isFirebaseReady => _initMessage == null;

  @override
  Future<void> bootstrap() async {}

  /// Simulates Firebase reporting a new signed-in user (e.g. after Sign-In or
  /// after the user clicks the verification link).
  void emitSignedIn({
    String uid = 'user_2',
    String email = 'second@mento.app',
    bool verified = true,
  }) {
    _offline = false;
    _user = MentoAuthUser(
      uid: uid,
      email: email,
      displayName: 'Second User',
      emailVerified: verified,
    );
    _status = verified ? AuthStatus.verified : AuthStatus.unverified;
    notifyListeners();
  }

  /// Simulates the user opening the verification link in their inbox.
  void emitVerified() {
    final current = _user;
    if (current == null) return;
    _user = MentoAuthUser(
      uid: current.uid,
      email: current.email,
      displayName: current.displayName,
      emailVerified: true,
    );
    _status = AuthStatus.verified;
    notifyListeners();
  }

  @override
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    _user = MentoAuthUser(
      uid: 'user_new',
      email: email,
      displayName: name,
      emailVerified: false,
    );
    _status = AuthStatus.unverified;
    notifyListeners();
    return const AuthResult.success();
  }

  @override
  Future<bool> checkVerification() async => _user?.emailVerified ?? false;

  @override
  Future<AuthResult> resendVerificationEmail() async {
    if (_user == null) return const AuthResult.error('auth.notSignedIn');
    if (resendCooldownRemaining > Duration.zero) {
      return const AuthResult.error('auth.cooldownActive');
    }
    _resendAt = DateTime.now();
    notifyListeners();
    return const AuthResult.success();
  }

  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      const AuthResult.success();

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final verified = email != 'new@mento.app';
    _user = MentoAuthUser(
      uid: 'user_1',
      email: email,
      emailVerified: verified,
    );
    _status = verified ? AuthStatus.verified : AuthStatus.unverified;
    notifyListeners();
    return const AuthResult.success();
  }

  @override
  Future<AuthResult> signOut() async {
    _offline = false;
    _user = null;
    _status = AuthStatus.signedOut;
    notifyListeners();
    return const AuthResult.success();
  }
}

/// Cloud sync fake that records pushes and can be told to fail.
class RecordingCloudSyncService implements CloudSyncService {
  CloudSnapshot? snapshot;
  Object? pullError;
  Object? pushError;
  final List<String> pushedTasks = <String>[];
  final List<String> pushedStats = <String>[];
  final List<String> pushedSettings = <String>[];
  final List<String> pushedAllowed = <String>[];
  int pulls = 0;

  @override
  Future<CloudSnapshot?> pull(String uid) async {
    pulls++;
    if (pullError != null) throw pullError!;
    return snapshot;
  }

  @override
  Future<void> pushTasks(String uid, List<MentoTask> tasks) async {
    if (pushError != null) throw pushError!;
    pushedTasks.add(uid);
  }

  @override
  Future<void> pushStats(String uid, Map<String, dynamic> stats) async {
    if (pushError != null) throw pushError!;
    pushedStats.add(uid);
  }

  @override
  Future<void> pushSettings(String uid, Map<String, dynamic> settings) async {
    if (pushError != null) throw pushError!;
    pushedSettings.add(uid);
  }

  @override
  Future<void> pushAllowedPackages(String uid, List<String> packages) async {
    if (pushError != null) throw pushError!;
    pushedAllowed.add(uid);
  }
}

/// Pumps the full Mento app on a phone-sized surface with mock preferences.
Future<({FakeDetoxPlatform platform, LocalStore store})> pumpMentoApp(
  WidgetTester tester, {
  AuthService? auth,
  FakeDetoxPlatform? platform,
  CloudContext? cloud,
  Map<String, Object> prefs = const <String, Object>{},
  bool seedDemo = false,
  int initialTab = 0,
  bool animate = false,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // Unmount the app at the end of every test so controllers are disposed and
  // their tickers/upload timers are cancelled (the test binding fails on
  // timers that are still pending when a test finishes).
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });

  SharedPreferences.setMockInitialValues(prefs);
  final store = await LocalStore.open();
  final fakePlatform = platform ?? FakeDetoxPlatform();
  final authService = auth ?? FakeAuthService.signedOut();
  await authService.bootstrap();
  final cloudContext = cloud ?? CloudContext();

  await tester.pumpWidget(
    MentoApp(
      store: store,
      auth: authService,
      cloud: cloudContext,
      platform: fakePlatform,
      seedDemoData: seedDemo,
      initialTab: initialTab,
      animate: animate,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  return (platform: fakePlatform, store: store);
}

/// Lets pending microtasks and short timers finish without waiting for
/// repeating animations to settle.
Future<void> settle(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}
