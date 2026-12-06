import 'package:flutter_test/flutter_test.dart' hide testWidgets;

import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../robots/app_robot.dart';

/// Phase 0: smoke and navigation. See TEST_PLAN.md, section N.
void main() {
  initSuite();

  late AppRobot app;

  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    await app.launch();
  }

  // ===========================================================================
  // N. NAVIGATION
  // ===========================================================================
  group('Navigation', () {
    testWidgets('[N1] App launches without framework errors', (tester) async {
      await start(tester);
      app.expectNoFrameworkErrors();
    });

    testWidgets('[N2] Bottom bar shows all 4 tabs', (tester) async {
      await start(tester);
      app.expectTabBarVisible();
    });

    // The app reopens on the last tab used (SharedPreferences last_tab);
    // resetAppData() clears it, so a fresh install opens on Alarms.
    testWidgets('[N3] App opens on the Alarm tab', (tester) async {
      await start(tester);
      app.expectOnTab(ClockTab.alarm);
    });

    testWidgets('[N4] Each tab opens its own screen', (tester) async {
      await start(tester);
      for (final tab in ClockTab.values) {
        await app.openTab(tab);
        app.expectOnTab(tab);
      }
    });

    testWidgets('[N5] Tabs can be revisited in any order', (tester) async {
      await start(tester);
      for (final tab in [
        ClockTab.timer,
        ClockTab.alarm,
        ClockTab.worldClock,
        ClockTab.stopwatch,
        ClockTab.worldClock,
      ]) {
        await app.openTab(tab);
        app.expectOnTab(tab);
      }
      app.expectNoFrameworkErrors();
    });

    testWidgets('[N6] Tapping the active tab again keeps the screen',
        (tester) async {
      await start(tester);
      await app.openTab(ClockTab.stopwatch);
      await app.openTab(ClockTab.stopwatch);
      app.expectOnTab(ClockTab.stopwatch);
      app.expectNoFrameworkErrors();
    });
  });

  // ===========================================================================
  // N. DEFAULT SCREENS (first look at each tab)
  // ===========================================================================
  group('Default screens', () {
    testWidgets('[N7] Alarm: "NO ALARMS" on fresh install',
        tags: cleanState, (tester) async {
      await start(tester);
      await app.openTab(ClockTab.alarm);
      expect(find.textContaining(Texts.noAlarms), findsOneWidget);
    });

    testWidgets('[N8] Stopwatch: idle at 00:00 (S01)', (tester) async {
      await start(tester);
      await app.openTab(ClockTab.stopwatch);
      // findRichText: the hundredths may be a separate span of the same text.
      expect(find.textContaining(Texts.stopwatchZero, findRichText: true),
          findsWidgets);
    });

    testWidgets('[N9] World clock: empty state on fresh install',
        tags: cleanState, (tester) async {
      await start(tester);
      await app.openTab(ClockTab.worldClock);
      expect(find.textContaining(Texts.noClocks), findsOneWidget);
    });

    testWidgets('[N10] Timer: default presets 01:00, 05:00, 10:00, 30:00',
        tags: cleanState, (tester) async {
      await start(tester);
      await app.openTab(ClockTab.timer);
      final missing = [
        for (final preset in Texts.timerPresets)
          if (find.text(preset).evaluate().isEmpty) preset,
      ];
      expect(missing, isEmpty, reason: 'Missing presets: $missing');
    });
  });
}
