import 'package:flutter_test/flutter_test.dart';
import 'package:mento/l10n/app_strings.dart';
import 'package:mento/models/companion_state.dart';
import 'package:mento/controllers/companion_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mento/widgets/mento_companion.dart';
import 'package:provider/provider.dart';

import 'test_support.dart';

void main() {
  final en = AppStrings('en');

  testWidgets('signed-out launch shows the login screen with brand mark',
      (tester) async {
    await pumpMentoApp(tester);

    expect(find.text(en.t('auth.loginTitle')), findsOneWidget);
    expect(find.text(en.t('auth.loginSubtitle')), findsOneWidget);
    expect(find.text(en.t('auth.signIn')), findsOneWidget);
    expect(find.text(en.t('auth.googleSignIn')), findsOneWidget);
    expect(find.text(en.t('auth.forgotPassword')), findsOneWidget);
    expect(find.text(en.t('appName')), findsOneWidget);
    // No home shell is reachable while signed out.
    expect(find.text(en.t('focus.startFocus')), findsNothing);
  });

  testWidgets('verified launch opens the Focus tab with demo data',
      (tester) async {
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      seedDemo: true,
    );

    // Brand header and streak pill.
    expect(find.text('Mento'), findsOneWidget);
    expect(find.text('7d Streak'), findsOneWidget);
    // Timer dial starts at the default 25 minutes.
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('DEEP FOCUS'), findsOneWidget);
    // Focus Lock card + primary action + allowed apps section.
    expect(find.text('Focus Lock'), findsOneWidget);
    expect(find.text('Block distracting apps'), findsOneWidget);
    expect(find.text('Start Focus'), findsOneWidget);
    expect(find.text('Allowed Apps'), findsOneWidget);
    // Bottom navigation.
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('Shield'), findsOneWidget);
    // Dark theme is the default.
    final context = tester.element(find.text('Start Focus'));
    expect(Theme.of(context).brightness, Brightness.dark);
  });

  testWidgets('companion reflects the live pending task count',
      (tester) async {
    final auth = FakeAuthService.verified();
    await pumpMentoApp(tester, auth: auth, seedDemo: true, initialTab: 1);

    // Demo seed leaves two tasks pending and overdue/urgent, so the companion
    // is in its attentive "overdue" mood rather than idle.
    final companion = Provider.of<CompanionController>(
      tester.element(find.text('Smart Tasks')),
      listen: false,
    );
    expect(companion.state.pendingCount, 2);
    expect(companion.state.mood, CompanionMood.overdue);
  });

  testWidgets('animated companion mounts on the Tasks tab without errors',
      (tester) async {
    // Regression: initState used to read MediaQuery through _canAnimate, which
    // threw "dependOnInheritedWidgetOfExactType<MediaQuery>() ... was called
    // before _MentoCompanionState.initState() completed" whenever animations
    // were enabled (the default in the real app).
    await pumpMentoApp(
      tester,
      auth: FakeAuthService.verified(),
      seedDemo: true,
      initialTab: 1,
      animate: true,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(MentoCompanion), findsOneWidget);
    // Let the breathing/blink loops tick a few frames.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('companion respects the platform reduce-motion setting',
      (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: MentoCompanion(mood: CompanionMood.idle, animate: true),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(MentoCompanion),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((paint.painter! as MentoCompanionPainter).animate, isFalse);

    // Turning reduce-motion off later is picked up without rebuilding the
    // state from scratch.
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: false),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: MentoCompanion(mood: CompanionMood.idle, animate: true),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    final paint2 = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(MentoCompanion),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((paint2.painter! as MentoCompanionPainter).animate, isTrue);

    // Dispose the ticker before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
