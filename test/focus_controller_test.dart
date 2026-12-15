import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mento/controllers/focus_controller.dart';
import 'package:mento/services/calculus_emergency_exit.dart';
import 'package:mento/services/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_support.dart';

void main() {
  Future<({LocalStore store, FakeDetoxPlatform platform, DateTime start})>
      setUpFocus() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = await LocalStore.open();
    final platform = FakeDetoxPlatform();
    return (
      store: store,
      platform: platform,
      start: DateTime(2026, 6, 1, 9),
    );
  }

  FocusController build(
    LocalStore store,
    FakeDetoxPlatform platform,
    DateTime Function() clock,
  ) {
    return FocusController(
      platform: platform,
      store: store,
      clock: clock,
      questionGenerator: CalculusQuestionGenerator(random: Random(11)),
    );
  }

  testWidgets('start engages native detox and runs the countdown',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    addTearDown(focus.dispose);

    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    expect(focus.isIdle, isTrue);
    expect(focus.remaining, const Duration(minutes: 25));
    expect(focus.selectedMinutes, 25);

    final result = await focus.start();
    expect(result.started, isTrue);
    expect(result.lockActive, isTrue);
    expect(result.errorCode, isNull);
    expect(env.platform.startCalls, 1);
    expect(env.platform.endAt, env.start.add(const Duration(minutes: 25)));
    expect(focus.isFocusing, isTrue);
    expect(focus.lockActive, isTrue);

    // Starting twice while running is a no-op.
    final again = await focus.start();
    expect(again.started, isFalse);
    expect(again.alreadyRunning, isTrue);
    expect(env.platform.startCalls, 1);

    now = now.add(const Duration(minutes: 10, seconds: 30));
    await tester.pump(const Duration(milliseconds: 300));
    expect(focus.remaining, const Duration(minutes: 14, seconds: 30));
    expect(focus.progress, closeTo(10.5 / 25, 0.0001));
  });

  testWidgets('timer-only mode skips the native shield', (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    final focus = build(env.store, env.platform, () => env.start);
    addTearDown(focus.dispose);
    focus.applyDefaults(
      focusMinutes: 15,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    focus.setLockEnabled(false);
    focus.setSelectedMinutes(15);

    final result = await focus.start();
    expect(result.started, isTrue);
    expect(result.lockActive, isFalse);
    expect(env.platform.startCalls, 0);
    expect(focus.lockEnabled, isFalse);
  });

  testWidgets('a failed native start keeps the timer running with an error code',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    env.platform.startResult = false;
    final focus = build(env.store, env.platform, () => env.start);
    addTearDown(focus.dispose);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );

    final result = await focus.start();
    expect(result.started, isTrue);
    expect(result.lockActive, isFalse);
    expect(result.errorCode, 'lockUnavailable');
    expect(focus.isFocusing, isTrue);
  });

  testWidgets('break pauses the shield and extends the session end',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    addTearDown(focus.dispose);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    await focus.start();
    final originalEnd = env.platform.endAt!;

    now = now.add(const Duration(minutes: 5));
    expect(await focus.startBreak(), isTrue);
    expect(focus.isOnBreak, isTrue);
    expect(focus.isSessionActive, isTrue);
    // Remaining focus time is frozen during the break (20 of 25 minutes are
    // left after focusing for 5 minutes).
    expect(focus.remaining, const Duration(minutes: 20));
    expect(focus.breakRemaining, const Duration(minutes: 5));
    expect(env.platform.endAt, originalEnd.add(const Duration(minutes: 5)));
    expect(env.platform.breakUntil, now.add(const Duration(minutes: 5)));
    expect(env.platform.rescheduleCalls, 1);

    // Cannot start a second break while already on one.
    expect(await focus.startBreak(), isFalse);

    now = now.add(const Duration(minutes: 2));
    await focus.resumeFromBreak();
    expect(focus.isFocusing, isTrue);
    expect(focus.breakUntil, isNull);
    expect(focus.remaining, const Duration(minutes: 20));
    expect(focus.endAt, now.add(const Duration(minutes: 20)));
    expect(env.platform.breakUntil, isNull);
    expect(env.platform.rescheduleCalls, 2);
  });

  testWidgets('a break ends on its own and focus resumes', (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    addTearDown(focus.dispose);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    await focus.start();
    now = now.add(const Duration(minutes: 5));
    await focus.startBreak();

    now = now.add(const Duration(minutes: 5, seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 50));
    expect(focus.isFocusing, isTrue);
    expect(focus.isOnBreak, isFalse);
    // The break ended 1 second after the 5 minute mark; the session end was
    // pushed out by the break length, so 19:59 of focus remains.
    expect(focus.remaining, const Duration(minutes: 19, seconds: 59));
    expect(env.platform.breakUntil, isNull);
  });

  testWidgets('natural completion records focus, stops detox and emits summary',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    addTearDown(focus.dispose);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    int? recordedSeconds;
    bool? recordedCompleted;
    var sessionCompleted = 0;
    focus.onFocusRecorded = (seconds, {required completed}) {
      recordedSeconds = seconds;
      recordedCompleted = completed;
    };
    focus.onSessionCompleted = () => sessionCompleted++;

    await focus.start();
    await focus.handleBlockedEvent('com.example.tiktok');
    expect(focus.blockEventSerial, 1);
    expect(focus.lastBlockedPackage, 'com.example.tiktok');
    env.platform.blockedCount = 2;

    now = now.add(const Duration(minutes: 25, seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 50));

    expect(focus.isIdle, isTrue);
    expect(env.platform.stopCalls, 1);
    expect(recordedSeconds, 25 * 60);
    expect(recordedCompleted, isTrue);
    expect(sessionCompleted, 1);
    expect(focus.summary, isNotNull);
    expect(focus.summary!.completed, isTrue);
    expect(focus.summary!.focused, const Duration(minutes: 25));
    expect(focus.summary!.blockedCount, 2);
    expect(focus.summary!.serial, 1);
    expect(focus.remaining, const Duration(minutes: 25));
    expect(env.store.readMap(FocusController.sessionKey), isNull);
  });

  testWidgets('wrong emergency answers escalate cooldown and difficulty',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    addTearDown(focus.dispose);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    final recorded = <(int, bool)>[];
    focus.onFocusRecorded = (seconds, {required completed}) {
      recorded.add((seconds, completed));
    };
    await focus.start();
    now = now.add(const Duration(minutes: 5));

    final firstQuestion = focus.emergencyQuestion;
    expect(firstQuestion.level, 0);
    final wrong = (firstQuestion.answer + 13).toString();
    final r1 = await focus.submitEmergencyAnswer(wrong);
    expect(r1.outcome, EmergencyOutcome.wrong);
    expect(r1.cooldownSeconds, 15);
    expect(r1.correctAnswer, firstQuestion.answer.toString());
    expect(focus.wrongAnswers, 1);
    expect(focus.emergencyDifficulty, 1);
    expect(focus.isEmergencyLocked, isTrue);
    expect(env.platform.stopCalls, 0);

    // Penalties survive a controller restart (relaunching cannot bypass them).
    final restarted = build(env.store, env.platform, () => now);
    addTearDown(restarted.dispose);
    await restarted.restore();
    expect(restarted.wrongAnswers, 1);
    expect(restarted.isEmergencyLocked, isTrue);
    expect(restarted.cooldownRemaining, const Duration(seconds: 15));
    expect(restarted.emergencyDifficulty, 1);

    // Submitting during the cooldown is rejected without adding a strike.
    final blocked = await focus.submitEmergencyAnswer('0');
    expect(blocked.outcome, EmergencyOutcome.cooldown);
    expect(blocked.cooldownSeconds, 15);
    expect(focus.wrongAnswers, 1);

    now = now.add(const Duration(seconds: 16));
    expect(focus.isEmergencyLocked, isFalse);
    final secondQuestion = focus.emergencyQuestion;
    expect(secondQuestion.level, 1);
    final r2 = await focus.submitEmergencyAnswer('${secondQuestion.answer - 7}');
    expect(r2.outcome, EmergencyOutcome.wrong);
    expect(r2.cooldownSeconds, 30);
    expect(focus.wrongAnswers, 2);
    expect(focus.emergencyDifficulty, 2);
    expect(focus.emergencyQuestion.level, 2);

    now = now.add(const Duration(seconds: 31));
    final thirdQuestion = focus.emergencyQuestion;
    final r3 = await focus.submitEmergencyAnswer('${thirdQuestion.answer}');
    expect(r3.outcome, EmergencyOutcome.correct);
    expect(r3.correctAnswer, thirdQuestion.answer.toString());

    // A correct answer ends the session early with partial focus recorded.
    // Focused = 5 min before the first mistake + 16 s + 31 s = 347 s.
    expect(focus.isIdle, isTrue);
    expect(env.platform.stopCalls, 1);
    expect(recorded, hasLength(1));
    expect(recorded.single.$1, 347);
    expect(recorded.single.$2, isFalse);
    expect(focus.summary, isNotNull);
    expect(focus.summary!.completed, isFalse);
    expect(focus.summary!.emergency, isTrue);
    // Emergency penalties reset once the session ends.
    expect(focus.wrongAnswers, 0);
    expect(focus.isEmergencyLocked, isFalse);
    expect(env.store.readMap(FocusController.sessionKey), isNull);
  });

  testWidgets('restore resumes an active session from absolute timestamps',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    await focus.start();
    now = now.add(const Duration(minutes: 5));

    final restored = build(env.store, env.platform, () => now);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.isFocusing, isTrue);
    expect(restored.lockActive, isTrue);
    expect(restored.remaining, const Duration(minutes: 20));
    // The native session was still running, so it is adopted, not restarted.
    expect(env.platform.startCalls, 1);

    focus.dispose();
  });

  testWidgets('restore finalizes a session that ended while the app was closed',
      (tester) async {
    await tester.pumpWidget(const SizedBox());
    final env = await setUpFocus();
    var now = env.start;
    final focus = build(env.store, env.platform, () => now);
    focus.applyDefaults(
      focusMinutes: 25,
      breakMinutes: 5,
      focusLockEnabled: true,
    );
    await focus.start();
    focus.dispose();
    // Simulate the native session having finished while Mento was gone.
    env.platform.endAt = null;
    env.platform.breakUntil = null;
    now = now.add(const Duration(hours: 1));

    final restored = build(env.store, env.platform, () => now);
    addTearDown(restored.dispose);
    var recordedSeconds = -1;
    restored.onFocusRecorded = (seconds, {required completed}) {
      recordedSeconds = seconds;
    };
    await restored.restore();
    expect(restored.isIdle, isTrue);
    expect(recordedSeconds, 25 * 60);
    expect(restored.summary, isNotNull);
    expect(restored.summary!.completed, isTrue);
    expect(env.store.readMap(FocusController.sessionKey), isNull);
  });
}
