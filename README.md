# Mento — Focus deeper. Scroll less.

Mento is a productivity and digital-detox app built with **Flutter** (Dart UI, state, persistence) and **Kotlin** (Android enforcement engine). It pairs a large, calm focus timer with a native "Focus Shield" that blocks distracting apps, a smart task list with a daily streak, a small companion character whose mood follows your workload, and a Calculus Emergency Exit that makes quitting a focus session deliberately inconvenient.

- **Package:** `com.omar.mento`
- **UI languages:** English (LTR) and Arabic (RTL), switchable instantly in Settings
- **Themes:** Obsidian dark (default) and light
- **Platforms:** Android is the primary target (Detox enforcement is Android-only). The timer, tasks, auth and stats also run on web/desktop; blocking features degrade gracefully.
- **Docs:** see [`docs/`](docs/) — the [application manual](docs/DOCUMENTATION.md), the [code guide](docs/CODE_GUIDE.md), and the [slide deck](docs/presentation.html) (open in a browser, ← / → to navigate, P to print to PDF).

---

## Features

| Area | What it does |
| --- | --- |
| **Focus timer** | 1 minute up to 6 months (26 weeks). Quick presets plus a custom month/day/hour/minute picker. Wall-clock countdown that survives backgrounding and reboot. |
| **Focus Lock (Detox)** | A native foreground service watches the foreground app and brings Mento's Focus Lock screen to the front when a distracting app opens during a session. Whitelisted apps stay available. |
| **Break mode** | Pauses focus and lowers the shield for a configurable break. Break time is added to the end of the session, so no focus time is lost. |
| **Calculus Emergency Exit** | The only sanctioned way to end a session early: solve a generated definite integral. Wrong answers trigger a progressive cooldown (15 s, 30 s, 60 s … capped at 5 min), raise the difficulty, and persist across relaunches. |
| **Smart Tasks** | Create, edit, complete, filter (All / To do / Today / Done) tasks with focus lengths and optional deadlines. A Mon–Sun strip shows the week at a glance. |
| **Streak & stats** | Daily streak derived from per-day completion and focus activity; weekly focus bar chart on the Shield tab. |
| **Mento Companion** | One mascot with four moods — `idle`, `focus`, `overdue`, `celebrate` — driven live by the pending task count and session state. |
| **Auth** | Firebase Auth with email + password, Google Sign-In, password reset, and **mandatory email verification** before the app unlocks. In a build without Firebase configuration, the login screen offers **Continue offline** instead (local-only profile, no account). |
| **Persistence** | Everything is stored locally first (SharedPreferences) and mirrored per user to Cloud Firestore under `users/{uid}` with a debounced, retrying upload queue. |
| **Settings** | Language (English / العربية), theme (Dark / Light / System), default focus & break lengths, mini timer pill, permission shortcuts, allowed apps, cloud sync status, and sign-out that is blocked while a Focus Lock session is running. |

---

## Project layout

```
lib/
  main.dart                     App bootstrap (Firebase, fonts, providers, wiring)
  theme/                        Colors, MentoPalette ThemeExtension, AppTheme
  l10n/                         EN/AR string tables, delegates, date/time formatting
  models/                       Pure data: MentoTask, AppSettings, FocusMath, CompanionState…
  services/                     Auth, cloud sync, local store, MethodChannel bridge,
                                Calculus Emergency Exit (questions + policy)
  controllers/                  ChangeNotifier state: Settings, Tasks, Shield, Focus,
                                Companion, CloudSession (auth → sync bridge)
  widgets/                      Reusable UI: HourglassShieldLogo, FocusDial, MentoCompanion,
                                WeekStrip, TaskTile, sheets (duration, allowed apps,
                                emergency exit, task editor), MiniTimerPill…
  screens/
    auth/                       AuthGate, LoginScreen, RegisterScreen,
                                EmailVerificationScreen
    home_shell.dart             Focus / Tasks / Shield tabs, mini pill, Focus Lock
                                route, session summary
    focus_screen.dart           Timer dial, Focus Lock toggle, breaks, allowed apps
    focus_lock_screen.dart      Blocking screen shown on native lock events
    tasks_screen.dart           Smart Tasks
    shield_screen.dart          Focus Shield dashboard
    settings_screen.dart        Settings

android/app/src/main/kotlin/com/omar/mento/
  MainActivity.kt               Hosts the Flutter engine + MethodChannel("com.omar.mento/detox") handlers
  detox/
    DetoxChannel.kt             Permission checks, settings intents, app-icon encoding
    DetoxPrefs.kt               Shared prefs shared with Flutter (FlutterSharedPreferences)
    DetoxBlockerService.kt      Foreground service polling UsageStatsManager
    MentoAccessibilityService.kt Optional instant foreground-app detection
    BootReceiver.kt             Re-arms an active session after reboot

test/
  focus_and_calculus_test.dart  FocusMath + EmergencyExitPolicy + question generator
  focus_controller_test.dart    Timer, break, completion, restore, emergency exit
  cloud_session_test.dart       Auth → cloud pull/push, account switching, failures
  l10n_and_companion_test.dart  EN/AR key parity, companion mood logic
  offline_auth_test.dart        Real AuthService offline mode (persist / sign out)
  allowed_apps_lock_test.dart   Whitelist frozen during a focus session (controller + native rejection)
  app_flow_test.dart            Widget tests for auth, offline entry, tabs, lock screen, settings
  widget_test.dart              App smoke tests, animated companion mount, reduce-motion handling
```

