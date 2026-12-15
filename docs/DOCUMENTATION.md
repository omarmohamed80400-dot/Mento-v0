# Mento — Application Documentation

> **Mento — Focus deeper. Scroll less.**
> A Flutter + Kotlin Android app that combines a long-range focus timer, a native
> app-blocking "Focus Shield", a task list with streaks, a moody companion
> mascot, and a deliberately hard Calculus Emergency Exit for quitting early.

| | |
| --- | --- |
| Package | `com.omar.mento` |
| Version | `1.0.0+1` |
| Flutter / Dart | Flutter 3.50+, Dart 3.14+ (`sdk: ^3.14.2`) |
| UI languages | English (LTR) and Arabic (RTL), instant switch |
| Themes | Obsidian dark (default) and light |
| Primary platform | Android 7.0+ (API 24+). Timer, tasks, auth and UI also run on web/desktop; blocking is Android-only |

---

## 1. What Mento does

Mento is three tools that reinforce each other:

1. **A focus timer** you can set from 1 minute up to 6 months (26 weeks),
   with wall-clock accuracy that survives backgrounding and reboot.
2. **A Focus Shield** — a native Android foreground service that watches the
   foreground app and pulls you back to Mento's **Focus Lock** screen when you
   open a distracting app during a session. Only apps you whitelisted before
   locking stay reachable.
3. **Smart Tasks + streak** — a small task manager whose completion and focus
   history drive a daily streak, a weekly focus chart, and the mood of the
   **Mento Companion** mascot.

A session can only be ended early through the **Calculus Emergency Exit**:
solve a generated definite integral. Wrong answers trigger an escalating
cooldown (15 s, 30 s, 60 s … capped at 5 min), raise the difficulty, and
survive app restarts.

---

## 2. Feature tour

| Area | What it does | Where in the UI |
| --- | --- | --- |
| **Focus timer** | 1 min → 6 months. Presets and a custom month/day/hour/minute picker. | Focus tab, `FocusDial` |
| **Focus Lock (Detox)** | Native foreground service blocks distracting apps during a session and shows the Focus Lock screen. | Focus tab toggle; automatic lock screen |
| **Break mode** | Pauses focus and the shield for the configured break; break time is added to the session end so no focus time is lost. | Focus tab while focusing |
| **Calculus Emergency Exit** | The only sanctioned early exit: solve a definite integral; wrong answers add cooldown and difficulty. | Emergency Exit sheet, reachable from Focus Lock and Focus tab |
| **Allowed Apps** | Pick the apps that remain usable during sessions. **Frozen for the whole session — editable only before you lock.** | Focus tab, Shield tab, Settings → Allowed apps |
| **Smart Tasks** | Create, edit, complete, filter (All / To do / Today / Done) tasks with focus lengths and optional deadlines. Mon–Sun week strip. | Tasks tab |
| **Streak & stats** | Daily streak from task + focus activity; weekly focus bar chart. | Shield tab, Tasks header |
| **Mento Companion** | Mascot with four moods (`idle`, `focus`, `overdue`, `celebrate`) driven live by tasks and session state. | Focus, Tasks banner, Focus Lock, summary dialog |
| **Auth** | Firebase Auth with email/password, Google Sign-In, password reset, and mandatory email verification. Falls back to **Continue offline** when Firebase is not configured. | AuthGate → Login / Register / Verify |
| **Persistence** | Local-first via SharedPreferences; mirrored per user to Cloud Firestore with a debounced, retrying upload queue. | Transparent |
| **Settings** | Language, theme, default focus/break lengths, mini timer pill, permission shortcuts, allowed apps, cloud sync status, sign-out (blocked during a session), account. | Gear icon in Focus / Shield app bars |
| **Design** | Custom `MentoPalette` ThemeExtension, bundled Changa + Rubik fonts, reduced-motion support, branded launcher icon, splash, and web icons. | Everywhere |

---

## 3. Screen map

