# Mento — How the Code Works (Learner's Guide)

This guide teaches you how Mento is built by reading the real code in this
project. You only need basic Dart/Flutter knowledge (widgets, `Future`,
classes). Read top to bottom once, then use the walkthroughs as reference.

---

## 1. The one mental model to remember

Mento is a loop:

```
   user taps a button
          │
          ▼
   Widget (screens/ or widgets/)  ── calls a method on ──▶  Controller (controllers/)
                                                                 │
                                         1. changes its private fields
                                         2. saves to LocalStore / native platform
                                         3. calls notifyListeners()
                                                                 │
          ┌──────────────────────────────────────────────────────┘
          ▼
   Every widget watching that controller (context.watch) rebuilds with the new state
```

**Widgets never own business data.** They read state from a controller and call
methods on it. Controllers never import widgets or `BuildContext`. They talk to
*services* (`LocalStore`, `DetoxPlatform`, `CloudContext`) through interfaces.
That separation is why 61 tests can run without a phone, Firebase, or a build.

There are three kinds of state in the app:

| Kind | Example | Where |
| --- | --- | --- |
| **Persistent / owned** | task list, timer session, settings | Controllers + `LocalStore` |
| **Derived** | companion mood, remaining time, streak | Computed getters / small controllers |
| **Ephemeral UI** | which tab is open, sheet visibility, search text | `State` inside widgets |

---

## 2. Six Flutter/Dart ideas Mento uses

### a. `StatelessWidget` vs `StatefulWidget`
- `LoginScreen`, `FocusDial`, `MentoCard` are stateless: output depends only on
  inputs.
- `FocusLockScreen`, `HomeShell`, `MentoCompanion`, `_MentoRoot` are stateful:
  they hold objects that live across rebuilds (animation controllers, route
  flags, `TextEditingController`s) and clean them up in `dispose()`.

### b. `Provider` + `ChangeNotifier`
Every controller `extends ChangeNotifier`. `main.dart` registers them:

```dart
ChangeNotifierProvider<FocusController>(
  create: (_) => FocusController(platform: widget.platform, store: widget.store),
),
```

In a widget:
- `context.watch<FocusController>()` → **subscribe**: rebuild when it notifies.
- `context.read<FocusController>()` → **one-off**: call a method, listen to
  events, or use inside callbacks. Never `watch` inside `initState`.

### c. `async` / `await` and firing without waiting
Almost everything touching storage or Android is asynchronous
(`Future<...>`). When order matters, `await`. When a method doesn't need the
result, the code uses `unawaited(...)` to say "intentionally not awaited" —
e.g. `unawaited(focus.syncWithPlatform())` on app resume.

### d. Immutable models + `copyWith`
`MentoTask` has `final` fields and no setters. To change a task you build a new
one:

```dart
final updated = task.copyWith(isCompleted: true, completedAt: DateTime.now());
```

You can't accidentally share a mutated object between the UI and the cloud
queue. Serialisation lives on the model too: `toLocalJson()` for
SharedPreferences, `toFirestore()` for the cloud.

### e. `MethodChannel` — calling Kotlin from Dart
Flutter and the Android native layer run in different worlds. A
`MethodChannel('com.omar.mento/detox')` is an RPC pipe:

- Dart → Kotlin: `_channel.invokeMethod<bool>('startDetox', {...})`
- Kotlin → Dart: `channel.invokeMethod("onFocusLock", mapOf("packageName" to pkg))`

`MethodChannelDetoxPlatform` hides the pipe behind an abstract class
`DetoxPlatform`. Tests pass `FakeDetoxPlatform` instead, so nothing needs a
device.

### f. Wall-clock time instead of counting ticks
The timer does **not** do `remaining = remaining - 1s` each second. It stores
`_endAt = DateTime`, and `remaining` is always `endAt - now`. The 250 ms timer
just decides when to repaint. This is why the countdown survives backgrounding,
process death and reboot, and it's a pattern worth copying for any long timer.

---

## 3. Reading order (about 2 hours)

