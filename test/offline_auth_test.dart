import 'package:flutter_test/flutter_test.dart';
import 'package:mento/services/auth_service.dart';
import 'package:mento/services/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Exercises the real [AuthService] offline path (no fakes, no Firebase
/// project): "Continue offline" must open a verified local profile, survive a
/// relaunch, and be cleared by signing out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('continueOffline opens a local verified session and persists it',
      () async {
    final store = await LocalStore.open();
    final auth = AuthService(store: store);
    await auth.bootstrap();

    // No Firebase project in this environment: account sign-in is unavailable.
    expect(auth.isFirebaseReady, isFalse);
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.isOffline, isFalse);
    final notConfigured =
        await auth.signIn(email: 'omar@mento.app', password: 'secret123');
    expect(notConfigured.errorKey, 'auth.notConfigured');

    await auth.continueOffline();
    expect(auth.isOffline, isTrue);
    expect(auth.status, AuthStatus.verified);
    expect(auth.user?.uid, 'local-offline');
    expect(auth.isEmailVerified, isTrue);
    expect(store.readString(LocalStore.offlineModeKey), 'true');
    auth.dispose();

    // Relaunching (a fresh service on the same storage) restores offline mode
    // without consulting Firebase.
    final reopened = AuthService(store: store);
    await reopened.bootstrap();
    expect(reopened.isOffline, isTrue);
    expect(reopened.status, AuthStatus.verified);
    expect(reopened.user?.uid, 'local-offline');

    // Signing out clears the persisted choice for the next launch.
    await reopened.signOut();
    expect(reopened.isOffline, isFalse);
    expect(reopened.status, AuthStatus.signedOut);
    expect(reopened.user, isNull);
    reopened.dispose();

    final afterSignOut = AuthService(store: store);
    await afterSignOut.bootstrap();
    expect(afterSignOut.isOffline, isFalse);
    expect(afterSignOut.status, AuthStatus.signedOut);
    expect(afterSignOut.isFirebaseReady, isFalse);
    afterSignOut.dispose();
  });
}