```
MentoApp
└─ AuthGate  (picks one of four states)
   ├─ loading   → _AuthSplash
   ├─ signedOut → LoginScreen ──→ RegisterScreen
   ├─ unverified→ EmailVerificationScreen
   └─ verified  → HomeShell
                  ├─ Tab 0  FocusScreen
                  │          ├─ FocusDial (timer)
                  │          ├─ Focus Lock switch + break controls
                  │          ├─ AllowedAppsLauncher
                  │          ├─ DurationPickerSheet (modal)
                  │          ├─ EmergencyExitSheet (modal)
                  │          └─ SettingsScreen (push)
                  ├─ Tab 1  TasksScreen
                  │          ├─ CompanionBanner
                  │          ├─ WeekStrip
                  │          ├─ TaskTiles + filters
                  │          └─ TaskEditorSheet (modal)
                  ├─ Tab 2  ShieldScreen
                  │          ├─ Shield status + weekly focus chart
                  │          ├─ Setup checklist (permissions)
                  │          ├─ AllowedAppsLauncher
                  │          └─ SettingsScreen (push)
                  ├─ MiniTimerPill (floats over all tabs when enabled)
                  ├─ FocusLockScreen (fullscreen route on native block events)
                  └─ Session summary dialog (when a session ends)
```

---

## 4. Architecture

Mento uses a layered **UI → Controller → Service → Platform** design. Each layer
only knows about the one below it, and every external dependency (Firebase,
native channel, SharedPreferences) sits behind an interface so tests can swap
in fakes.

```
┌──────────────────────────────────────────────────────────────────────┐
│  UI        screens/ · widgets/           (Flutter widgets, Material 3)│
│            context.watch / context.read → rebuilds on change          │
├──────────────────────────────────────────────────────────────────────┤
│  State     controllers/                  (ChangeNotifier + Provider)  │
│            Settings · Tasks · Focus · Shield · Companion · CloudSession│
├──────────────────────────────────────────────────────────────────────┤
│  Domain    models/ · services/           (pure Dart, mostly no widgets)│
│            MentoTask · FocusMath · CalculusQuestionGenerator          │
│            AuthService · CloudContext · CloudSyncService · LocalStore │
│            DetoxPlatform (abstract)                                    │
├──────────────────────────────────────────────────────────────────────┤
│  Bridge    MethodChannelDetoxPlatform    channel com.omar.mento/detox │
├──────────────────────────────────────────────────────────────────────┤
│  Native    android/…/kotlin/…            (Kotlin, Android only)        │
│            MainActivity · DetoxChannel · DetoxPrefs                   │
│            DetoxBlockerService · MentoAccessibilityService · BootReceiver│
└──────────────────────────────────────────────────────────────────────┘
```

### Folder-by-folder

| Path | Responsibility |
| --- | --- |
| `lib/main.dart` | Boot: fonts, Firebase (optional), `LocalStore`, `AuthService`, `MentoApp`; `MultiProvider` setup; `_MentoRoot` wires controllers together and restores state |
| `lib/theme/` | `AppColors`, `MentoPalette` (ThemeExtension), `AppTheme.light/dark` |
| `lib/l10n/` | `AppStrings` (EN + AR tables), `AppStringsDelegate`, date formatting |
| `lib/models/` | Pure data: `MentoTask`, `AppSettings`, `FocusMath` + `DurationParts`, `CompanionState` / `CompanionMood`, `InstalledApp` |
| `lib/services/` | `LocalStore` (SharedPreferences wrapper), `AuthService`, `CloudContext` + `CloudSyncService`, `DetoxPlatform` (+ MethodChannel impl), `CalculusQuestionGenerator` + `EmergencyExitPolicy` |
| `lib/controllers/` | `FocusController`, `TasksController`, `ShieldController`, `SettingsController`, `CompanionController`, `CloudSessionController` |
| `lib/widgets/` | Reusable UI: `HourglassShieldLogo`, `FocusDial`, `MentoCompanion`, `CompanionBanner`, `WeekStrip`, `TaskTile`, `MiniTimerPill`, `MentoCard`, `MentoPill`, `SettingTiles`, and the four modal sheets |
| `lib/screens/` | `HomeShell`, `FocusScreen`, `FocusLockScreen`, `TasksScreen`, `ShieldScreen`, `SettingsScreen`, and `auth/*` |
| `android/app/src/main/kotlin/com/omar/mento/` | Native enforcement: `MainActivity.kt` (channel handler), `detox/DetoxChannel.kt`, `DetoxPrefs.kt`, `DetoxBlockerService.kt`, `MentoAccessibilityService.kt`, `BootReceiver.kt` |
| `test/` | 61 unit + widget tests using in-memory fakes |
| `assets/fonts/` | Bundled Changa and Rubik fonts (never fetched at runtime) |
| `docs/` | This manual, `CODE_GUIDE.md`, and `presentation.html` |

