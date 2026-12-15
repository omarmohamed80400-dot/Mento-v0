import 'package:flutter_test/flutter_test.dart';
import 'package:mento/controllers/companion_controller.dart';
import 'package:mento/l10n/app_strings.dart';
import 'package:mento/models/companion_state.dart';

void main() {
  group('AppStrings', () {
    test('English and Arabic tables contain the same keys', () {
      final en = AppStrings.englishKeys;
      final ar = AppStrings.arabicKeys;
      expect(en.difference(ar), isEmpty,
          reason: 'Keys missing from Arabic: ${en.difference(ar)}');
      expect(ar.difference(en), isEmpty,
          reason: 'Keys missing from English: ${ar.difference(en)}');
      expect(en.length, greaterThan(150));
    });

    test('every string is non-empty in both languages', () {
      for (final key in AppStrings.englishKeys) {
        final en = AppStrings('en').t(key).trim();
        final ar = AppStrings('ar').t(key).trim();
        expect(en, isNotEmpty, reason: 'Empty EN value for $key');
        expect(ar, isNotEmpty, reason: 'Empty AR value for $key');
      }
    });

    test('Arabic translations differ from the English source', () {
      final en = AppStrings('en');
      final ar = AppStrings('ar');
      const sample = <String>[
        'auth.loginTitle',
        'focus.startFocus',
        'lock.title',
        'tasks.title',
        'shield.title',
      ];
      for (final key in sample) {
        expect(ar.t(key), isNot(en.t(key)), reason: '$key was not translated');
      }
      // Brand name stays Latin in both languages.
      expect(ar.t('appName'), 'Mento');
    });

    test('interpolates placeholders and falls back to English', () {
      final en = AppStrings('en');
      final ar = AppStrings('ar');
      expect(
        en.t('tasks.doneCount', args: <String, Object>{'done': 3, 'total': 5}),
        '3 / 5 Done',
      );
      expect(
        ar.t('tasks.doneCount', args: <String, Object>{'done': 3, 'total': 5}),
        contains('3'),
      );
      expect(en.t('auth.resendIn'), contains('{seconds}'));
      expect(
        en.t('focus.streakDays', args: <String, Object>{'days': 7}),
        '7d Streak',
      );
      expect(en.t('does.not.exist'), 'does.not.exist');
      expect(en.isArabic, isFalse);
      expect(ar.isArabic, isTrue);
    });
  });

  group('CompanionController', () {
    test('starts idle and reacts to pending work', () {
      final c = CompanionController();
      addTearDown(c.dispose);
      expect(c.state.mood, CompanionMood.idle);

      c.updateFromTasks(
        pendingCount: 2,
        overdueCount: 0,
        hasUrgentDeadline: false,
      );
      expect(c.state.mood, CompanionMood.overdue);
      expect(c.state.pendingCount, 2);

      c.updateFromTasks(
        pendingCount: 0,
        overdueCount: 0,
        hasUrgentDeadline: false,
      );
      expect(c.state.mood, CompanionMood.idle);
    });

    test('focus outranks pending tasks; celebration outranks everything', () {
      final c = CompanionController(
        celebrationDuration: const Duration(milliseconds: 60),
      );
      addTearDown(c.dispose);
      c.updateFromTasks(
        pendingCount: 1,
        overdueCount: 1,
        hasUrgentDeadline: true,
      );
      c.updateFocusActive(active: true);
      expect(c.state.mood, CompanionMood.focus);

      c.celebrate(CelebrationKind.task);
      expect(c.state.mood, CompanionMood.celebrate);
      expect(c.state.celebration, CelebrationKind.task);
      expect(c.state.celebrationSerial, 1);

      c.celebrate(CelebrationKind.focus);
      expect(c.state.celebration, CelebrationKind.focus);
      expect(c.state.celebrationSerial, 2);
    });

    test('celebration ends after its duration and falls back', () async {
      final c = CompanionController(
        celebrationDuration: const Duration(milliseconds: 20),
      );
      addTearDown(c.dispose);
      final moods = <CompanionMood>[];
      c.addListener(() => moods.add(c.state.mood));
      c.celebrate(CelebrationKind.task);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(c.state.mood, CompanionMood.idle);
      expect(moods.first, CompanionMood.celebrate);
      expect(moods.last, CompanionMood.idle);
    });
  });
}
