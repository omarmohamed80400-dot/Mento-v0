import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'local_store.dart';

/// Where the app should route the user.
enum AuthStatus {
  /// Still restoring the cached Firebase session.
  loading,

  /// No signed-in user.
  signedOut,

  /// Signed in, but the email has not been verified yet.
  unverified,

  /// Signed in and verified; the main app is available.
  verified,
}

/// UI-facing snapshot of the signed-in Firebase user.
@immutable
class MentoAuthUser {
  const MentoAuthUser({
    required this.uid,
    required this.email,
    this.displayName,
    this.photoUrl,
    this.emailVerified = false,
  });

  final String uid;
  final String email;
  final String? displayName;
  final String? photoUrl;
  final bool emailVerified;

  /// Profile used by "Continue offline": there is no Firebase account, so the
  /// user counts as signed in and verified and everything stays on-device.
  static const MentoAuthUser offlineLocal = MentoAuthUser(
    uid: 'local-offline',
    email: '',
    emailVerified: true,
  );

  factory MentoAuthUser.fromFirebase(User user) {
    return MentoAuthUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      photoUrl: user.photoURL,
      emailVerified: user.emailVerified,
    );
  }
}

/// Result of an auth action. [errorKey] is a translation key from
/// `AppStrings`, or null on success/cancellation.
class AuthResult {
  const AuthResult.success() : errorKey = null, cancelled = false;
  const AuthResult.error(this.errorKey) : cancelled = false;
  const AuthResult.cancelled() : errorKey = null, cancelled = true;

  final String? errorKey;
  final bool cancelled;

  bool get isSuccess => errorKey == null && !cancelled;
}

/// Firebase Auth wrapper.
///
/// If Firebase was not initialised at startup (no generated options / missing
/// google-services.json), every method fails gracefully with
/// `auth.notConfigured` so the UI can explain what is missing instead of
/// crashing. In that situation the user can still call [continueOffline] to
/// unlock the app with a local-only profile; the choice is remembered in
/// [LocalStore.offlineModeKey] until they sign out.
class AuthService extends ChangeNotifier {
  AuthService({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    this.googleServerClientId,
    LocalStore? store,
  })  : _auth = firebaseAuth,
        _googleSignIn = googleSignIn,
        _store = store;

  FirebaseAuth? _auth;
  final GoogleSignIn? _googleSignIn;
  final LocalStore? _store;
  final String? googleServerClientId;

  StreamSubscription<User?>? _authSub;
  bool _googleInitialized = false;
  bool _disposed = false;
  bool _offline = false;
  DateTime? _lastVerificationEmailAt;

  AuthStatus _status = AuthStatus.loading;
  MentoAuthUser? _user;
  String? _initializationMessage;

  AuthStatus get status => _status;
  MentoAuthUser? get user => _user;
  bool get isSignedIn => _user != null;
  bool get isVerified => _user?.emailVerified ?? false;
  bool get isEmailVerified => _user?.emailVerified ?? false;

  /// True while the app is unlocked through [continueOffline] (no account,
  /// local-only data, no cloud sync).
  bool get isOffline => _offline;

  /// Non-null when Firebase could not initialise; value is a translation key.
  String? get initializationMessage => _initializationMessage;

  bool get isFirebaseReady => _auth != null;

  /// Cooldown remaining for resending the verification email.
  Duration get resendCooldownRemaining {
    final last = _lastVerificationEmailAt;
    if (last == null) return Duration.zero;
    final elapsed = DateTime.now().difference(last);
    const cooldown = Duration(seconds: 60);
    return elapsed >= cooldown ? Duration.zero : cooldown - elapsed;
  }

  /// Unlocks the app on this device without an account.
  ///
  /// Nothing is uploaded: cloud sync stays off for the local profile and the
  /// choice survives restarts until [signOut] is called.
  Future<void> continueOffline() async {
    try {
      await _store?.writeString(LocalStore.offlineModeKey, 'true');
    } catch (_) {
      // Persistence is best-effort; the session still opens for this run.
    }
    if (_disposed) return;
    _offline = true;
    _initializationMessage = null;
    _user = MentoAuthUser.offlineLocal;
    _setStatus(AuthStatus.verified);
  }