> **Heads-up:** the file `main.dart` in the project root is a stale duplicate
> from an earlier single-file version. The real entry point is
> `lib/main.dart`. Ignore the root file (it produces 4 analyzer notices).

### Who owns what

| Controller | Owns | Persists to | Talks to |
| --- | --- | --- | --- |
| `SettingsController` | language, theme, default focus/break minutes, focus-lock default, mini pill | `mento_settings_v1` + Firestore `settings` | `LocalStore`, `CloudContext` |
| `TasksController` | task list, per-day stats, streak, weekly focus | `mento_tasks_v1`, `mento_stats_v1` + Firestore | `LocalStore`, `CloudContext` |
| `FocusController` | timer phase, `endAt`, break, blocked count, emergency exit state, completion summary | `mento_session_v1`, emergency keys | `DetoxPlatform`, `LocalStore` |
| `ShieldController` | installed apps, permissions snapshot, allowed packages, **session lock flag** | native prefs (Android) or fallback key + Firestore `allowedPackages` | `DetoxPlatform`, `LocalStore`, `CloudContext` |
| `CompanionController` | derived mood + timed celebration | — (pure derived state) | none |
| `CloudSessionController` | bridges auth changes to pull/push and owner switching | `lastOwnerKey` | `AuthService`, `CloudContext`, Tasks/Settings/Shield/Focus |

---

## 5. App boot

`lib/main.dart` → `main()`:

1. `WidgetsFlutterBinding.ensureInitialized()`; disables runtime Google Fonts
   fetching; sets the system bar style.
2. Opens `LocalStore` (SharedPreferences).
3. Tries `Firebase.initializeApp()`. **Failure is not fatal** — the app logs and
   continues with `NoopCloudSyncService`.
4. Creates `CloudContext` with either `FirestoreCloudSyncService` or the no-op.
5. Creates `AuthService(store: store)` and calls `bootstrap()` (restores a saved
   offline session or the Firebase user).
6. Creates `MethodChannelDetoxPlatform()`.
7. `runApp(MentoApp(...))`. `MentoApp.build` wraps everything in `MultiProvider`
   and shows `_MentoRoot` → `MaterialApp` → `AuthGate`.

`_MentoRoot` wires the controllers *after the first frame* (`_wire`):

- registers the cloud upload providers (`tasks`, `stats`, `settings`, `allowed`);
- `focus.onFocusRecorded → tasks.recordFocusSession`;
- `focus.onSessionCompleted → companion.celebrate(focus)`;
- `tasks.onTaskCompleted → companion.celebrate(task)`;
- `platform.onBlockedCallback → focus.handleBlockedEvent`;
- listens to Tasks and Focus to keep `CompanionController` and
  `ShieldController.setSessionLocked(focus.isSessionActive)` in sync;
- `focus.applyDefaults(...)` from settings, then `focus.restore()`, then
  `shield.load()`;
- on app resume (`didChangeAppLifecycleState`): `focus.syncWithPlatform()`,
  `shield.refreshPermissions()`, and flush pending cloud uploads.

---

## 6. Focus session lifecycle

### Timer model

`FocusController` stores a `FocusPhase` (`idle`, `focusing`, `onBreak`) and an
**absolute** `_endAt` timestamp. The displayed remaining time is always
`_endAt - now`. A `Timer.periodic(250 ms)` only exists to decide *when to
repaint* (it notifies at most once per second) and to detect expiry.

Why absolute time? Sleeping the phone, backgrounding the app, or killing the
process cannot "pause" the clock. `restore()` reconciles three sources of truth
on launch: persisted Dart session (`mento_session_v1`), native prefs
(`flutter.detox_end_ms`), and the current clock. If the end time has passed
while Mento was closed, the session is finalised as **completed**.

### Starting

`FocusScreen` → `FocusController.start()`:

1. Guard: only when `idle` and not already `_starting`.
2. `endAt = now + selectedMinutes`.
3. If the Focus Lock toggle is on, `await platform.startDetox(endAt)`.
   Failure is reported (`lockUnavailable`, `lockFailed`, or a platform code)
   but the timer still starts — `lockActive == false`.