---

## Getting started

### Prerequisites

- Flutter 3.50+ (Dart 3.10+), Android SDK, JDK 17
- An Android device or emulator (Android 7.0 / API 24 or newer) for Detox features

```bash
flutter pub get
flutter run            # on an attached Android device / emulator
```

All fonts (Changa for headings/numbers, Rubik for body) ship in `assets/fonts/`, and `GoogleFonts.config.allowRuntimeFetching = false` is set in `main.dart`, so the app never downloads fonts at runtime.

### Firebase setup (required for real accounts and cloud sync)

The app is written to boot **without** Firebase so you can try it immediately: the login screen explains that Firebase is not configured and offers **Continue offline**, which unlocks the whole app with a local-only profile (no account, no cloud sync). Via the Dart API, Firebase calls return `auth.notConfigured`. To enable real authentication and sync:

1. Create a Firebase project and add an **Android** app with package name `com.omar.mento` (and a **Web** app if you target web).
2. Place the generated `google-services.json` in `android/app/`. The Android Gradle setup (`com.google.gms.google-services`) picks it up automatically.
3. For web/desktop, add the Firebase web options and call `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` in `main.dart` (or run `flutterfire configure`).
4. In the Firebase console enable **Email/Password** and **Google** sign-in providers. For Google Sign-In on Android, add your debug/release SHA-1 fingerprints to the Android app, and pass the web client ID used as the server client ID when needed:

   ```bash
   flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=xxxxx.apps.googleusercontent.com
   ```

### Firestore data model & rules

```
users/{uid}                 { settings: map, stats: map, allowedPackages: string[], updatedAt }
users/{uid}/tasks/{taskId}  full task document (id, title, durationMinutes, done flags, deadlines…)
```