| Step | File | Why |
| --- | --- | --- |
| 1 | `lib/models/focus_math.dart` | Pure functions, no Flutter state. Run `flutter test test/focus_and_calculus_test.dart` as you read |
| 2 | `lib/models/task.dart` | A clean immutable model with three serialisations |
| 3 | `lib/services/local_store.dart` | Thin wrapper around SharedPreferences; see all storage keys |
| 4 | `lib/controllers/companion_controller.dart` | The smallest controller: input → derived mood → `notifyListeners()` |
| 5 | `lib/main.dart` | Boot sequence, provider tree, `_MentoRoot._wire()` (where controllers meet) |
| 6 | `lib/screens/auth/auth_gate.dart` | How the app picks the first screen from one enum |
| 7 | `lib/screens/home_shell.dart` | Tabs, Focus Lock route, summary dialog |
| 8 | `lib/controllers/focus_controller.dart` | The heart of the app (722 lines, read in two passes) |
| 9 | `lib/services/detox_platform.dart` | The bridge contract + the pending-callback trick |
| 10 | `lib/controllers/shield_controller.dart` | Whitelist, permissions, the session lock |
| 11 | `lib/widgets/allowed_apps_sheet.dart` | UI guard + sheet; `AllowedAppsLauncher` |
| 12 | `android/.../MainActivity.kt` → `detox/DetoxBlockerService.kt` → `DetoxPrefs.kt` | The Kotlin enforcement engine |
| 13 | `lib/services/cloud_context.dart` → `controllers/cloud_session_controller.dart` | Offline-first sync queue |
| 14 | `lib/services/auth_service.dart` | Real Firebase vs offline profile |
| 15 | `test/test_support.dart` + `test/app_flow_test.dart` | How to test screens with fakes |

---

## 4. Walkthrough 1 — pressing "Start Focus"

**UI** — `lib/screens/focus_screen.dart` builds a button in the idle state.
When tapped it calls `_start(context)` (or similar) which:

```dart
final result = await context.read<FocusController>().start();
```

**Controller** — `lib/controllers/focus_controller.dart` (`start()`, line 485):

```dart
if (_phase != FocusPhase.idle) { ... alreadyRunning ... }
if (_starting) return ...;
_starting = true;
_safeNotify();                       // spinner on

final now = _clock();
final total = Duration(minutes: _selectedMinutes);
final endAt = now.add(total);
final wantLock = _lockEnabled;
var lockOn = false;
if (wantLock) {
  try {
    lockOn = await _platform.startDetox(endAt);   // Kotlin call
    if (!lockOn) errorCode = 'lockUnavailable';
  } on DetoxPlatformException catch (e) { errorCode = e.code; }
  catch (_) { errorCode = 'lockFailed'; }
}

_focusTotal = total;
_endAt = endAt;
_phase = FocusPhase.focusing;
_lockRequested = wantLock;
_lockActive = lockOn;
...
await _resetEmergency();             // fresh session = clean slate
await _persistSession();             // saved under mento_session_v1
_ensureTicker();                     // starts Timer.periodic(250ms)
_starting = false;
_safeNotify();                       // UI rebuilds showing countdown
return FocusStartResult(started: true, lockActive: lockOn, errorCode: errorCode);
```

Notice the design choices:

- **The timer still starts if blocking fails.** `lockOn` is reported through
  `FocusStartResult` so the screen can offer "Start timer anyway" or a retry.
  A missing permission never breaks focus.
- `_starting` prevents a double tap from launching two native sessions.
- `_clock` is injectable (`DateTime Function()? clock`). Tests pass a fake clock
  and advance time by hand instead of waiting in real time. That's a trick
  worth learning.

**Rendering** — `FocusScreen` does
`final focus = context.watch<FocusController>();` and passes
`focus.remaining` and `focus.progress` to `FocusDial`. It doesn't compute time
itself.

### The tick

```dart
// _onTick(), line 263
final second = max(0, end.difference(now).inSeconds);
if (second != _lastNotifiedSecond) {   // at most one rebuild per second
  _lastNotifiedSecond = second;
  _safeNotify();
}
if (!end.isAfter(now)) unawaited(_completeSession());
```

Timers repainting 4× per second would be wasteful; comparing whole seconds
reduces it to one rebuild per second while still detecting expiry within
250 ms.

---

## 5. Walkthrough 2 — a distracting app gets blocked

This is the most "native" flow in the app. Follow the numbers:

```
DetoxBlockerService (Kotlin, foreground service)
  │ every 350 ms: UsageStatsManager.queryEvents() → foreground package
  │ handleForeground(pkg): apply whitelist rules
  │   not allowed?  →  startActivity(MainActivity + EXTRA_FOCUS_LOCK + EXTRA_BLOCKED_PACKAGE)
  ▼
MainActivity (Kotlin)
  │ consumeLockIntent(intent)     → pendingBlockedPackage = pkg
  │ deliverPendingLock()          → channel.invokeMethod("onFocusLock", {packageName})
  ▼
MethodChannelDetoxPlatform (Dart, lib/services/detox_platform.dart)
  │ _handleNativeCall("onFocusLock") → _onBlocked?.call(pkg)
  │ (if Dart isn't ready yet: store in _pendingBlockedPackage and replay when
  │  onBlockedCallback is assigned)
  ▼
main.dart _MentoRoot._wire():
  │ platform.onBlockedCallback = (pkg) => unawaited(focus.handleBlockedEvent(pkg));
  ▼
FocusController.handleBlockedEvent(pkg)   (line 762)
  │ _lastBlockedPackage = pkg;
  │ _blockEventSerial++;         ← "an event happened" counter
  │ _safeNotify();
  │ state = await getDetoxState();  _blockedCount = state.blockedCount;
  ▼
HomeShell (lib/screens/home_shell.dart)
     watches blockEventSerial; when it increases during an active session,
     Navigator.push(FocusLockScreen(packageName: pkg))
```

Why a **serial** instead of a `bool showLock`? A boolean can't distinguish
"new event" from "old event". The screen records the last serial it reacted to
(`_lastBlockSerial`) and acts only when the number changes. A second block
event while the lock is already open still increases the serial, so the shell
knows to re-present. The same trick is used for completion summaries
(`summary.serial`), cloud failures (`failureSerial`) and celebrations
(`celebrationSerial`). This is a common Flutter pattern for one-shot events.

On the Kotlin side, `DetoxBlockerService.handleForeground` (line 175) returns
early for: blank packages, breaks, Mento itself, whitelisted apps, SystemUI /
incoming call / IME, a 2.5 s launch grace window, and a 1.2 s duplicate-block
cooldown. Only after all of those does it count the block and pull the Activity
forward.

---

## 6. Walkthrough 3 — the allowed-apps lock (defence in depth)

The rule is "you can choose allowed apps before you lock, never during a
session". One UI check would be easy to bypass (deep link, stale screen, cloud
pull), so the rule is enforced at three levels.

**Layer 1 — UI.** `AllowedAppsLauncher` (in
`lib/widgets/allowed_apps_sheet.dart`) takes `canEdit`:

```dart
if (canEdit)
  TextButton.icon(
    onPressed: () => showAllowedAppsSheet(context),
    ...
  ),
if (!canEdit) ... lock note (lock.appsLockedHint) ...
```

Callers pass what they know:
- `FocusScreen`: `AllowedAppsLauncher(canEdit: idle)`
- `ShieldScreen`: `AllowedAppsLauncher(canEdit: !sessionLive)`
- `FocusLockScreen`: `AllowedAppsLauncher(canEdit: false)` (always read-only)
- `SettingsScreen`: row `onTap` is `null` while `focus.isSessionActive` and the
  subtitle changes to `lock.appsLockedShort`.

And the sheet function itself checks first:

```dart
if (context.read<FocusController>().isSessionActive) {
  showMentoSnack(context, s.t('lock.appsLockedSheet'));
  return Future<bool?>.value(null);
}
```

**Layer 2 — Controller.** Who decides `sessionLocked`? `_MentoRoot._onFocusChanged`
in `lib/main.dart`:

```dart
context.read<ShieldController>().setSessionLocked(focus.isSessionActive);
```

`ShieldController.saveAllowedPackages()` (line 134):

```dart
if (_sessionLocked) throw const AllowedAppsLockedException();
...
try {
  final stored = await _platform.setAllowedApps(clean);
  _allowedPackages = List<String>.unmodifiable(stored);
} on DetoxPlatformException catch (error) {
  if (error.code == 'SESSION_ACTIVE') {     // native also refused
    _sessionLocked = true;
    notifyListeners();
    throw const AllowedAppsLockedException();
  }
  ... fallback ...
}
```

Cloud sync must not break the rule either. `applyCloud()` (line 174):

```dart
if (_sessionLocked) {
  _pendingCloudAllowed = List<String>.of(packages);
  return;
}
```

and `setSessionLocked(false)` re-applies `_pendingCloudAllowed` when the lock
lifts. The sheet catches `AllowedAppsLockedException` and shows the same snack.

**Layer 3 — Native.** `MainActivity.setAllowedApps` (Kotlin):

```kotlin
if (DetoxPrefs.getEndAtMs(this) > System.currentTimeMillis()) {
    result.error("SESSION_ACTIVE",
        "Allowed apps cannot be changed during a focus session", null)
    return
}
```

