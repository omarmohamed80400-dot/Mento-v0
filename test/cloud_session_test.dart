import 'package:flutter_test/flutter_test.dart';
import 'package:mento/controllers/cloud_session_controller.dart';
import 'package:mento/controllers/focus_controller.dart';
import 'package:mento/controllers/settings_controller.dart';
import 'package:mento/controllers/shield_controller.dart';
import 'package:mento/controllers/tasks_controller.dart';
import 'package:mento/models/task.dart';
import 'package:mento/services/cloud_context.dart';
import 'package:mento/services/cloud_sync_service.dart';
import 'package:mento/services/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_support.dart';

class MentoSession {
  MentoSession({
    required this.auth,
    required this.sync,
    required this.cloud,
    required this.store,
    required this.tasks,
    required this.settings,
    required this.shield,
    required this.focus,
  });

  final FakeAuthService auth;
  final RecordingCloudSyncService sync;
  final CloudContext cloud;
  final LocalStore store;
  final TasksController tasks;
  final SettingsController settings;
  final ShieldController shield;
  final FocusController focus;
  CloudSessionController? controller;

  void wireProviders() {
    cloud.tasksProvider = () => tasks.tasks;
    cloud.statsProvider = () => tasks.exportStats();
    cloud.settingsProvider = () => settings.settings.toJson();
    cloud.allowedProvider = () => shield.allowedPackages;
  }

  CloudSessionController start() {
    controller = CloudSessionController(
      auth: auth,
      cloud: cloud,
      store: store,
      tasks: tasks,
      settings: settings,
      shield: shield,
      focus: focus,
    );
    return controller!;
  }

  void dispose() {
    controller?.dispose();
    focus.dispose();
    tasks.dispose();
    settings.dispose();
    shield.dispose();
    cloud.dispose();
  }
}