  /// Restores a previous offline session, or the cached Firebase user, and
  /// starts listening for auth changes.
  Future<void> bootstrap() async {
    _setStatus(AuthStatus.loading, notify: false);
    // A previous "Continue offline" choice wins over everything else so the
    // app reopens straight into the local profile.
    if (_readOfflineFlag()) {
      _offline = true;
      _initializationMessage = null;
      _user = MentoAuthUser.offlineLocal;
      _setStatus(AuthStatus.verified);
      return;
    }
    try {
      if (_auth == null && Firebase.apps.isNotEmpty) {
        _auth = FirebaseAuth.instance;
      }
    } catch (_) {
      _auth = null;
    }

    if (_auth == null) {
      _initializationMessage = 'auth.notConfigured';
      _user = null;
      _setStatus(AuthStatus.signedOut);
      return;
    }

    _initializationMessage = null;
    await _authSub?.cancel();
    _authSub = _auth!.authStateChanges().listen(_onAuthUser, onError: (_) {});
    _onAuthUser(_auth!.currentUser);
  }

  bool _readOfflineFlag() {
    try {
      return _store?.readString(LocalStore.offlineModeKey) == 'true';
    } catch (_) {
      return false;
    }
  }

  /// Leaves offline mode and forgets the persisted choice.
  Future<void> _leaveOffline() async {
    _offline = false;
    try {
      await _store?.remove(LocalStore.offlineModeKey);
    } catch (_) {
      // The in-memory state is already cleared.
    }
  }

  void _onAuthUser(User? user) {
    // While offline, any stray Firebase callback is ignored: only signOut()
    // ends the local session.
    if (_disposed || _offline) return;
    if (user == null) {
      _user = null;
      _setStatus(AuthStatus.signedOut);
      return;
    }
    final mapped = MentoAuthUser.fromFirebase(user);
    _user = mapped;
    _setStatus(
      mapped.emailVerified ? AuthStatus.verified : AuthStatus.unverified,
    );
  }

  void _setStatus(AuthStatus next, {bool notify = true}) {
    _status = next;
    if (notify && !_disposed) notifyListeners();
  }

  /// Keeps the cached [user] in sync after a manual reload.
  void _refreshUser(User? user) {
    if (_disposed) return;
    if (user == null) {
      _user = null;
      _setStatus(AuthStatus.signedOut);
      return;
    }
    final mapped = MentoAuthUser.fromFirebase(user);
    _user = mapped;
    _setStatus(
      mapped.emailVerified ? AuthStatus.verified : AuthStatus.unverified,
    );
  }

  // ---------------------------------------------------------------------
  // Email + password
  // ---------------------------------------------------------------------

