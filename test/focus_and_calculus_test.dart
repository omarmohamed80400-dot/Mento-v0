import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mento/models/focus_math.dart';
import 'package:mento/services/calculus_emergency_exit.dart';

void main() {
  group('FocusMath durations', () {
    test('clamps between one minute and six months', () {
      expect(FocusMath.clampMinutes(0), 1);
      expect(FocusMath.clampMinutes(-20), 1);
      expect(FocusMath.clampMinutes(25), 25);
      expect(FocusMath.clampMinutes(FocusMath.maxMinutes * 3),
          FocusMath.maxMinutes);
      expect(FocusMath.maxMinutes, 262080);
      expect(FocusMath.maxDuration, const Duration(days: 182));
      expect(FocusMath.fromMinutes(0), const Duration(minutes: 1));
      expect(FocusMath.toMinutes(Duration.zero), 1);
      expect(FocusMath.toMinutes(const Duration(minutes: 30, seconds: 1)), 31);
    });

    test('formats short labels from minutes to months', () {
      expect(FocusMath.shortLabel(25), '25m');
      expect(FocusMath.shortLabel(60), '1h');
      expect(FocusMath.shortLabel(150), '2h 30m');
      expect(FocusMath.shortLabel(1440), '1d');
      expect(FocusMath.shortLabel(1500), '1d 1h');
      expect(FocusMath.shortLabel(43200), '1mo');
      expect(FocusMath.shortLabel(259200), '6mo');
      // The 182-day ceiling is two days past six 30-day months.
      expect(FocusMath.shortLabel(FocusMath.maxMinutes), '6mo 2d');
    });

    test('formats countdowns and compact labels', () {
      expect(FocusMath.countdown(const Duration(minutes: 25)), '25:00');
      expect(FocusMath.countdown(const Duration(seconds: -4)), '00:00');
      expect(
        FocusMath.countdown(const Duration(hours: 2, minutes: 4, seconds: 9)),
        '02:04:09',
      );
      expect(
        FocusMath.countdown(
          const Duration(days: 3, hours: 4, minutes: 5, seconds: 6),
        ),
        '3d 04:05:06',
      );
      expect(FocusMath.compact(const Duration(minutes: 24, seconds: 10)),
          '24:10');
      expect(
        FocusMath.compact(const Duration(hours: 4, minutes: 5)),
        '4h 05m',
      );
      expect(FocusMath.compact(const Duration(days: 2, hours: 4)), '2d 4h');
    });

    test('splits and recombines duration parts', () {
      final parts = FocusMath.split(43200 + 2 * 1440 + 3 * 60 + 15);
      expect(parts.months, 1);
      expect(parts.days, 2);
      expect(parts.hours, 3);
      expect(parts.minutes, 15);
      expect(
        FocusMath.combine(
          const DurationParts(months: 1, days: 2, hours: 3, minutes: 15),
        ),
        43200 + 2 * 1440 + 3 * 60 + 15,
      );
      // An all-zero input collapses to the one-minute minimum.
      expect(
        FocusMath.combine(const DurationParts(months: 0, minutes: 0)),
        1,
      );
      // Months are clamped at six months.
      expect(
        FocusMath.combine(const DurationParts(months: 9)),
        FocusMath.maxMinutes,
      );
    });

    test('parses flexible user input', () {
      expect(FocusMath.parseDuration('45'), 45);
      expect(FocusMath.parseDuration('45m'), 45);
      expect(FocusMath.parseDuration('2h'), 120);
      expect(FocusMath.parseDuration('3d'), 4320);
      expect(FocusMath.parseDuration('1mo'), 43200);
      expect(FocusMath.parseDuration('1mo 2d'), 43200 + 2880);
      expect(FocusMath.parseDuration('1 hour 30 mins'), 90);
      expect(FocusMath.parseDuration(' 25 MINUTES '), 25);
      // Out-of-range values clamp to the six month ceiling.
      expect(FocusMath.parseDuration('99mo'), FocusMath.maxMinutes);
      // Invalid input is rejected.
      expect(FocusMath.parseDuration(''), isNull);
      expect(FocusMath.parseDuration('0'), isNull);
      expect(FocusMath.parseDuration('abc'), isNull);
      expect(FocusMath.parseDuration('2x'), isNull);
      expect(FocusMath.parseDuration('5 minutes foo'), isNull);
    });
  });

  group('EmergencyExitPolicy', () {
    test('cooldown doubles per wrong answer and caps at five minutes', () {
      expect(EmergencyExitPolicy.cooldownSecondsFor(0), 0);
      expect(EmergencyExitPolicy.cooldownSecondsFor(-2), 0);
      expect(EmergencyExitPolicy.cooldownSecondsFor(1), 15);
      expect(EmergencyExitPolicy.cooldownSecondsFor(2), 30);
      expect(EmergencyExitPolicy.cooldownSecondsFor(3), 60);
      expect(EmergencyExitPolicy.cooldownSecondsFor(4), 120);
      expect(EmergencyExitPolicy.cooldownSecondsFor(5), 240);
      expect(EmergencyExitPolicy.cooldownSecondsFor(6), 300);
      expect(EmergencyExitPolicy.cooldownSecondsFor(50), 300);
    });

    test('cooldownUntil adds the penalty to now', () {
      final now = DateTime(2026, 6, 1, 12);
      expect(EmergencyExitPolicy.cooldownUntil(0, now), isNull);
      expect(
        EmergencyExitPolicy.cooldownUntil(2, now),
        now.add(const Duration(seconds: 30)),
      );
    });

    test('difficulty rises after each mistake and stops at level 2', () {
      expect(EmergencyExitPolicy.difficultyFor(0), 0);
      expect(EmergencyExitPolicy.difficultyFor(1), 1);
      expect(EmergencyExitPolicy.difficultyFor(2), 2);
      expect(EmergencyExitPolicy.difficultyFor(9), 2);
    });
  });

  group('CalculusQuestionGenerator', () {
    test('always offers four unique options including the answer', () {
      final generator = CalculusQuestionGenerator(random: Random(42));
      for (var level = -1; level <= 4; level++) {
        for (var i = 0; i < 40; i++) {
          final q = generator.generate(level: level);
          expect(q.level, level.clamp(0, 2));
          expect(q.options, hasLength(4));
          expect(q.options.toSet(), hasLength(4));
          expect(q.options, contains(q.answer.toString()));
          expect(q.answer, greaterThan(0));
          expect(q.prompt, contains('dx'));
          expect(q.explanation, isNotEmpty);
        }
      }
    });

    test('is deterministic for a fixed random seed', () {
      final a = CalculusQuestionGenerator(random: Random(7)).generate(level: 1);
      final b = CalculusQuestionGenerator(random: Random(7)).generate(level: 1);
      expect(a.prompt, b.prompt);
      expect(a.answer, b.answer);
      expect(a.options, b.options);
    });
  });
}