Suggested security rules:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
      match /tasks/{taskId} {
        allow read, write: if request.auth != null && request.auth.uid == uid;
      }
    }
  }
}
```

Sync rules in the app:

- Only **verified Firebase** users sync; unverified accounts, signed-out users and offline profiles stay local-only.
- On first verified sign-in the cloud profile is pulled. If the cloud is empty, the local profile is uploaded there.
- If a **different** account signs in on the same device and has no cloud data, the previous owner's local tasks/stats are wiped rather than uploaded to the new account.
- Uploads are best-effort: a failed upload keeps the queue pending, shows a one-time notice, and retries; local data is never discarded on failure.

### Offline mode (no account, no Firebase)

When Firebase is not configured, the login screen shows **Continue offline** instead of the email/Google form. Tapping it opens a verified local profile:

- Everything (tasks, streak, focus sessions, settings, allowed apps) is stored on the device only, and the cloud queue stays idle — nothing is pulled or uploaded.
- The choice is saved under `mento_offline_mode_v1`, so the app reopens in offline mode after a restart.
- **Sign Out** in Settings (still blocked while a Focus Lock session is running) leaves offline mode and returns to the login screen.
- Once `google-services.json` is added and the app is rebuilt, the offline button is no longer offered and the verified Firebase account flow is the way in again. An offline session left on the same install just needs a sign-out.

Tests: `test/offline_auth_test.dart` covers the real `AuthService` offline path; `test/app_flow_test.dart` covers the login-screen entry, the offline Settings profile and sign-out.

### Optional demo mode (screenshots / previews)

```bash
flutter run --dart-define=MENTO_DEMO=true          # seeds 5 tasks, a 7-day streak and weekly focus stats on first launch
flutter run --dart-define=MENTO_TAB=tasks          # opens on the Tasks tab (or: shield)
```

---

## Android configuration

### Permissions (`AndroidManifest.xml`)

| Permission | Why |
| --- | --- |
| `PACKAGE_USAGE_STATS` | Detect which app is in the foreground (the user grants "Usage access" in system settings). |
| `SYSTEM_ALERT_WINDOW` | Bring the Focus Lock screen to the front instantly ("Display over other apps"). |
| `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_SPECIAL_USE` | Keep the Detox engine alive during a session. |
| `RECEIVE_BOOT_COMPLETED` | Re-arm a session that is still running after a reboot. |
| `POST_NOTIFICATIONS` | Ongoing "Focus Shield is on" notification (Android 13+). |
| `<queries>` launcher intent | List launchable apps with names and icons for the Allowed Apps picker. |

### Detox architecture

- **MethodChannel `com.omar.mento/detox`** (Dart side: `lib/services/detox_platform.dart`, native side: `detox/DetoxChannel.kt`):
  `getInstalledApps`, `setAllowedApps`, `getAllowedPackages`, `launchApp`, `getPermissionStatus`, `openPermissionSettings`, `requestNotificationPermission`, `startDetox`, `stopDetox`, `rescheduleDetox`, `setBreak`, `getDetoxState`. Native → Dart callback: `onFocusLock({packageName})`.
- **`DetoxBlockerService`** is a foreground service that polls `UsageStatsManager.queryEvents()` roughly every 350 ms. An optional **AccessibilityService** can be enabled for faster detection. When a distracting app comes to the foreground during an active session it brings `MainActivity` to the front and reports the blocked package so Flutter can present the Focus Lock screen.
- **Whitelist:** apps in the allowed list, the IME, SystemUI, in-call/telecom packages, and Mento itself are never blocked. While the session is on a break or inactive, nothing is blocked. `launchApp` checks the whitelist/grace window, records a short grace timestamp, and starts the app with `FLAG_ACTIVITY_NEW_TASK`.
- **State shared with Flutter** lives in `FlutterSharedPreferences` (`flutter.detox_end_ms`, `flutter.break_end_ms`, `flutter.detox_blocked_count`, `flutter.allowed_packages`) using epoch-millisecond timestamps.
- **Reboot:** `BootReceiver` checks `detox_end_ms > now` and restarts the service, so a running session survives a restart.

> **Note:** The native engine is intentionally strict. On first use, grant **Usage access**, **Display over other apps**, and (optional) **accessibility** from the Shield tab. Without the first two, Mento can still run the timer ("Timer only" / "Start timer anyway"), but apps won't be blocked.

---

## Testing

```bash
flutter analyze        # static analysis (lib + test)
flutter test           # unit + widget tests
flutter build apk --debug
```

The tests use in-memory fakes (`test/test_support.dart`) for Firebase Auth, Firestore sync and the native Detox channel, so they run without any device or Firebase project.

> **Windows build note:** `android/gradle.properties` sets `kotlin.incremental=false` and `kotlin.compiler.execution.strategy=in-process`. Without these, a cancelled Gradle build can leave Kotlin cache files locked and plugin compilation fails with `Could not close incremental caches`. Remove them for faster incremental builds on macOS/Linux.

---

## Verification status & known limitations

- **Checked in this workspace:** `flutter analyze` (`lib/` and `test/` clean; only 4 notices in the stale root `main.dart`), `flutter test` (61 tests passing) and `flutter build apk --debug` (Kotlin + resources + manifest compile and merge into `build/app/outputs/flutter-apk/app-debug.apk`).
- **Firebase** is not configured in this repository (no `google-services.json` / web options), so real sign-in, email delivery and Firestore sync have not been exercised end-to-end; the code paths are covered by tests using fakes.
- **On-device Detox blocking** (foreground service, UsageStats polling, overlay bring-to-front, accessibility, OEM battery optimizations) cannot be verified without an Android device or emulator. Verify on real hardware before release.
- **Release signing** still uses the debug keystore from the project template — configure a proper signing key before publishing.
- On non-Android platforms the Shield features are disabled with explanatory UI; the timer, tasks, companion, settings and auth remain functional.
