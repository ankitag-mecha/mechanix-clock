import 'package:flutter_test/flutter_test.dart' hide testWidgets;

import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../robots/app_robot.dart';
import '../robots/stopwatch_robot.dart';

/// Phase 1: Stopwatch. See TEST_PLAN.md, section SW.
///
/// Times are compared as ranges, never exact strings: real time passes
/// between a tap and the next frame.
void main() {
  initSuite();

  late AppRobot app;
  late StopwatchRobot sw;

  const short = Duration(milliseconds: 600);
  const oneSecond = Duration(seconds: 1);

  /// Fresh app, on the Stopwatch tab.
  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    sw = StopwatchRobot(tester);
    await app.launch();
    await app.openTab(ClockTab.stopwatch);
  }

  int ms(Duration d) => d.inMilliseconds;

  // ===========================================================================
  // SW. CONTROLS
  // ===========================================================================
  group('Stopwatch: controls', () {
    testWidgets('[SW1] Idle: 00:00:00.00, start and a disabled lap button',
        (tester) async {
      await start(tester);
      sw.expectIdle();
    });

    testWidgets('[SW2] Lap button does nothing before start', (tester) async {
      await start(tester);
      await sw.tapLapButton();
      sw.expectIdle();
    });

    testWidgets('[SW3] Start: time advances', (tester) async {
      await start(tester);
      await sw.start();
      final t1 = sw.elapsed;
      await sw.wait(oneSecond);
      final t2 = sw.elapsed;
      expect(ms(t2 - t1), inInclusiveRange(800, 1500),
          reason: 'About 1 s should pass on the display (was $t1 → $t2)');
    });

    testWidgets('[SW4] Running: lap and pause shown, running dot on the tab',
        (tester) async {
      await start(tester);
      await sw.start();
      sw.expectRunning();
    });

    testWidgets('[SW5] Pause freezes the time', (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(short);
      await sw.pause();
      final frozen = sw.displayText;
      await sw.wait(oneSecond);
      expect(sw.displayText, frozen, reason: 'Paused time must not change');
    });

    testWidgets('[SW6] Paused: reset and start shown, running dot gone',
        (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(short);
      await sw.pause();
      sw.expectPaused();
    });

    testWidgets('[SW7] Resume continues from the paused time, not from 0',
        (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(oneSecond);
      await sw.pause();
      final paused = sw.elapsed;

      await sw.start(); // resume
      await sw.wait(short);
      final resumed = sw.elapsed;

      expect(resumed > paused, isTrue,
          reason: 'Should count on from $paused, got $resumed');
      expect(ms(resumed - paused), lessThan(1500),
          reason: 'Should not include the paused time ($paused → $resumed)');
    });

    testWidgets('[SW8] Reset returns to idle and clears laps', (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(short);
      await sw.lap();
      await sw.pause();
      await sw.reset();
      sw.expectIdle();
    });
  });

  // ===========================================================================
  // SW. LAPS
  // ===========================================================================
  group('Stopwatch: laps', () {
    testWidgets('[SW9] Lap adds "LAP 01" with its split and total time',
        (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(short);
      await sw.lap();

      sw.expectLapCount(1);
      final lap = sw.laps.single;
      expect(lap.label, Texts.lapLabel(1));
      expect(lap.split, lap.total, reason: 'First lap: split = total');
      expect(ms(lap.total), greaterThan(0));
      expect(lap.total <= sw.elapsed, isTrue,
          reason: 'Lap total cannot be ahead of the display');
    });

    testWidgets('[SW10] Laps numbered in order, latest at the bottom, '
        'splits add up to the total', (tester) async {
      await start(tester);
      await sw.start();
      for (var i = 0; i < 3; i++) {
        await sw.wait(short);
        await sw.lap();
      }

      sw.expectLapLabels([Texts.lapLabel(3), Texts.lapLabel(2), Texts.lapLabel(1)]);

      final latestY = tester.getCenter(find.text(Texts.lapLabel(3))).dy;
      final firstY = tester.getCenter(find.text(Texts.lapLabel(1))).dy;
      expect(latestY, greaterThan(firstY),
          reason: 'Latest lap should be at the bottom');

      final laps = sw.laps;
      final sumOfSplits =
          laps.fold<Duration>(Duration.zero, (sum, lap) => sum + lap.split);
      // Each shown value is cut to 1/100 s, so allow 10 ms per lap.
      expect(ms(laps.first.total - sumOfSplits).abs(), lessThanOrEqualTo(30),
          reason: 'Splits $sumOfSplits should add up to ${laps.first.total}');
    });

    testWidgets('[SW11] Laps stay listed after pause', (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(short);
      await sw.lap();
      await sw.wait(short);
      await sw.lap();
      await sw.pause();
      sw.expectLapLabels([Texts.lapLabel(2), Texts.lapLabel(1)]);
    });

    testWidgets('[SW12] 50 laps: latest shown, no errors', (tester) async {
      await start(tester);
      await sw.start();
      for (var i = 0; i < 50; i++) {
        await sw.lap();
      }
      expect(sw.latestLapNumber, 50);
      expect(find.text(Texts.lapLabel(50)), findsOneWidget);
      sw.expectNoFrameworkErrors();
    });
  });

  // ===========================================================================
  // SW. TIMING, BACKGROUND AND RESTORE
  // ===========================================================================
  group('Stopwatch: timing and restore', () {
    testWidgets('[SW13] Keeps counting on another tab; running dot shows there',
        tags: slow, (tester) async {
      await start(tester);
      await sw.start();
      final before = sw.elapsed;

      await app.openTab(ClockTab.worldClock);
      expect(sw.runningDot, findsOneWidget,
          reason: 'Running dot should show from any tab');
      await sw.wait(const Duration(seconds: 2));

      await app.openTab(ClockTab.stopwatch);
      final after = sw.elapsed;
      expect(ms(after - before), greaterThanOrEqualTo(1900),
          reason: 'Stopwatch should count while hidden ($before → $after)');
    });

    testWidgets('[SW14] Accuracy: 3 s of real time shows 3 s ±0.3 s',
        tags: slow, (tester) async {
      await start(tester);
      final clock = Stopwatch()..start();
      await sw.start();
      await sw.wait(const Duration(seconds: 3));
      final shown = sw.elapsed;
      final real = clock.elapsed;
      expect(ms(shown - real).abs(), lessThanOrEqualTo(300),
          reason: 'Display $shown vs real time $real');
    });

    testWidgets('[SW15] Running stopwatch keeps running after an app restart',
        tags: slow, (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(oneSecond);
      final before = sw.elapsed;

      await app.relaunch();
      app.expectOnTab(ClockTab.stopwatch); // reopens on the last tab
      sw.expectRunning();
      expect(sw.elapsed >= before, isTrue,
          reason: 'Should continue from $before, got ${sw.elapsed}');
    });

    testWidgets('[SW16] Paused time and laps are restored after a restart',
        (tester) async {
      await start(tester);
      await sw.start();
      await sw.wait(short);
      await sw.lap();
      await sw.pause();
      final frozen = sw.displayText;

      await app.relaunch();
      app.expectOnTab(ClockTab.stopwatch);
      sw.expectPaused();
      expect(sw.displayText, frozen);
      sw.expectLapLabels([Texts.lapLabel(1)]);
    });
  });

  // ===========================================================================
  // SW. KEYBOARD AND ROBUSTNESS
  // ===========================================================================
  group('Stopwatch: keyboard and robustness', () {
    testWidgets('[SW17] Space starts and pauses the stopwatch', (tester) async {
      await start(tester);
      await sw.pressSpace();
      sw.expectRunning();
      await sw.wait(short);
      await sw.pressSpace();
      sw.expectPaused();
    });

    testWidgets('[SW18] 10 fast start/pause rounds cause no errors',
        (tester) async {
      await start(tester);
      for (var i = 0; i < 10; i++) {
        await sw.start();
        await sw.pause();
      }
      sw.expectPaused();
      sw.expectNoFrameworkErrors();
    });
  });
}
