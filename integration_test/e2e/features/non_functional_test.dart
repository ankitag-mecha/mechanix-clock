import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide testWidgets;

import '../helpers/clockd.dart';
import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../helpers/waits.dart';
import '../robots/alarm_robot.dart';
import '../robots/app_robot.dart';
import '../robots/stopwatch_robot.dart';
import '../robots/timer_robot.dart';

/// Phase 5: non-functional checks. See TEST_PLAN.md, section U / PF.
///
/// U  = usability (tap targets, layout, accessibility).
/// PF = performance and stability.
///
/// Speed limits below are set for a development PC. Re-check them on the
/// Mecha Comet before trusting them there (see [Limits]).
/// Needs mxclockd running (PF5, PF6 and the alarm/timer screens).
void main() {
  initSuite();

  late AppRobot app;

  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    await app.launch();
  }

  Future<int> timeMs(Future<void> Function() action) async {
    final clock = Stopwatch()..start();
    await action();
    return clock.elapsedMilliseconds;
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

    // KNOWN FINDING (tagged assumption): the alarm editor's "Alarm time" row
    // (~26 dp tall) and AM/PM buttons (~45 dp) are under 48 dp. Raised for the
    // team; the test documents it and will pass once the controls grow.
    testWidgets('[U2] The alarm editor\'s controls are at least 48×48 dp',
        tags: assumption, (tester) async {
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

    testWidgets('[U5] Every tappable control has a label for screen readers',
        tags: assumption, (tester) async {
      // Icon-only buttons need a tooltip or semantics label. Likely to fail
      // today: a list for the team, not a blocker.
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
  // PF. PERFORMANCE AND STABILITY
  // ===========================================================================
  group('Performance', () {
    testWidgets('[PF1] Launch is ready within ${Limits.launchMs} ms',
        tags: perf, (tester) async {
      // From main() to the first screen settled; not a cold device boot.
      app = AppRobot(tester);
      await resetAppData();
      final ms = await timeMs(() => app.launch(clean: false));
      debugPrint('[PF1] launch: $ms ms');
      expect(ms, lessThanOrEqualTo(Limits.launchMs));
    });

    testWidgets('[PF2] A tab switch shows within ${Limits.tabSwitchMs} ms '
        '(median of 8)', tags: perf, (tester) async {
      await start(tester);
      final order = [
        ClockTab.stopwatch, ClockTab.worldClock, ClockTab.timer, ClockTab.alarm,
        ClockTab.timer, ClockTab.stopwatch, ClockTab.alarm, ClockTab.worldClock,
      ];
      final samples = <int>[];
      for (final tab in order) {
        final clock = Stopwatch()..start();
        await tester.tap(app.tabButton(tab));
        do {
          await tester.frame(); // one frame at a time
        } while (app.selectedTabIndex != tab.index &&
            clock.elapsed < const Duration(seconds: 2));
        samples.add(clock.elapsedMilliseconds);
        await tester.settle();
      }
      samples.sort();
      final median = samples[samples.length ~/ 2];
      debugPrint('[PF2] tab switch ms (sorted): $samples');
      expect(median, lessThanOrEqualTo(Limits.tabSwitchMs),
          reason: 'Median $median ms, samples $samples');
    });

    testWidgets('[PF3] The running stopwatch redraws smoothly and never '
        'goes backwards', tags: perf, (tester) async {
      await start(tester);
      await app.openTab(ClockTab.stopwatch);
      final sw = StopwatchRobot(tester);
      await sw.start();

      final values = <Duration>[];
      final clock = Stopwatch()..start();
      while (clock.elapsed < const Duration(seconds: 2)) {
        await tester.frame();
        values.add(sw.elapsed);
      }
      var changes = 0;
      for (var i = 1; i < values.length; i++) {
        expect(values[i] >= values[i - 1], isTrue,
            reason: 'Went backwards: ${values[i - 1]} → ${values[i]}');
        if (values[i] != values[i - 1]) changes++;
      }
      final perSecond = changes / 2;
      debugPrint('[PF3] display updates per second: $perSecond');
      expect(perSecond, greaterThanOrEqualTo(Limits.stopwatchUpdatesPerSecond));
    });

    testWidgets('[PF4] Saving an alarm is confirmed within '
        '${Limits.alarmSaveMs} ms', tags: perf, (tester) async {
      // ✓ tapped → "Alarm set for …" shown: editor close + mxclockd reply.
      await start(tester);
      final alarm = AlarmRobot(tester);
      await alarm.openNew();
      await alarm.setTime(7, 10, am: true);

      final clock = Stopwatch()..start();
      await tester.tap(alarm.saveButton);
      await tester.pumpUntilFound(alarm.message(Texts.alarmSetForPrefix));
      final ms = clock.elapsedMilliseconds;
      debugPrint('[PF4] alarm save confirmed: $ms ms');
      expect(ms, lessThanOrEqualTo(Limits.alarmSaveMs));
    });

    testWidgets('[PF5] 20 alarms: the list loads, scrolls to the last one, '
        'no errors', tags: perf, (tester) async {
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

    testWidgets('[PF6] Soak: 300 mixed actions across tabs cause no errors',
        tags: const [perf, slow], timeout: const Timeout(Duration(minutes: 5)),
        (tester) async {
      // Same seed every run, so a failure can be replayed exactly.
      await start(tester);
      final random = Random(42);
      final sw = StopwatchRobot(tester);
      final timer = TimerRobot(tester);
      var tab = ClockTab.alarm;

      for (var i = 0; i < 300; i++) {
        final roll = random.nextInt(10);
        if (roll < 3) {
          tab = ClockTab.values[random.nextInt(ClockTab.values.length)];
          await app.openTab(tab);
        } else if (tab == ClockTab.stopwatch) {
          if (sw.isRunning && roll < 7) {
            await sw.lap();
          } else if (sw.isRunning) {
            await sw.pause();
          } else if (sw.resetButton.evaluate().isNotEmpty && roll == 9) {
            await sw.reset();
          } else {
            await sw.start();
          }
        } else if (tab == ClockTab.timer) {
          if (timer.onSetupScreen) {
            // 30 min: can't finish (and ring) during the soak.
            await timer.playPreset(const Duration(minutes: 30));
          } else if (timer.pauseButton.evaluate().isNotEmpty) {
            await timer.pause();
          } else if (timer.resumeButton.evaluate().length == 1) {
            await timer.resume();
          }
        }
        if (i % 50 == 49) {
          debugPrint('[PF6] ${i + 1} actions done');
          app.expectNoFrameworkErrors();
        }
      }
      app.expectNoFrameworkErrors();
    });
  });
}

/// Limits for the PF tests, set for a development PC.
/// TODO(comet): measure on the Mecha Comet and adjust; keep the PC values
/// here as comments so both are visible.
abstract final class Limits {
  static const launchMs = 2000;
  static const tabSwitchMs = 100;
  static const stopwatchUpdatesPerSecond = 20;
  static const alarmSaveMs = 1500;
}