4. Store `_focusTotal`, `_endAt`, `_startedAt`, phase `focusing`, reset the
   blocked count and emergency penalties, persist, start the ticker.
5. The screen reads `FocusStartResult` and, if the lock failed, offers to
   retry or continue "timer only".

### Break mode

`startBreak()` adds the break length (capped at remaining focus) to `_endAt`,
sets `_breakUntil = now + break`, phase `onBreak`, reschedules the native
session end, and tells native to pause blocking. `resumeFromBreak()` ends it
early: `_endAt = now + remainingFocus`, clear break, resume native.
`_finishBreak()` runs when the break timer expires.

### Completing

`_completeSession()` reads the native blocked count, stops the native shield,
clears state and the persisted session, resets emergency penalties, calls
`onFocusRecorded(total, completed: true)` (→ Tasks stats/streak) and
`onSessionCompleted()` (→ companion celebration), then publishes a
`CompletionSummary` with an incrementing `serial`. `HomeShell` watches that
serial and shows the summary dialog.

### Calculus Emergency Exit

`submitEmergencyAnswer(text)`:

- During a cooldown → returns `EmergencyOutcome.cooldown` with seconds left.
- Correct → `endSessionEarly()` (records partial focus with
  `completed: false`, `emergency: true`), resets penalties, returns `correct`
  with the explanation.
- Wrong → `_wrongAnswers += 1`, cooldown = `15 s × 2^(n-1)` capped at 300 s,
  next question at `difficultyFor(n)` (0 → 0 wrong, 1 → level 1, ≥2 → level 2),
  persisted to `mento_emergency_wrong_v1` and `mento_emergency_cooldown_v1`
  so killing the app does not clear the penalty.

Question generator (`lib/services/calculus_emergency_exit.dart`):

| Level | Integral | Answer |
| --- | --- | --- |
| 0 | ∫₀ᵇ (2ax + c) dx | a·b² + c·b |
| 1 | ∫₀ᵇ (3ax² + c) dx | a·b³ + c·b |
| 2 | ∫₀ᵇ (4ax³ + c) dx | a·b⁴ + c·b |

Each question has 4 plausible positive options; the answer is always exact.

---

## 7. The Focus Shield on Android

### The bridge

Channel: **`com.omar.mento/detox`** (`lib/services/detox_platform.dart` ↔
`MainActivity.kt`). Non-Android platforms get `null`/`unsupported`, which lets
the rest of the app degrade gracefully.

| Dart method | Native handler | Purpose |
| --- | --- | --- |
| `getInstalledApps` | `getInstalledApps` | Launchable apps with names + base64 PNG icons (off UI thread) |
| `setAllowedApps` | `setAllowedApps` | Persist whitelist; **rejects with `SESSION_ACTIVE` while a session runs** |
| `getAllowedPackages` | `getAllowedPackages` | Read whitelist back |
| `launchApp` | `launchApp` | Launch only whitelisted apps during a session (grace window) |
| `getPermissionStatus` | `DetoxChannel.permissionStatus` | Android flag + usageStats, overlay, notifications, accessibility |
| `openPermissionSettings` | `DetoxChannel.openPermissionSettings` | Deep-link to system settings pages |
| `requestNotificationPermission` | `requestNotificationPermission` | Android 13+ POST_NOTIFICATIONS prompt |
| `startDetox` | `startDetox` | Write `detox_end_ms`, start the foreground service |
| `stopDetox` | `stopDetox` | Clear `detox_end_ms`, stop service |
| `rescheduleDetox` | `rescheduleDetox` | Move session end (breaks extend it) |
| `setBreak` | `setBreak` | Set/clear `break_end_ms` (blocking paused) |
| `getDetoxState` | `detoxState` | Snapshot: supported, active, endAt, breakUntil, blockedCount, allowedPackages |
| *native → Dart* | `channel.invokeMethod("onFocusLock", {packageName})` | Told Flutter to show the Focus Lock screen |

If the native lock intent arrives before Dart has attached its callback, the
package name is queued (`_pendingBlockedPackage`) and replayed as soon as
`onBlockedCallback` is set.

### Shared Preferences between Dart and Kotlin

Both layers read and write the **same file** (`FlutterSharedPreferences`), so
there is one source of truth and no sync protocol:

| Key | Writer | Meaning |
| --- | --- | --- |
| `flutter.detox_end_ms` | Dart (via native), native on expiry | Session end (epoch ms); `0` = inactive |
| `flutter.break_end_ms` | Dart → native | Break end (epoch ms); blocking paused while `> now` |
| `flutter.detox_blocked_count` | native | Blocks during current session |
| `flutter.allowed_packages` | Dart plugin / native writes both forms | Whitelist in Flutter's JSON-list encoding |
| `detox_allowed_packages` | native | String-set fallback mirror |

`DetoxPrefs.kt` replicates `shared_preferences`' JSON list format
(`VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!` + JSON array) and always uses
`commit()` so a process death cannot lose an edit.

### `DetoxBlockerService` (foreground service)

- `onStartCommand`: enters foreground with an ongoing "Focus Shield is on"
  notification, stops itself if `detox_end_ms <= now`, otherwise starts
  polling on a dedicated `HandlerThread`.
- Every **350 ms** (`POLL_INTERVAL_MS`): checks expiry, queries
  `UsageStatsManager.queryEvents()` for the current foreground package, runs
  `handleForeground`, refreshes the notification.
- `handleForeground(pkg, now)` — ignore rules in order:
  1. blank package;
  2. on a break (`break_end_ms > now`);
  3. Mento itself;
  4. package is in the live `allowedPackages` set;
  5. protected system UI (SystemUI, in-call/telecom/dialer during a call, the
     active keyboard/IME);
  6. within 2.5 s of a whitelisted launch (`lastAllowedLaunchTimestamp`);
  7. same package blocked less than 1.2 s ago (`BLOCK_COOLDOWN_MS` dedupe).
- Otherwise: increment blocked count, launch `MainActivity` with
  `EXTRA_FOCUS_LOCK` + `EXTRA_BLOCKED_PACKAGE`
  (`NEW_TASK | REORDER_TO_FRONT | SINGLE_TOP`), update the notification.
- `MainActivity.consumeLockIntent` stores the pending package; `onNewIntent`
  and `configureFlutterEngine` deliver `onFocusLock` to Dart.
- **`MentoAccessibilityService`** (optional) pushes instant window changes to
  the service so detection is not limited to the 350 ms poll.
- **`BootReceiver`** re-arms the service after a reboot if a session is still
  running (`detox_end_ms > now`).
- Expiry: `DetoxPrefs.expireSession` clears end/break, keeps the blocked count
  for the summary, posts a completion notification, stops the service.

### Focus Lock screen

`HomeShell` watches `focus.blockEventSerial` and `focus.summary.serial`. When
a native block event arrives during an active session it pushes
`FocusLockScreen` as a fullscreen dialog route. The screen shows the blocked
app's name, the companion in the right mood, an **Allowed Apps** card
(`AllowedAppsLauncher(canEdit: false)` — tiles can open whitelisted apps, the
list cannot be edited), and the **Emergency Exit** action. `Back to Mento`
closes it.

### Required Android permissions

| Permission | Why |
| --- | --- |
| `PACKAGE_USAGE_STATS` | Detect the foreground app ("Usage access") |
| `SYSTEM_ALERT_WINDOW` | Bring Focus Lock to the front ("Display over other apps") |
| `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_SPECIAL_USE` | Keep the blocker alive |
| `RECEIVE_BOOT_COMPLETED` | Re-arm a running session after reboot |
| `POST_NOTIFICATIONS` | Ongoing shield notification (Android 13+) |
| `<queries>` launcher intent | List launchable apps for the Allowed Apps picker |

---

## 8. Allowed Apps are frozen during a session

**Rule:** the whitelist may only be changed *before* locking. Once a session
is active (including breaks), the list is read-only and nothing — not the lock
screen, not Settings, not a cloud sync — can change it mid-session.

Enforced at three layers:

1. **UI**
   - `AllowedAppsLauncher(canEdit: ...)` hides the "Choose apps" button and
     shows a lock note (`lock.appsLockedHint`). Focus passes `idle`, Shield
     passes `!sessionLive`, Focus Lock always passes `false`.
   - Settings disables the Allowed apps row while `focus.isSessionActive`
     and shows a lock icon + `lock.appsLockedShort`.
   - `showAllowedAppsSheet()` refuses to open during a session and shows a
     snack (`lock.appsLockedSheet`).