Even a compromised or out-of-date Dart layer cannot change the whitelist while
`flutter.detox_end_ms` is in the future. The Dart test
`test/allowed_apps_lock_test.dart` exercises all three: controller rejection,
deferred cloud apply, and the native `SESSION_ACTIVE` code.

**Lesson:** put a security/integrity rule where the data lives, then mirror it
in the UI for a good experience. Don't rely on hiding a button.

---

## 7. Walkthrough 4 — saving the whitelist (normal case)

```
AllowedAppsSheet (Search, checkboxes)
  │ _save(): context.read<ShieldController>().saveAllowedPackages(_selected.toList())
  ▼
ShieldController.saveAllowedPackages()
  │ clean: trim, drop empty, dedupe, sort
  │ Android → _platform.setAllowedApps(clean)          → MethodChannel
  │            on DetoxPlatformException → LocalStore.writeFallbackAllowedApps(clean)
  │ other platforms → LocalStore.writeFallbackAllowedApps(clean)
  │ notifyListeners(); _cloud.markAllowedDirty();
  ▼
MainActivity.setAllowedApps(arguments, result)
  │ validate + reject if session active
  │ DetoxPrefs.writeAllowedPackages(this, clean)       (commit())
  │ DetoxBlockerService.activeInstance?.updateAllowedPackages(clean)   ← hot swap
  │ return the cleaned list
```

`DetoxPrefs` writes to the same SharedPreferences file Flutter's
`shared_preferences` plugin uses, so `getAllowedPackages()` returns it without
any extra sync. The native engine also **hot-swaps** its in-memory set so a
change takes effect immediately for the next poll.

---

## 8. Walkthrough 5 — local-first cloud sync

Every controller saves locally first and then marks its slice dirty.

```dart
// CloudContext (lib/services/cloud_context.dart)
void _markDirty(VoidCallback apply) {
  apply();
  if (_uid == null) { _phase = SyncPhase.localOnly; _safeNotify(); return; }
  _phase = SyncPhase.pending;
  _safeNotify();
  _scheduleFlush();                     // debounce 800 ms
}
```

`flush()` uploads each dirty section with its registered provider, in order:
settings → allowed → stats → tasks. If any push throws, the remaining flags
stay set, the phase returns to `pending`, `failureSerial` increments and
`onFlushFailed` fires (the UI shows a one-time notice). Nothing is lost: the
queue simply retries later (debounce, app resume, manual retry, or next edit).

`CloudSessionController` is the policy layer between auth and the queue:

- Only **verified Firebase** users get a `uid`. Offline profiles and
  unverified accounts never sync.
- On sign-in → `_cloud.service.pull(uid)`. Has remote data → `applyCloud(...)`
  on Tasks/Settings/Shield. Empty cloud + **new owner** → wipe previous
  user's local data, never upload it under the new account. Empty cloud +
  same/first owner → `markAllDirty()` to upload the local profile.
- Pull failure → keep local data, mark everything dirty, upload later.

Reading these two files together teaches a solid offline-first pattern:
**local write is the source of truth; the cloud is a best-effort mirror with a
dirty queue.**

---

## 9. Walkthrough 6 — the companion crash (a debugging lesson)

The original bug: opening a screen that mounted the animated companion crashed
with

```
dependOnInheritedWidgetOfExactType<MediaQuery>() ... was called before
_MentoCompanionState.initState() completed.
```

**Why:** `_MentoCompanionState.initState()` called `_syncLoops()`, which read
`_canAnimate`, which read `MediaQuery.maybeOf(context)`. In Flutter,
`initState()` runs *before* the widget is attached to the tree, so inherited
widgets (`MediaQuery`, `Theme`, `Provider`) don't exist yet. Reading them in
`initState` throws.

**Fix** (`lib/widgets/mento_companion.dart`):

```dart
bool _reduceMotion = false;
bool get _canAnimate => widget.animate && !_reduceMotion;

@override
void initState() {
  super.initState();
  // create controllers only; no inherited-widget reads
  _celebration = AnimationController(...);
  ...
}

@override
void didChangeDependencies() {
  super.didChangeDependencies();
  _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  _syncLoops();                 // safe: the element is mounted now
}
```

`didChangeDependencies()` is Flutter's designated place for reading inherited
widgets and re-running whenever they change (e.g. the user enables
"Remove animations"). Controllers are created in `initState`; whether they run
is decided in `didChangeDependencies`.

Two more lessons from this bug:

- **The "99419 pixels overflow" was a symptom**, not a separate layout bug: the
  huge red error widget replaced the screen's content. Fix the root exception
  first.
- **Tests missed it** because `pumpMentoApp` hard-coded `animate: false` (the
  browser never animated, so `_syncLoops` never touched `MediaQuery` in the
  test path). The fix added `animate: true` coverage in
  `test/widget_test.dart`: "animated companion mounts on the Tasks tab without
  errors" and "companion respects the platform reduce-motion setting". When a
  test fake hides a code path, add a test that uses the real path.

---

## 10. How to add something yourself (checklist)

**Example: add a "Keep screen on during focus" setting.**

1. **Model** — `lib/models/app_settings.dart`: add a `final bool keepScreenOn;`
   field. Update the constructor default, `copyWith`, `toJson`/`fromJson`.
2. **Controller** — `lib/controllers/settings_controller.dart`: add a getter and
   a `setKeepScreenOn(bool)` that updates the immutable settings, persists to
   `LocalStore`, calls `notifyListeners()` and `_cloud.markSettingsDirty()`.
3. **Strings** — `lib/l10n/app_strings.dart`: add keys to **both** `en` and `ar`
   (tests fail on missing parity).
4. **UI** — `lib/screens/settings_screen.dart`: add a `SwitchListTile` that
   reads `context.watch<SettingsController>()` and calls the setter.
5. **Wire it** — `lib/screens/focus_screen.dart`: watch the setting and, e.g.,
   pass it to a screen-wakelock plugin. For native behaviour, add a method to
   `DetoxPlatform` (abstract) + `MethodChannelDetoxPlatform` + `MainActivity.kt`.
6. **Tests** — add a unit/widget test with the fakes in `test/test_support.dart`;
   run `flutter analyze --no-pub` and `flutter test --no-pub`.

**Rules of thumb**

- Keep pure logic (maths, policies, formatting) in `models/` or `services/` so
  it's testable without widgets.
- Any new platform feature must go through an interface so `FakeDetoxPlatform`
  can implement it.
- Put long-running rules where the data lives (controller + native), not only
  in the widget tree.
- When adding a new one-shot signal, follow the serial-counter pattern rather
  than a boolean flag.

---

## 11. Practice exercises (safe, local)

1. **Add a preset.** Add `5` minutes to `FocusMath.presetMinutes` and run
   `test/focus_and_calculus_test.dart`. Does anything need updating?
2. **New companion caption.** Add an English + Arabic string and show it in
   `CompanionBanner` when there are pending tasks.
3. **Change the emergency cooldown.** Edit `baseCooldownSeconds` in
   `calculus_emergency_exit.dart` from 15 to 10. Which test fails? Why is that
   good?
4. **Write a controller test.** Use `FocusController` with a fake clock in
   `test/focus_controller_test.dart` style: start a 25-minute session, advance
   10 minutes, assert `remaining == 15 minutes`.
5. **Read a widget test.** Open `test/app_flow_test.dart`, find "starting focus
   engages the native shield", and trace each `tester.tap` / `pump` to the code
   it exercises.
6. **Break it on purpose.** Remove the `_sessionLocked` check in
   `ShieldController.saveAllowedPackages`, run the tests, see
   `allowed apps are frozen while a session is locked` fail. Restore it.

---

## 12. Cheat sheet

| I want to… | Look at |
| --- | --- |
| Change what happens on app start | `lib/main.dart` `main()` and `_MentoRoot._wire()` |
| Change the timer or session logic | `lib/controllers/focus_controller.dart` |
| Change blocking rules or the whitelist | `DetoxBlockerService.kt` `handleForeground`, `shield_controller.dart` |
| Add a MethodChannel call | `detox_platform.dart` → `MainActivity.kt` `configureFlutterEngine` |
| Change the Focus Lock screen | `lib/screens/focus_lock_screen.dart` |
| Change the emergency challenge | `lib/services/calculus_emergency_exit.dart` + `focus_controller.dart` (§ Emergency) |
| Change sync behaviour | `lib/services/cloud_context.dart`, `controllers/cloud_session_controller.dart` |
| Change colours / theme | `lib/theme/app_colors.dart`, `app_theme.dart` |
| Add or fix a translated string | `lib/l10n/app_strings.dart` (both tables) |
| Add icons or splash | `android/app/src/main/res/…`, `web/…` (generated from `mento/icon.jpeg`) |

Happy reading — and when in doubt, write a test with a fake first; it's the
fastest way to understand a piece of this codebase.