  Future<AuthResult> signIn({required String email, required String password}) async {
    final auth = _auth;
    if (auth == null) return const AuthResult.error('auth.notConfigured');
    try {
      await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return const AuthResult.success();
    } on FirebaseAuthException catch (e) {
      return AuthResult.error(_mapAuthError(e));
    } catch (_) {
      return const AuthResult.error('auth.genericError');
    }
  }

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) return const AuthResult.error('auth.notConfigured');
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) return const AuthResult.error('auth.genericError');
      final cleanName = name.trim();
      if (cleanName.isNotEmpty) {
        await user.updateDisplayName(cleanName);
      }
      await user.sendEmailVerification();
      _lastVerificationEmailAt = DateTime.now();
      await user.reload();
      _refreshUser(auth.currentUser);
      return const AuthResult.success();
    } on FirebaseAuthException catch (e) {
      return AuthResult.error(_mapAuthError(e));
    } catch (_) {
      return const AuthResult.error('auth.genericError');
    }
  }

  Future<AuthResult> sendPasswordResetEmail(String email) async {
    final auth = _auth;
    if (auth == null) return const AuthResult.error('auth.notConfigured');
    try {
      await auth.sendPasswordResetEmail(email: email.trim());
      return const AuthResult.success();
    } on FirebaseAuthException catch (e) {
      // Never reveal whether a particular email is registered.
      if (e.code == 'user-not-found') return const AuthResult.success();
      return AuthResult.error(_mapAuthError(e));
    } catch (_) {
      return const AuthResult.error('auth.genericError');
    }
  }

  // ---------------------------------------------------------------------
  // Google Sign-In (google_sign_in 7.x)
  // ---------------------------------------------------------------------

  Future<AuthResult> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null) return const AuthResult.error('auth.notConfigured');
    try {
      final google = _googleSignIn ?? GoogleSignIn.instance;
      if (!_googleInitialized) {
        await google.initialize(serverClientId: googleServerClientId);
        _googleInitialized = true;
      }
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return const AuthResult.error('auth.googleNotConfigured');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await auth.signInWithCredential(credential);
      final user = userCredential.user;
      if (user != null && (user.displayName == null || user.displayName!.isEmpty)) {
        final fallback = account.displayName;
        if (fallback != null && fallback.isNotEmpty) {
          await user.updateDisplayName(fallback);
        }
      }
      return const AuthResult.success();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return const AuthResult.cancelled();
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError) {
        return const AuthResult.error('auth.googleNotConfigured');
      }
      return const AuthResult.error('auth.googleFailed');
    } on FirebaseAuthException catch (e) {
      return AuthResult.error(_mapAuthError(e));
    } catch (_) {
      return const AuthResult.error('auth.googleFailed');
    }
  }

  // ---------------------------------------------------------------------
  // Email verification
  // ---------------------------------------------------------------------

  /// Reloads the Firebase user and returns true once the email is verified.
  Future<bool> checkVerification() async {
    final auth = _auth;
    if (auth == null) return false;
    final current = auth.currentUser;
    if (current == null) return false;
    try {
      await current.reload();
      final refreshed = auth.currentUser;
      _refreshUser(refreshed);
      return refreshed?.emailVerified ?? false;
    } catch (_) {
      return auth.currentUser?.emailVerified ?? false;
    }
  }

  /// Returns false when the 60-second cooldown is still active.
  Future<AuthResult> resendVerificationEmail() async {
    final auth = _auth;
    if (auth == null) return const AuthResult.error('auth.notConfigured');
    final current = auth.currentUser;
    if (current == null) return const AuthResult.error('auth.notSignedIn');
    if (resendCooldownRemaining > Duration.zero) {
      return const AuthResult.error('auth.cooldownActive');
    }
    try {
      await current.sendEmailVerification();
      _lastVerificationEmailAt = DateTime.now();
      if (!_disposed) notifyListeners();
      return const AuthResult.success();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'too-many-requests') {
        // Firebase throttles; align the local cooldown with the server.
        _lastVerificationEmailAt = DateTime.now();
        if (!_disposed) notifyListeners();
      }
      return AuthResult.error(_mapAuthError(e));
    } catch (_) {
      return const AuthResult.error('auth.genericError');
    }
  }

  // ---------------------------------------------------------------------
  // Profile + sign out
  // ---------------------------------------------------------------------

  Future<void> updateDisplayName(String name) async {
    final current = _auth?.currentUser;
    if (current == null) return;
    try {
      await current.updateDisplayName(name.trim());
      _refreshUser(_auth?.currentUser);
    } catch (_) {
      // Non-critical; the old name remains.
    }
  }

  /// Signs out of Firebase (or leaves offline mode) and clears any cached
  /// Google session. Callers must check the focus lock before invoking this.
  Future<void> signOut() async {
    await _leaveOffline();
    final auth = _auth;
    try {
      if (_googleInitialized) {
        await (_googleSignIn ?? GoogleSignIn.instance).signOut();
      }
    } catch (_) {
      // Google session cleanup is best-effort.
    }
    if (auth != null) {
      await auth.signOut();
    }
    _user = null;
    _setStatus(AuthStatus.signedOut);
  }

  static String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'auth.invalidEmail';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'auth.invalidCredentials';
      case 'email-already-in-use':
        return 'auth.emailInUse';
      case 'weak-password':
        return 'auth.weakPassword';
      case 'too-many-requests':
        return 'auth.tooManyRequests';
      case 'network-request-failed':
        return 'auth.networkError';
      case 'user-disabled':
        return 'auth.userDisabled';
      case 'requires-recent-login':
        return 'auth.recentLogin';
      case 'operation-not-allowed':
        return 'auth.providerDisabled';
      default:
        return 'auth.genericError';
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    super.dispose();
  }
}