2. **Controller** (`ShieldController`)
   - `setSessionLocked(bool)` is toggled by `_MentoRoot._onFocusChanged` from
     `focus.isSessionActive`.
   - `saveAllowedPackages()` throws `AllowedAppsLockedException` while locked.
   - `applyCloud()` (cloud pull) stores the incoming list in
     `_pendingCloudAllowed` and applies it automatically when the lock lifts.
   - If native answers `SESSION_ACTIVE`, the controller locks itself too and
     throws the same exception.
3. **Native** (`MainActivity.setAllowedApps`)
   - If `DetoxPrefs.getEndAtMs(this) > System.currentTimeMillis()`, returns
     `result.error("SESSION_ACTIVE", …)` without writing anything.

When the session ends (`focus.isSessionActive == false`), everything unlocks
and any pending cloud whitelist is applied.

---

## 9. Tasks, streak, and companion

### `MentoTask`

Immutable model with `copyWith` and three serialisations:
`toLocalJson`/`fromLocalJson` (epoch millis, for SharedPreferences) and
`toFirestore`/`fromFirestore` (`Timestamp`, `FieldValue.serverTimestamp`).
Helpers: `isOverdue`, `isDueOn(day)`, `hasDeadlineTodayOrPast`.

### `TasksController`

- CRUD (`addTask`, `updateTask`, `deleteTask`, `toggleTask`), filtering and
  sorting, persisted on every mutation.
- Stats (`mento_stats_v1`): per-day focus seconds (`_dailyFocusSeconds`) and
  completed counts. `recordFocusSession(seconds, completed: …)` is called from
  `FocusController.onFocusRecorded`.
- `currentStreak`, `longestStreak`, `todayFocusSeconds`, `totalFocusSeconds`,
  `weekFocusSeconds`, `formattedWeeklyHours`.
- `seedDemoData` seeds 5 tasks, a 7-day streak and weekly focus on first launch
  (`--dart-define=MENTO_DEMO=true`).
- `applyCloud(...)` merges remote data; `resetForNewOwner()` wipes local data
  when a different account signs in on the same device.

### `CompanionController`

Pure derived state (priority top to bottom):

```
celebrate (≈1.6 s override)  >  focus (session active)  >  overdue (pending or overdue > 0)  >  idle
```

`celebrate(kind)` sets a timer, bumps `celebrationSerial` (so the widget can
restart even for back-to-back celebrations), then returns to the derived mood.
The widget (`MentoCompanion`) is a `CustomPainter` mascot with breathing,
blinking and celebration bursts; it honours `animate` and the platform
reduce-motion flag (`MediaQuery.disableAnimations`). The reduce-motion flag is
cached in `didChangeDependencies()` because inherited widgets must not be read
in `initState()`.

---

## 10. Auth, offline mode, and cloud sync

### Auth states (`AuthService` → `AuthStatus`)

`loading → _AuthSplash`; `signedOut → LoginScreen`; `unverified →
EmailVerificationScreen`; `verified → HomeShell`.

- **Firebase configured** (`google-services.json` present, `Firebase.apps`
  non-empty): email/password, Google Sign-In, password reset, resend
  verification. Only `emailVerified` users reach the app.
- **Firebase not configured:** the login screen offers **Continue offline**.
  That writes `mento_offline_mode_v1` and opens a local-only verified profile
  (no cloud sync, queue idle). It survives restarts; Sign Out leaves offline
  mode and returns to login.

### Local-first persistence

Everything is written locally first (`LocalStore`), then mirrored to
Firestore if a verified Firebase user is signed in.

| Local key | Data |
| --- | --- |
| `mento_tasks_v1` | Task list JSON |
| `mento_stats_v1` | Per-day focus/completion stats |
| `mento_settings_v1` | `AppSettings` JSON |
| `mento_session_v1` | Running focus session (absolute times) |
| `mento_emergency_wrong_v1`, `mento_emergency_cooldown_v1` | Emergency exit penalties |
| `mento_allowed_fallback_v1` | Whitelist on non-Android / channel failure |
| `mento_offline_mode_v1` | Offline profile flag |

### Cloud sync

