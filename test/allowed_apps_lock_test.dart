import 'package:flutter_test/flutter_test.dart';
import 'package:mento/controllers/shield_controller.dart';
import 'package:mento/services/cloud_context.dart';
import 'package:mento/services/detox_platform.dart';
import 'package:mento/services/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_support.dart';

/// Fake platform that mirrors the native guard: whitelist writes are rejected
/// while a native session is running.
class _SessionAwareFakePlatform extends FakeDetoxPlatform {
  @override
  Future<List<String>> setAllowedApps(List<String> packages) async {
    if (endAt != null) {
      throw const DetoxPlatformException('SESSION_ACTIVE');
    }
    return super.setAllowedApps(packages);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ShieldController> buildShield(FakeDetoxPlatform platform) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = await LocalStore.open();
    final cloud = CloudContext();
    final shield = ShieldController(
      platform: platform,
      store: store,
      cloud: cloud,
    );
    addTearDown(shield.dispose);
    addTearDown(cloud.dispose);
    await shield.load();
    return shield;
  }

  test('allowed apps can be saved before locking', () async {
    final platform = FakeDetoxPlatform();
    final shield = await buildShield(platform);

    await shield.saveAllowedPackages(<String>['com.android.dialer']);
    expect(platform.allowed, <String>['com.android.dialer']);
    expect(shield.allowedPackages, <String>['com.android.dialer']);
  });

  test('allowed apps are frozen while a session is locked', () async {
    final platform = FakeDetoxPlatform();
    final shield = await buildShield(platform);
    await shield.saveAllowedPackages(<String>['com.android.dialer']);

    shield.setSessionLocked(true);
    expect(shield.sessionLocked, isTrue);

    await expectLater(
      shield.saveAllowedPackages(<String>[
        'com.android.dialer',
        'com.example.notes',
      ]),
      throwsA(isA<AllowedAppsLockedException>()),
    );
    expect(platform.allowed, <String>['com.android.dialer']);
    expect(shield.allowedPackages, <String>['com.android.dialer']);
  });

  test('cloud whitelist arriving mid-session is applied after unlocking',
      () async {
    final platform = FakeDetoxPlatform();
    final shield = await buildShield(platform);
    await shield.saveAllowedPackages(<String>['com.android.dialer']);

    shield.setSessionLocked(true);
    await shield.applyCloud(<String>['com.example.notes']);
    expect(platform.allowed, <String>['com.android.dialer']);
    expect(shield.allowedPackages, <String>['com.android.dialer']);

    shield.setSessionLocked(false);
    await pumpEventQueue();
    expect(platform.allowed, <String>['com.example.notes']);
    expect(shield.allowedPackages, <String>['com.example.notes']);

    // Editable again once the session has ended.
    await shield.saveAllowedPackages(<String>['com.android.dialer']);
    expect(platform.allowed, <String>['com.android.dialer']);
  });

  test('native SESSION_ACTIVE rejection locks the whitelist in the controller',
      () async {
    final platform = _SessionAwareFakePlatform()
      ..endAt = DateTime.now().add(const Duration(minutes: 25));
    final shield = await buildShield(platform);

    await expectLater(
      shield.saveAllowedPackages(<String>['com.android.dialer']),
      throwsA(isA<AllowedAppsLockedException>()),
    );
    expect(shield.sessionLocked, isTrue);
    expect(platform.allowed, isEmpty);
  });
}
