import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mento/controllers/focus_controller.dart';
import 'package:mento/l10n/app_strings.dart';
import 'package:mento/screens/auth/login_screen.dart' show isValidEmail;
import 'package:mento/screens/auth/register_screen.dart';
import 'package:mento/services/auth_service.dart';
import 'package:mento/services/cloud_context.dart';
import 'package:mento/widgets/emergency_exit_sheet.dart';
import 'package:mento/widgets/mini_timer_pill.dart';
import 'package:provider/provider.dart';

import 'test_support.dart';

void main() {
  final en = AppStrings('en');
  final ar = AppStrings('ar');

  // ---------------------------------------------------------------------
  // Auth flow
  // ---------------------------------------------------------------------

  testWidgets('login validates input and signs in to the Focus tab',
      (tester) async {
    final auth = FakeAuthService.signedOut();
    await pumpMentoApp(tester, auth: auth);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pump();
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(auth.status, AuthStatus.signedOut);

    await tester.enterText(find.byType(TextFormField).at(0), 'not-an-email');
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Use at least 6 characters'), findsOneWidget);

    // Password visibility toggle.
    expect(tester.widget<EditableText>(find.byType(EditableText).last).obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();
    expect(tester.widget<EditableText>(find.byType(EditableText).last).obscureText, isFalse);

    await tester.enterText(find.byType(TextFormField).at(0), 'omar@mento.app');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await settle(tester);

    expect(auth.status, AuthStatus.verified);
    expect(find.text(en.t('focus.startFocus')), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets('forgot password dialog sends a reset link', (tester) async {
    await pumpMentoApp(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'omar@mento.app');
    await tester.tap(find.text('Forgot password?'));
    await settle(tester);
    expect(find.text('Reset password'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Send reset link'));
    await settle(tester);
    expect(find.textContaining('reset link'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await settle(tester);
    expect(find.text('Reset password'), findsNothing);
  });

  testWidgets('unverified sign-in requires email verification first',
      (tester) async {
    final auth = FakeAuthService.signedOut();
    await pumpMentoApp(tester, auth: auth);

    await tester.enterText(find.byType(TextFormField).at(0), 'new@mento.app');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await settle(tester);

    expect(auth.status, AuthStatus.unverified);
    expect(find.text('Verify your email'), findsOneWidget);
    expect(find.text('new@mento.app'), findsOneWidget);
    expect(find.text('Check Verification'), findsOneWidget);
    // The main app is not reachable until verified.
    expect(find.text(en.t('focus.startFocus')), findsNothing);

    // Manual check while still unverified explains what is missing.
    await tester.tap(find.text('Check Verification'));
    await settle(tester);
    expect(find.text(en.t('auth.notVerifiedYet')), findsOneWidget);

    // Resend starts the 60 second cooldown.
    await tester.tap(find.text('Resend Verification Email'));
    await settle(tester);
    expect(find.text('Resend in 60s'), findsOneWidget);
    expect(find.text('Resend Verification Email'), findsNothing);

    // Opening the link verifies the user and the gate moves to the app.
    auth.emitVerified();
    await settle(tester, rounds: 6);
    expect(find.text(en.t('focus.startFocus')), findsOneWidget);
    expect(find.text('Verify your email'), findsNothing);
  });

  testWidgets('a build without Firebase can continue offline, local only',
      (tester) async {
    final auth = FakeAuthService.notConfigured();
    final service = RecordingCloudSyncService();
    final cloud = CloudContext(service: service);
    await pumpMentoApp(tester, auth: auth, cloud: cloud);

    // Email/Google sign-in is replaced by the offline entry point.
    expect(
      find.text('Firebase is not configured in this build.'),
      findsOneWidget,
    );
    expect(find.text('Continue offline'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Create account'), findsNothing);

    await tester.tap(find.text('Continue offline'));
    await settle(tester, rounds: 6);

    expect(auth.isOffline, isTrue);
    expect(auth.status, AuthStatus.verified);
    expect(find.text(en.t('focus.startFocus')), findsOneWidget);
    // The local profile never pulls from or uploads to Firestore.
    expect(cloud.uid, isNull);
    expect(cloud.canSync, isFalse);
    expect(service.pulls, 0);
    expect(service.pushedTasks, isEmpty);
    expect(service.pushedStats, isEmpty);
    expect(service.pushedSettings, isEmpty);

    // Settings shows the offline profile instead of an email-verified badge.
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    expect(find.text('Offline mode'), findsWidgets);
    expect(find.text('Local profile · this device only'), findsOneWidget);
    expect(find.text('Email verified'), findsNothing);

    // Signing out leaves offline mode and returns to the login screen.
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.pump();
    await tester.tap(find.text('Sign Out'));
    await settle(tester);
    expect(
      find.text(
        'Your tasks stay on this device. You can continue offline again or sign in later.',
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Sign Out'),
      ),
    );
    await settle(tester, rounds: 8);

    expect(auth.status, AuthStatus.signedOut);
    expect(auth.isOffline, isFalse);
    expect(find.text('Continue offline'), findsOneWidget);
  });

  testWidgets('registration validates fields, then lands on verification',
      (tester) async {
    final auth = FakeAuthService.signedOut();
    await pumpMentoApp(tester, auth: auth);

    await tester.tap(find.text('Create account'));
    // Wait out the ~800 ms page transition so only the register route is
    // onstage (the login screen underneath has its own form fields).
    await settle(tester, rounds: 10);
    expect(find.text('Create your account'), findsOneWidget);

    final register = find.byType(RegisterScreen);
    final fields = find.descendant(
      of: register,
      matching: find.byType(TextFormField),
    );
    final submit = find.descendant(
      of: register,
      matching: find.widgetWithText(FilledButton, 'Create Account'),
    );
    expect(fields, findsNWidgets(4));

    await tester.tap(submit);
    await tester.pump();
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Confirm your password'), findsOneWidget);
    expect(find.text('Name is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);

    await tester.enterText(fields.at(0), 'Omar Saad');
    await tester.enterText(fields.at(1), 'omar@mento.app');
    await tester.enterText(fields.at(2), 'secret123');
    await tester.enterText(fields.at(3), 'different1');
    // Validation messages push the submit button down; keep it on screen.
    await tester.ensureVisible(submit);
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(auth.status, AuthStatus.signedOut);

    await tester.enterText(fields.at(3), 'secret123');
    await tester.ensureVisible(submit);
    await tester.pump();
    await tester.tap(submit);
    await settle(tester, rounds: 10);

    expect(auth.status, AuthStatus.unverified);
    expect(auth.user?.displayName, 'Omar Saad');
    expect(find.text('Verify your email'), findsOneWidget);
    expect(find.text('omar@mento.app'), findsOneWidget);

    // After verifying, the pushed verification route unwinds to the app.
    auth.emitVerified();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 900));
    await settle(tester, rounds: 10);
    expect(find.text(en.t('focus.startFocus')), findsOneWidget);
    expect(find.text('Verify your email'), findsNothing);
  });

  testWidgets('sign-in link on the register screen returns to login',
      (tester) async {
    await pumpMentoApp(tester);
    await tester.tap(find.text('Create account'));
    await settle(tester, rounds: 10);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);

    // The link sits at the bottom of the scrollable form on phone heights.
    final signInLink = find.descendant(
      of: find.byType(RegisterScreen),
      matching: find.text('Sign in'),
    );
    await tester.ensureVisible(signInLink);
    await tester.pump();
    await tester.tap(signInLink);
    // The Android page transition takes ~800 ms; let the register route
    // finish animating out before asserting it is gone.
    await settle(tester, rounds: 10);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Create your account'), findsNothing);
  });

  // ---------------------------------------------------------------------
  // Home shell: tabs, tasks, shield
  // ---------------------------------------------------------------------

  testWidgets('tasks tab shows seeded tasks and toggling updates the count',
      (tester) async {
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      seedDemo: true,
      initialTab: 1,
    );

    expect(find.text('Smart Tasks'), findsOneWidget);
    expect(find.text('3 / 5 Done'), findsOneWidget);
    expect(find.text('Algorithm Study Block'), findsOneWidget);
    expect(find.text('Write Weekly Retro Notes'), findsOneWidget);

    // Tick the first pending task.
    await tester.tap(find.bySemanticsLabel('Mark as done').first);
    await settle(tester);
    expect(find.text('4 / 5 Done'), findsOneWidget);

    // Undo it again.
    await tester.tap(find.bySemanticsLabel('Move back to To do').first);
    await settle(tester);
    expect(find.text('3 / 5 Done'), findsOneWidget);
  });

  testWidgets('shield tab summarises protection and weekly focus',
      (tester) async {
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      seedDemo: true,
      initialTab: 2,
    );

    expect(find.text('Focus Shield'), findsOneWidget);
    expect(find.text('Shield Standby'), findsOneWidget);
    expect(find.text('Weekly Focus'), findsOneWidget);
    expect(find.text('Setup checklist'), findsOneWidget);
    expect(find.text('Usage access'), findsOneWidget);
    expect(find.text('Display over other apps'), findsOneWidget);
    // Section header plus the launcher card title.
    expect(find.text('Allowed Apps'), findsWidgets);
  });

  // ---------------------------------------------------------------------
  // Focus session, native lock events, emergency exit
  // ---------------------------------------------------------------------

  testWidgets('starting focus engages the native shield and blocks apps',
      (tester) async {
    final platform = FakeDetoxPlatform();
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
    );

    await tester.tap(find.text('Start Focus'));
    await settle(tester);

    expect(platform.startCalls, 1);
    expect(platform.endAt, isNotNull);
    expect(platform.endAt!.isAfter(DateTime.now()), isTrue);
    expect(find.text('Start Focus'), findsNothing);
    expect(find.text('Shield on'), findsOneWidget);
    expect(find.textContaining('Take Break'), findsOneWidget);
    expect(find.text('Emergency Exit'), findsOneWidget);
    // Focus Lock cannot be toggled mid-session.
    final lockSwitch = tester.widget<Switch>(find.byType(Switch));
    expect(lockSwitch.onChanged, isNull);
    // Allowed apps can only be chosen before locking: once the session is
    // running the edit action is gone and the list is read-only.
    expect(find.text('Choose apps'), findsNothing);
    expect(find.text(en.t('lock.appsLockedHint')), findsWidgets);

    // A distracting app is intercepted by the native engine.
    platform.blockedCount = 4;
    platform.blockedCallback!('com.zhiliaoapp.musically');
    await settle(tester);

    expect(find.text('Distraction Blocked'), findsOneWidget);
    expect(
      find.text('Musically is locked while your Focus Shield is up.'),
      findsOneWidget,
    );
    expect(find.text('Back to Mento'), findsOneWidget);
    expect(find.text('Allowed Apps'), findsWidgets);
    // The lock screen lists allowed apps but offers no way to edit them.
    expect(find.text('Choose apps'), findsNothing);
    // Shown both inside the lock screen and on the Focus tab beneath it.
    expect(find.text('Emergency Exit'), findsWidgets);

    // Returning to Mento closes the lock screen but keeps the session.
    await tester.ensureVisible(find.text('Back to Mento'));
    await tester.tap(find.text('Back to Mento'));
    await settle(tester, rounds: 6);
    expect(find.text('Distraction Blocked'), findsNothing);
    expect(find.text('Shield on'), findsOneWidget);

    // The Shield tab now reports the live session and block count.
    await tester.tap(find.text('Shield'));
    await settle(tester);
    expect(find.text('Shield Active'), findsOneWidget);
    expect(find.text('4 Distracting Apps Blocked'), findsOneWidget);
    expect(find.textContaining('Musically'), findsOneWidget);
    // The Shield tab also freezes the whitelist while the session is live.
    expect(find.text('Choose apps'), findsNothing);

    // Settings refuses to open the allowed-apps picker mid-session.
    await tester.tap(find.byTooltip('Settings').first);
    await settle(tester);
    expect(find.text(en.t('lock.appsLockedShort')), findsOneWidget);
    await tester.ensureVisible(find.text(en.t('settings.allowedApps')));
    await tester.tap(find.text(en.t('settings.allowedApps')));
    await settle(tester);
    expect(find.text('Choose apps'), findsNothing);
    expect(find.text('Allowed Apps'), findsNothing);
  });

  testWidgets('missing Android permissions prompt before focus starts',
      (tester) async {
    final platform = FakeDetoxPlatform(usageStats: false);
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
    );

    // Inline hint is shown under the Focus Lock card.
    expect(find.text(en.t('shield.setupNeedCore')), findsOneWidget);

    await tester.ensureVisible(find.text('Start Focus'));
    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    expect(find.text('Raise the full shield'), findsOneWidget);
    expect(platform.startCalls, 0);

    await tester.tap(find.text('Start timer anyway'));
    await settle(tester);
    expect(platform.startCalls, 1);
    expect(find.text('Shield on'), findsOneWidget);
  });

  testWidgets('permission dialog can route to the Shield setup tab',
      (tester) async {
    final platform = FakeDetoxPlatform(overlay: false);
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
    );

    await tester.ensureVisible(find.text('Start Focus'));
    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    // The Focus Lock card behind the dialog also offers "Open Shield setup",
    // so target the dialog's action specifically.
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Open Shield setup'),
      ),
    );
    await settle(tester);

    expect(platform.startCalls, 0);
    expect(find.text('Focus Shield'), findsOneWidget);
    expect(find.text('Setup checklist'), findsOneWidget);
  });

  testWidgets('a wrong emergency answer escalates the cooldown',
      (tester) async {
    final platform = FakeDetoxPlatform();
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
    );

    final focus = Provider.of<FocusController>(
      tester.element(find.text('Start Focus')),
      listen: false,
    );

    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    await tester.ensureVisible(find.text('Emergency Exit'));
    await tester.tap(find.text('Emergency Exit'));
    await settle(tester);

    final sheet = find.byType(EmergencyExitSheet);
    expect(sheet, findsOneWidget);
    expect(find.text('Calculus Emergency Exit'), findsOneWidget);
    // The prompt is displayed in upper case as a section label.
    expect(find.text('EVALUATE THE DEFINITE INTEGRAL'), findsOneWidget);

    // Continue without picking an answer just nudges the user.
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pump();
    expect(find.text('Pick an answer to continue.'), findsOneWidget);
    expect(focus.wrongAnswers, 0);

    final first = focus.emergencyQuestion;
    expect(first.level, 0);
    final wrongOption = first.options.firstWhere(
      (o) => o != first.answer.toString(),
    );
    await tester.ensureVisible(
      find.descendant(of: sheet, matching: find.text(wrongOption)),
    );
    await tester.tap(
      find.descendant(of: sheet, matching: find.text(wrongOption)),
    );
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await settle(tester, rounds: 6);

    // First mistake: a 15 second cooldown, the right answer and a worked
    // solution are revealed, and the session keeps running.
    expect(find.textContaining('unlocks in 15s'), findsOneWidget);
    expect(find.text('Locked for 15s'), findsOneWidget);
    expect(find.textContaining('Solution:'), findsOneWidget);
    expect(focus.wrongAnswers, 1);
    expect(focus.emergencyDifficulty, 1);
    expect(focus.emergencyQuestion.level, 1);
    expect(focus.isFocusing, isTrue);
    expect(platform.stopCalls, 0);

    // During the cooldown the action shows the countdown and cannot be tapped.
    final lockedActions = find.descendant(
      of: sheet,
      matching: find.byType(FilledButton),
    );
    expect(lockedActions, findsOneWidget);
    expect(tester.widget<FilledButton>(lockedActions).onPressed, isNull);
    expect(find.widgetWithText(FilledButton, 'Continue'), findsNothing);
  });

  testWidgets('solving the calculus equation ends the session early',
      (tester) async {
    final platform = FakeDetoxPlatform();
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
    );

    final focus = Provider.of<FocusController>(
      tester.element(find.text('Start Focus')),
      listen: false,
    );

    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    await tester.ensureVisible(find.text('Emergency Exit'));
    await tester.tap(find.text('Emergency Exit'));
    await settle(tester);
    expect(find.byType(EmergencyExitSheet), findsOneWidget);

    // Pick the correct option and continue.
    final question = focus.emergencyQuestion;
    final answer = find.descendant(
      of: find.byType(EmergencyExitSheet),
      matching: find.text('${question.answer}'),
    );
    await tester.ensureVisible(answer);
    await tester.tap(answer);
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await settle(tester, rounds: 8);

    expect(focus.isIdle, isTrue);
    expect(platform.stopCalls, 1);
    expect(find.byType(EmergencyExitSheet), findsNothing);

    // An early exit shows the "ended" summary rather than "complete".
    expect(find.text('Session ended'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await settle(tester, rounds: 8);
    expect(find.text('Session ended'), findsNothing);
    expect(find.text('Start Focus'), findsOneWidget);
  });

  testWidgets('mini timer pill follows the user across tabs when enabled',
      (tester) async {
    final settings = <String, dynamic>{
      'languageCode': 'en',
      'themeMode': 'dark',
      'defaultFocusMinutes': 30,
      'defaultBreakMinutes': 5,
      'focusLockEnabled': true,
      'minimizeToPill': true,
    };
    final platform = FakeDetoxPlatform();
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
      prefs: <String, Object>{'mento_settings_v1': jsonEncode(settings)},
    );

    // Default focus duration from settings is applied to the dial.
    expect(find.text('30:00'), findsOneWidget);

    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    expect(platform.startCalls, 1);
    // The shell switched to Tasks and shows the floating pill.
    expect(find.text('Smart Tasks'), findsOneWidget);
    expect(find.byType(MiniTimerPill), findsOneWidget);
    expect(find.text('DEEP FOCUS'), findsOneWidget);

    // Tapping the pill returns to the Focus tab.
    await tester.tap(find.byType(MiniTimerPill));
    await settle(tester);
    expect(find.text('Shield on'), findsOneWidget);
    expect(find.byType(MiniTimerPill), findsNothing);
  });

  testWidgets('a failing native shield keeps the timer running with a notice',
      (tester) async {
    final platform = FakeDetoxPlatform()..startResult = false;
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      platform: platform,
    );

    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    expect(platform.startCalls, 1);
    // Session runs timer-only and the reason is surfaced.
    expect(find.text('Timer only'), findsOneWidget);
    expect(find.text(en.t('focus.lockUnavailable')), findsOneWidget);
    expect(find.text('Shield on'), findsNothing);
  });

  // ---------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------

  testWidgets('settings switches language and theme instantly',
      (tester) async {
    await pumpMentoApp(tester, auth: FakeAuthService.verified());

    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Omar'), findsOneWidget);
    expect(find.text('omar@mento.app'), findsOneWidget);

    // Dark is the default; tapping Light re-themes the whole app.
    var context = tester.element(find.text('Settings'));
    expect(Theme.of(context).brightness, Brightness.dark);
    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await settle(tester);
    context = tester.element(find.text('Settings'));
    expect(Theme.of(context).brightness, Brightness.light);

    // English → Arabic flips the locale and direction immediately.
    expect(
      Directionality.of(tester.element(find.text('Settings'))),
      TextDirection.ltr,
    );
    final arabicTile = '${en.t('settings.arabicNative')} · العربية';
    await tester.ensureVisible(find.text(arabicTile));
    await tester.pump();
    await tester.tap(find.text(arabicTile));
    await settle(tester, rounds: 6);

    final arTitle = find.text(ar.t('settings.title'));
    expect(arTitle, findsOneWidget);
    expect(Directionality.of(tester.element(arTitle)), TextDirection.rtl);
    expect(find.text('Settings'), findsNothing);
    // The AppBar title is no longer English.
    expect(find.text(ar.t('settings.language')), findsOneWidget);

    // Back on the shell, navigation labels and the Focus tab are Arabic too.
    Navigator.of(tester.element(arTitle)).pop();
    await settle(tester, rounds: 6);
    expect(find.text(ar.t('navFocus')), findsOneWidget);
    expect(find.text(ar.t('focus.startFocus')), findsOneWidget);
    expect(Directionality.of(tester.element(find.text(ar.t('navFocus')))),
        TextDirection.rtl);
  });

  testWidgets('sign-out is blocked while a focus session is active',
      (tester) async {
    final platform = FakeDetoxPlatform();
    final auth = FakeAuthService.verified();
    await pumpMentoApp(tester, auth: auth, platform: platform);

    await tester.tap(find.text('Start Focus'));
    await settle(tester);
    expect(platform.startCalls, 1);

    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);

    // The sign-out button explains it is locked.
    final blockedLabel = find.text(en.t('auth.signOutBlockedShort'));
    expect(blockedLabel, findsOneWidget);
    expect(find.text(en.t('auth.signOut')), findsNothing);
    await tester.tap(blockedLabel);
    await settle(tester);

    expect(find.text('Focus Lock is active'), findsOneWidget);
    expect(auth.status, AuthStatus.verified);

    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await settle(tester);
    expect(find.text('Focus Lock is active'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
    expect(auth.status, AuthStatus.verified);
  });

  testWidgets('signed-in user can confirm sign-out from settings',
      (tester) async {
    final auth = FakeAuthService.verified();
    await pumpMentoApp(tester, auth: auth);

    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);

    await tester.tap(find.text('Sign Out'));
    await settle(tester);
    expect(find.text('Sign out?'), findsOneWidget);

    // Cancelling keeps the user signed in and on Settings.
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settle(tester);
    expect(find.text('Sign out?'), findsNothing);
    expect(auth.status, AuthStatus.verified);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Sign Out'));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Sign Out'),
      ),
    );
    await settle(tester, rounds: 8);

    expect(auth.status, AuthStatus.signedOut);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
  });

  test('isValidEmail mirrors the login/register validation rules', () {
    expect(isValidEmail('omar@mento.app'), isTrue);
    expect(isValidEmail(' omar@mento.app '), isTrue);
    expect(isValidEmail('not-an-email'), isFalse);
    expect(isValidEmail('a@b'), isFalse);
    expect(isValidEmail(''), isFalse);
  });
}