- **`CloudContext`** holds `uid` and four dirty flags. A mutation calls
  `markTasksDirty()` etc. → `phase = pending` → debounce **800 ms** →
  `flush()` pushes only dirty sections via `CloudSyncService`
  (`pushSettings`, `pushAllowedPackages`, `pushStats`, `pushTasks`). Failure
  keeps flags dirty, sets `phase = pending`, increments `failureSerial` (used
  for a one-time UI notice), and never discards local data. `flush()` is
  retried on app resume / explicit retry.
- **`CloudSessionController`** listens to auth. For a verified Firebase user
  it pulls `users/{uid}`:
  - has remote data → apply to tasks/settings/shield, update focus defaults;
  - different previous owner + empty cloud → **wipe** the previous owner's
    local data (`resetForNewOwner`) instead of uploading it;
  - same/first owner with empty cloud → upload the local profile;
  - pull failure → keep local data and mark everything dirty for later upload.
  - Offline profiles never pull or push.
- Firestore layout:

```
users/{uid}                  { settings: map, stats: map, allowedPackages: string[], updatedAt }
users/{uid}/tasks/{taskId}   full task document
```

Security rules (suggested, from the README): allow read/write only when
`request.auth.uid == uid`.

---

## 11. Themes, localization, and branding

- **Colours:** `AppColors` (obsidian `#0B1120`, royal blue `#2563EB`, electric
  cyan `#38BDF8`, emerald, amber) feed `MentoPalette`, a `ThemeExtension`
  accessed via `context.palette`. Light and dark palettes share the widget code.
- **Strings:** `AppStrings` holds `en` and `ar` tables keyed by dotted names
  (e.g. `focus.startFocus`). `context.strings.t(key, args: …)` does lookup +
  `{placeholder}` substitution. Tests check EN/AR key parity. `GlobalMaterialLocalizations`
  delegates provide Material/Cupertino translations and RTL support.
- **Fonts:** Changa (headings/numbers) and Rubik (body) ship in
  `assets/fonts/`; runtime fetching is disabled.
- **App icon & splash:** generated from `mento/icon.jpeg`
  (cream `#F5F0E6` tile, navy shield, blue triangle, orange centre dot):
  - adaptive icon: `mipmap-anydpi-v26/ic_launcher.xml` with
    `@color/ic_launcher_background`, `@mipmap/ic_launcher_foreground`,
    `@mipmap/ic_launcher_monochrome` (themed icons, Android 13+);
  - legacy raster mipmaps `mipmap-*/ic_launcher.png` (48–192 px);
  - splash: `drawable/launch_background.xml` + `drawable-v21/…` show
    `drawable-nodpi/splash_mark.png` (a 104 dp rounded cream tile) centred on
    obsidian;
  - web: `web/favicon.png`, `web/icons/Icon-{192,512}.png` and maskable
    variants, `web/manifest.json` and `web/index.html` titled "Mento".

---

## 12. Running and building

Flutter in this workspace lives at `D:\dev\flutter\bin\flutter.bat`; from the
project folder (`New folder`):

```powershell
# Dependencies (only needed after editing pubspec)
D:\dev\flutter\bin\flutter.bat pub get

# Run on a connected Android device / emulator with hot reload
D:\dev\flutter\bin\flutter.bat run

# Build an installable debug APK
D:\dev\flutter\bin\flutter.bat build apk --debug --no-pub
# → build\app\outputs\flutter-apk\app-debug.apk

# Checks
D:\dev\flutter\bin\flutter.bat analyze --no-pub
D:\dev\flutter\bin\flutter.bat test --no-pub
```

Optional launch flags:

```powershell
flutter run --dart-define=MENTO_DEMO=true        # seed 5 tasks, streak, stats
flutter run --dart-define=MENTO_TAB=tasks        # open on Tasks (or shield)
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=xxxxx.apps.googleusercontent.com
```

### Installing on a phone

1. **Manual:** copy `app-debug.apk` to the phone (cable, Drive, chat to
   yourself), tap it in Files, allow "Install unknown apps" if asked, Install.
   Updating over an existing install keeps data.
2. **USB:** enable Developer options → USB debugging, connect, allow the
   prompt, then `flutter run` or
   `adb install -r build\app\outputs\flutter-apk\app-debug.apk`.

> Android's launcher sometimes caches the old icon after an update; restarting
> the launcher or re-adding the home-screen shortcut shows the new shield logo.
> A release build (`flutter build apk --release`) takes several minutes on this
> machine; the debug APK includes the same code and assets.

