import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide testWidgets;
import 'package:integration_test/integration_test.dart';

import '../helpers/clockd.dart';
import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../helpers/waits.dart';
import '../robots/alarm_robot.dart';
import '../robots/app_robot.dart';

/// Phase 5: usability checks (U) and two stability checks (PF5, PF7).
///
/// These run in the default suite. Timing/memory PERFORMANCE tests live in
/// `perf_test.dart`, which is not part of the default suite (debug timings
/// aren't representative — see that file's header).
///
/// Needs mxclockd running (PF5, and the alarm screens).
void main() {
  initSuite();

  late AppRobot app;

  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    await app.launch();
  }

  /// Every on-screen tab of the app, for checks that should hold everywhere.
  Future<void> forEachTab(Future<void> Function(ClockTab tab) check) async {
    for (final tab in ClockTab.values) {
      await app.openTab(tab);
      await check(tab);
    }
  }

  // ===========================================================================
  // U. USABILITY
  // ===========================================================================
  group('Usability', () {
    testWidgets('[U1] Every tappable control is at least 48×48 dp '
        '(all four tabs)', tags: assumption, (tester) async {
      // Finding, not a blocker (tagged assumption). Design asks for 48×48 tap
      // areas; this reports any that fall short. Note: on flutter-elinux a
      // Num Lock key-state glitch can abort this one — turn Num Lock off.
      await start(tester);
      final semantics = tester.ensureSemantics();
      await forEachTab((tab) async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline),
            reason: 'Tap target too small on the ${tab.name} tab');
      });
      semantics.dispose();
    });

    // KNOWN FINDING — fails on purpose until the app is fixed (tracks #57).
    // The alarm editor's "Alarm time" row (~26 dp tall) and AM/PM buttons
    // (~45 dp) are under the 48 dp minimum. 
    testWidgets('[U2] The alarm editor\'s controls are at least 48×48 dp',
        (tester) async {
      await start(tester);
      final semantics = tester.ensureSemantics();
      await AlarmRobot(tester).openNew();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('[U3] Main controls are fully on screen', (tester) async {
      await start(tester);
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      debugPrint('[U3] window: ${screen.width}×${screen.height}');
      final bounds = (Offset.zero & screen).inflate(0.5); // rounding

      final offScreen = <String>[];
      void check(String name, Finder f) {
        if (f.evaluate().isEmpty) {
          offScreen.add('$name (not found)');
          return;
        }
        final rect = tester.getRect(f.first);
        if (!bounds.contains(rect.topLeft) ||
            !bounds.contains(rect.bottomRight)) {
          offScreen.add('$name $rect');
        }
      }

      for (final tab in ClockTab.values) {
        check('tab ${tab.name}', app.tabButton(tab));
      }
      await app.openTab(ClockTab.alarm);
      check('alarm +', find.byKey(AlarmKeys.add));
      await app.openTab(ClockTab.stopwatch);
      check('stopwatch start', find.byKey(StopwatchKeys.start));
      check('stopwatch lap', find.byKey(StopwatchKeys.lap));
      await app.openTab(ClockTab.worldClock);
      check('world clock +', find.byKey(WorldClockKeys.addCity));
      await app.openTab(ClockTab.timer);
      check('timer start', find.byKey(TimerKeys.start));
      check('timer ×', find.byKey(TimerKeys.resetPicker));

      expect(offScreen, isEmpty, reason: 'Off screen: $offScreen');
    });

    testWidgets('[U4] Text meets the 4.5:1 contrast guideline (all tabs)',
        tags: assumption, (tester) async {
      // Not yet confirmed to run on eLinux; drop it if it can't.
      await start(tester);
      final semantics = tester.ensureSemantics();
      await forEachTab((tab) async {
        await expectLater(tester, meetsGuideline(textContrastGuideline),
            reason: 'Low contrast on the ${tab.name} tab');
      });
      semantics.dispose();
    });

    // KNOWN FINDING — fails on purpose until the app is fixed (tracks #58).
    // Icon-only buttons need a semantics label so screen readers can
    // name them. We let this FAIL rather than skip so the gap stays visible.
    testWidgets('[U5] Every tappable control has a label for screen readers',
        (tester) async {
      await start(tester);
      final semantics = tester.ensureSemantics();
      await forEachTab((tab) async {
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline),
            reason: 'Unlabelled button on the ${tab.name} tab');
      });
      semantics.dispose();
    });
  });

  // ===========================================================================
  // PF (stability). Correctness checks with no tuned numbers — not timing.
  // The timing/memory PF tests are in perf_test.dart.
  // ===========================================================================
  group('Stability', () {
    testWidgets('[PF5] 20 alarms: the list loads, scrolls to the last one, '
        'no errors', (tester) async {
      await start(tester);
      // Six hours from now, 7 min apart: none of them rings during the run.
      final first = DateTime.now().add(const Duration(hours: 6));
      expect(await Clockd.addAlarms(20, first: first), isTrue,
          reason: 'mxclockd must be running');
      await app.relaunch(); // reload the list from mxclockd

      final alarm = AlarmRobot(tester);
      await tester.pumpUntilFound(alarm.rows);
      await tester.scrollUntilVisible(
          find.text('Load 19'), 300,
          scrollable: find
              .descendant(
                  of: find.byKey(AlarmKeys.list),
                  matching: find.byType(Scrollable))
              .first);
      expect(find.text('Load 19'), findsOneWidget);
      app.expectNoFrameworkErrors();
    });

    testWidgets('[PF7] Each tab is idle (schedules no frames) when nothing '
        'is running', (tester) async {
      // Catches a screen that redraws forever (e.g. a spinner that never
      // stops) — on a device that drains battery. With nothing running, an
      // idle tab should settle and schedule no further frame.
      final binding = IntegrationTestWidgetsFlutterBinding.instance;
      await start(tester);
      final busy = <String>[];
      for (final tab in ClockTab.values) {
        await app.openTab(tab);
        await tester.pumpFor(const Duration(seconds: 2)); // let intros finish
        if (binding.hasScheduledFrame) busy.add(tab.name);
      }
      expect(busy, isEmpty,
          reason: 'Tabs still scheduling frames while idle (wastes CPU and '
              'battery on the device): $busy');
    });
  });
}