Future<MentoSession> buildSession({
  required FakeAuthService auth,
  RecordingCloudSyncService? sync,
  bool withLocalTask = true,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = await LocalStore.open();
  final service = sync ?? RecordingCloudSyncService();
  final cloud = CloudContext(service: service);
  final platform = FakeDetoxPlatform();
  final tasks = TasksController(store: store, cloud: cloud)..load();
  final settings = SettingsController(store: store, cloud: cloud)..load();
  final shield = ShieldController(platform: platform, store: store, cloud: cloud);
  final focus = FocusController(platform: platform, store: store);
  if (withLocalTask) {
    tasks.addTask(title: 'Local task', durationMinutes: 20);
  }
  return MentoSession(
    auth: auth,
    sync: service,
    cloud: cloud,
    store: store,
    tasks: tasks,
    settings: settings,
    shield: shield,
    focus: focus,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('verified session restored at startup pulls and applies cloud data',
      () async {
    final sync = RecordingCloudSyncService()
      ..snapshot = CloudSnapshot(
        tasks: <MentoTask>[
          MentoTask(
            id: 'remote_1',
            title: 'Remote task',
            durationMinutes: 30,
            createdAt: DateTime(2026, 6, 1),
          ),
        ],
        settings: <String, dynamic>{
          'languageCode': 'ar',
          'themeMode': 'light',
          'defaultFocusMinutes': 45,
          'defaultBreakMinutes': 10,
          'focusLockEnabled': false,
          'minimizeToPill': true,
        },
        stats: <String, dynamic>{
          'dailyCompleted': <String, int>{
            TasksController.dayKey(DateTime.now()): 2,
          },
          'dailyFocusSeconds': <String, int>{
            TasksController.dayKey(DateTime.now()): 3600,
          },
          'dailyFocusSessions': <String, int>{
            TasksController.dayKey(DateTime.now()): 1,
          },
        },
        allowedPackages: <String>['com.android.dialer'],
      );
    final s = await buildSession(auth: FakeAuthService.verified(uid: 'u1'), sync: sync);
    addTearDown(s.dispose);

    final controller = s.start();
    await pumpEventQueue(times: 30);

    expect(controller.activeUid, 'u1');
    expect(sync.pulls, 1);
    expect(s.cloud.uid, 'u1');
    expect(s.cloud.phase, SyncPhase.synced);

    expect(s.tasks.tasks, hasLength(1));
    expect(s.tasks.tasks.single.title, 'Remote task');
    expect(s.tasks.currentStreak, 1);
    expect(s.tasks.todayFocusSeconds, 3600);

    expect(s.settings.languageCode, 'ar');
    expect(s.settings.themeMode.name, 'light');
    expect(s.settings.defaultFocusMinutes, 45);
    expect(s.settings.defaultBreakMinutes, 10);
    expect(s.settings.focusLockEnabled, isFalse);
    expect(s.settings.minimizeToPill, isTrue);
    expect(s.shield.allowedPackages, <String>['com.android.dialer']);
  });

  test('first sign-in with empty cloud keeps local data and uploads it',
      () async {
    final s = await buildSession(auth: FakeAuthService.verified(uid: 'u1'));
    addTearDown(s.dispose);
    // Preferences must be wired the same way main.dart wires them.
    s.wireProviders();

    final controller = s.start();
    await pumpEventQueue(times: 30);
    expect(controller.activeUid, 'u1');
    expect(s.tasks.tasks.single.title, 'Local task');

    await s.cloud.flush();
    expect(s.sync.pushedTasks, <String>['u1']);
    expect(s.sync.pushedSettings, <String>['u1']);
    expect(s.sync.pushedStats, <String>['u1']);
    expect(s.sync.pushedAllowed, <String>['u1']);
    expect(s.cloud.phase, SyncPhase.synced);

    // The owner is remembered so the next account on this device is treated
    // as a different person.
    expect(
      s.store.readString(CloudSessionController.lastOwnerKey),
      'u1',
    );
  });

  test('a different account with empty cloud does not inherit local data',
      () async {
    final s = await buildSession(auth: FakeAuthService.verified(uid: 'u1'));
    addTearDown(s.dispose);
    s.wireProviders();
    final controller = s.start();
    await pumpEventQueue(times: 30);
    await s.cloud.flush();
    expect(s.tasks.pendingCount, 1);

    s.auth.signOut();
    await pumpEventQueue(times: 10);
    expect(controller.activeUid, isNull);
    expect(s.cloud.uid, isNull);
    expect(s.cloud.phase, SyncPhase.localOnly);

    s.auth.emitSignedIn(uid: 'u2', email: 'second@mento.app');
    await pumpEventQueue(times: 30);
    expect(controller.activeUid, 'u2');
    expect(s.sync.pulls, 2);
    // Local data from u1 is wiped instead of being uploaded to u2.
    expect(s.tasks.tasks, isEmpty);
    expect(s.tasks.currentStreak, 0);
    await s.cloud.flush();
    expect(s.sync.pushedTasks.last, 'u2');
    expect(
      s.store.readString(CloudSessionController.lastOwnerKey),
      'u2',
    );
  });

  test('unverified and signed-out users never sync', () async {
    final unverified = await buildSession(auth: FakeAuthService.unverified());
    addTearDown(unverified.dispose);
    final c1 = unverified.start();
    await pumpEventQueue(times: 20);
    expect(c1.activeUid, isNull);
    expect(unverified.cloud.uid, isNull);
    expect(unverified.sync.pulls, 0);

    // Verifying later starts the sync for that user.
    unverified.auth.emitSignedIn(uid: 'user_1', email: 'new@mento.app');
    await pumpEventQueue(times: 30);
    expect(c1.activeUid, 'user_1');
    expect(unverified.sync.pulls, 1);

    final signedOut = await buildSession(auth: FakeAuthService.signedOut());
    addTearDown(signedOut.dispose);
    final c2 = signedOut.start();
    await pumpEventQueue(times: 20);
    expect(c2.activeUid, isNull);
    expect(signedOut.sync.pulls, 0);
    expect(signedOut.cloud.canSync, isFalse);
  });

  test('failed cloud pull keeps local data and queues an upload', () async {
    final sync = RecordingCloudSyncService()..pullError = Exception('offline');
    final s = await buildSession(auth: FakeAuthService.verified(uid: 'u1'), sync: sync);
    addTearDown(s.dispose);
    s.wireProviders();

    final controller = s.start();
    await pumpEventQueue(times: 30);
    expect(controller.activeUid, 'u1');
    expect(s.tasks.tasks.single.title, 'Local task');
    expect(s.cloud.phase, SyncPhase.pending);

    await s.cloud.flush();
    expect(s.sync.pushedTasks, <String>['u1']);
    expect(s.cloud.phase, SyncPhase.synced);
  });

  test('cloud upload failure bumps failureSerial and keeps queue pending',
      () async {
    final sync = RecordingCloudSyncService()..pushError = Exception('denied');
    final s = await buildSession(auth: FakeAuthService.verified(uid: 'u1'), sync: sync);
    addTearDown(s.dispose);
    s.wireProviders();

    final controller = s.start();
    await pumpEventQueue(times: 30);
    expect(controller.activeUid, 'u1');
    final before = s.cloud.failureSerial;

    await s.cloud.flush();
    expect(s.cloud.failureSerial, before + 1);
    expect(s.cloud.phase, SyncPhase.pending);
    // Local data is untouched by a failed upload.
    expect(s.tasks.tasks.single.title, 'Local task');
  });
}