### Firebase setup (optional, for real accounts + sync)

1. Create a Firebase project, add an Android app with package `com.omar.mento`.
2. Put `google-services.json` in `android/app/` (the Gradle plugin picks it up).
3. Enable Email/Password and Google providers; add SHA-1 fingerprints for
   Google Sign-In on Android.
4. For web/desktop, configure Firebase options via `flutterfire configure`.

Until then the app runs in offline/demo mode with **Continue offline**.

---

## 13. Testing

```powershell
D:\dev\flutter\bin\flutter.bat test --no-pub
```

The suite has **61 tests** across eight test files plus one shared support
file; everything external is faked in
`test/test_support.dart` (Firebase Auth, Firestore sync, native Detox channel,
SharedPreferences mock values, 1170×2532 @3x test view).

| File | Covers |
| --- | --- |
| `focus_and_calculus_test.dart` | `FocusMath` parsing/formatting, `EmergencyExitPolicy` cooldowns, question generator (answer correctness, options, difficulty) |
| `focus_controller_test.dart` | Start/stop, break extension, completion, restore after process death, emergency exit outcomes |
| `allowed_apps_lock_test.dart` | Save before locking; rejection while locked; pending cloud whitelist applied after unlock; native `SESSION_ACTIVE` handling |
| `cloud_session_test.dart` | Auth → pull/push, apply remote, owner switch wipes local data, failure keeps local data |
| `l10n_and_companion_test.dart` | EN/AR key parity, companion mood priority and celebration timer |
| `offline_auth_test.dart` | Real `AuthService` offline path: persist, bootstrap, sign out |
| `app_flow_test.dart` | Widget flows: auth, offline entry, tabs, lock screen, allowed-apps freeze on Focus/Shield/Settings, emergency exit, settings, sign-out rules |
| `widget_test.dart` | App smoke tests, animated companion mount, reduce-motion handling |
| `test_support.dart` | Shared fakes and `pumpMentoApp(..., animate: false)` helper |

Current verification status in this workspace:

- `flutter analyze --no-pub`: `lib/` and `test/` clean; only 4 pre-existing
  `info` notices in the stale root `main.dart`.
- `flutter test --no-pub`: **61 passing**.
- `flutter build apk --debug --no-pub`: succeeds; the APK contains the new
  icon layers, splash mark, and the latest code.

---

## 14. Known limitations

- **Firebase is not configured in this repository.** Real sign-in, email
  delivery and Firestore sync have not been exercised end-to-end; they are
  covered by tests with fakes.
- **On-device blocking cannot be verified without a phone/emulator**: foreground
  service, UsageStats polling, overlay bring-to-front, accessibility and OEM
  battery optimisation behaviour must be tested on real hardware.
- **Release signing** still uses the debug keystore; configure a proper signing
  key before publishing.
- **Non-Android platforms** disable the Shield with explanatory UI; timer,
  tasks, companion, settings and auth still work.
- **Windows build note:** `android/gradle.properties` sets
  `kotlin.incremental=false` and
  `kotlin.compiler.execution.strategy=in-process` to avoid locked Kotlin cache
  files after cancelled builds. Gradle debug builds on this machine take
  roughly 5–7 minutes.

---

## 15. Glossary

| Term | Meaning |
| --- | --- |
| **Detox / Focus Shield** | The native app-blocking system and its allowed-apps whitelist |
| **Focus Lock screen** | Full-screen page shown when a distracting app is blocked |
| **Allowed apps** | Whitelisted packages that remain launchable during a session |
| **Break mode** | Temporary pause of focus + shield; extends the session end |
| **Emergency Exit** | Calculus challenge required to end a session early |
| **Companion** | The mascot whose mood reflects tasks and focus state |
| **Serial** | An incrementing counter used to signal "this event happened again" to listeners |
| **Provider / `ChangeNotifier`** | Flutter state pattern: controllers extend `ChangeNotifier`, widgets rebuild when `notifyListeners()` fires |
| **MethodChannel** | Flutter ↔ platform (Kotlin) RPC bridge |

---

*See also: [CODE_GUIDE.md](CODE_GUIDE.md) for a beginner-friendly tour of the
code, and [presentation.html](presentation.html) for the slide deck.*
