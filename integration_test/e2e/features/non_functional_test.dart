import 'dart:io' show ProcessInfo;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide testWidgets;
import 'package:integration_test/integration_test.dart';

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

    testWidgets('[PF2] Tab switches: real frame build times (percentiles)',
        tags: perf, (tester) async {
      // Measures the app's actual per-frame build cost via the engine timeline
      // (watchPerformance), not how fast the harness pumps frames.
      final binding = IntegrationTestWidgetsFlutterBinding.instance;
      await start(tester);
      await binding.watchPerformance(() async {
        for (final tab in const [
          ClockTab.stopwatch, ClockTab.worldClock, ClockTab.timer,
          ClockTab.alarm, ClockTab.timer, ClockTab.stopwatch,
          ClockTab.alarm, ClockTab.worldClock,
        ]) {
          await app.openTab(tab);
        }
      }, reportKey: 'tab_switches');
      _reportFrameTimes('PF2', binding, 'tab_switches');
    });

    testWidgets('[PF3] Running stopwatch: real frame build times (percentiles)',
        tags: perf, (tester) async {
      final binding = IntegrationTestWidgetsFlutterBinding.instance;
      await start(tester);
      await app.openTab(ClockTab.stopwatch);
      final sw = StopwatchRobot(tester);
      await sw.start();

      final before = sw.elapsed;
      await binding.watchPerformance(() async {
        await tester.pumpFor(const Duration(seconds: 3));
      }, reportKey: 'stopwatch_running');
      expect(sw.elapsed >= before, isTrue,
          reason: 'Stopwatch time must never go backwards');

      _reportFrameTimes('PF3', binding, 'stopwatch_running');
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
      final rssBefore = ProcessInfo.currentRss;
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

      // Leak check: resident memory should not balloon over 300 actions.
      final grewMb = (ProcessInfo.currentRss - rssBefore) / (1024 * 1024);
      debugPrint('[PF6] RSS grew ${grewMb.toStringAsFixed(1)} MB over 300 actions');
      expect(grewMb, lessThan(Limits.soakRssGrowthMb),
          reason: 'RSS grew ${grewMb.toStringAsFixed(1)} MB — possible leak '
              '(limit ${Limits.soakRssGrowthMb} MB, tune on the Comet)');
    });

    testWidgets('[PF7] Each tab is idle (schedules no frames) when nothing '
        'is running', tags: perf, (tester) async {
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

/// Prints the frame build/raster percentiles watchPerformance recorded under
/// [key], and asserts the 99th-percentile build time stays under the
/// (generous, PC-set) limit when the data is present. In debug mode the engine
/// timeline can come back empty; then only a note is printed. Tune the limit
/// on the Comet.
void _reportFrameTimes(
    String id, IntegrationTestWidgetsFlutterBinding binding, String key) {
  final summary = binding.reportData?[key];
  if (summary is! Map) {
    debugPrint('[$id] no timeline summary (ok in debug); limit check skipped');
    return;
  }
  num? field(String k) => summary[k] as num?;
  final buildAvg = field('average_frame_build_time_millis');
  final buildP99 = field('99th_percentile_frame_build_time_millis');
  final rasterP99 = field('99th_percentile_frame_rasterizer_time_millis');
  debugPrint('[$id] build avg=${buildAvg}ms p99=${buildP99}ms  '
      'raster p99=${rasterP99}ms');
  if (buildP99 != null) {
    expect(buildP99, lessThanOrEqualTo(Limits.frameBuildP99Ms),
        reason: '$id 99th-percentile frame build time ${buildP99}ms exceeds '
            '${Limits.frameBuildP99Ms}ms (tune on the Comet)');
  }
}

/// Limits for the PF tests, set generously for a development PC.
/// TODO(comet): measure real numbers on the Mecha Comet and tighten these.
abstract final class Limits {
  static const launchMs = 2000; // PF1: main() → first screen
  static const alarmSaveMs = 1500; // PF4: ✓ → "Alarm set for …"
  static const frameBuildP99Ms = 50; // PF2/PF3: 99th-pct frame build time
  static const soakRssGrowthMb = 150; // PF6: max RSS growth over the soak
}
