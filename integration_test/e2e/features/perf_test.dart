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

/// Performance measurements. NOT part of the default suite — `all_test.dart`
/// does not import this file, so a normal run never touches it.
///
/// IMPORTANT: `flutter-elinux test` builds in debug (JIT). Debug timings do not
/// reflect the release build on the Comet, and `watchPerformance` returns no
/// engine timeline in debug, so the frame tests (PF2/PF3) cannot measure there.
/// These tests therefore only LOG their numbers — they do not assert limits —
/// so they can't pass or fail vacuously.
///
/// To get real numbers, run against a profile build on the device:
///   flutter-elinux drive --profile \
///     --driver=test_driver/integration_driver.dart \
///     --target=integration_test/e2e/features/perf_test.dart -d elinux-wayland
/// Once you have Comet baselines, set [Limits] and turn the `expect`s back on
/// (search "TODO(comet): assert").
///
/// Needs mxclockd running (PF4, PF6). Run isolated — see README.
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

  testWidgets('[PF1] Launch time (target ${Limits.launchMs} ms)',
      (tester) async {
    // From main() to the first screen settled; not a cold device boot.
    app = AppRobot(tester);
    await resetAppData();
    final ms = await timeMs(() => app.launch(clean: false));
    debugPrint('[PF1] launch: $ms ms (target ${Limits.launchMs} ms, debug)');
    // TODO(comet): assert ms <= Limits.launchMs once measured in profile.
  });

  testWidgets('[PF2] Tab switches: frame build times', (tester) async {
    // Measures the app's actual per-frame build cost via the engine timeline.
    // Produces data only in a profile build; in debug it logs "no summary".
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

  testWidgets('[PF3] Running stopwatch: frame build times', (tester) async {
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    await start(tester);
    await app.openTab(ClockTab.stopwatch);
    final sw = StopwatchRobot(tester);
    await sw.start();

    final before = sw.elapsed;
    await binding.watchPerformance(() async {
      await tester.pumpFor(const Duration(seconds: 3));
    }, reportKey: 'stopwatch_running');
    // Correctness check, valid in any build: time must not go backwards.
    expect(sw.elapsed >= before, isTrue,
        reason: 'Stopwatch time must never go backwards');

    _reportFrameTimes('PF3', binding, 'stopwatch_running');
  });

  testWidgets('[PF4] Alarm save time (target ${Limits.alarmSaveMs} ms)',
      (tester) async {
    // ✓ tapped → "Alarm set for …" shown: editor close + mxclockd reply.
    await start(tester);
    final alarm = AlarmRobot(tester);
    await alarm.openNew();
    await alarm.setTime(7, 10, am: true);

    final clock = Stopwatch()..start();
    await tester.tap(alarm.saveButton);
    await tester.pumpUntilFound(alarm.message(Texts.alarmSetForPrefix));
    final ms = clock.elapsedMilliseconds;
    debugPrint('[PF4] alarm save: $ms ms (target ${Limits.alarmSaveMs} ms, debug)');
    // TODO(comet): assert ms <= Limits.alarmSaveMs once measured in profile.
  });

  testWidgets('[PF6] Soak: 300 mixed actions across tabs',
      tags: slow, timeout: const Timeout(Duration(minutes: 5)),
      (tester) async {
    // Two things here: (a) no framework error over 300 actions — a real
    // stability check, valid in debug, asserted below; (b) RSS growth — a
    // device metric, debug-inflated, so only logged.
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

    final grewMb = (ProcessInfo.currentRss - rssBefore) / (1024 * 1024);
    debugPrint('[PF6] RSS grew ${grewMb.toStringAsFixed(1)} MB over 300 actions '
        '(target < ${Limits.soakRssGrowthMb} MB, debug)');
    // TODO(comet): assert grewMb < Limits.soakRssGrowthMb once measured in profile.
  });
}

/// Logs the frame build/raster percentiles watchPerformance recorded under
/// [key]. In debug the engine timeline comes back empty and only a note is
/// printed. No pass/fail limit is applied here: debug numbers aren't meaningful
/// and profile numbers need a Comet baseline first (see file header).
void _reportFrameTimes(
    String id, IntegrationTestWidgetsFlutterBinding binding, String key) {
  final summary = binding.reportData?[key];
  if (summary is! Map) {
    debugPrint('[$id] no timeline summary (debug build — run in profile to measure)');
    return;
  }
  num? field(String k) => summary[k] as num?;
  final buildAvg = field('average_frame_build_time_millis');
  final buildP99 = field('99th_percentile_frame_build_time_millis');
  final rasterP99 = field('99th_percentile_frame_rasterizer_time_millis');
  debugPrint('[$id] build avg=${buildAvg}ms p99=${buildP99}ms  '
      'raster p99=${rasterP99}ms  (target p99 ${Limits.frameBuildP99Ms}ms)');
  // TODO(comet): assert buildP99 <= Limits.frameBuildP99Ms once baselined.
}

/// Target numbers for the PF measurements. These are NOT asserted yet — they
/// are the goalposts to set and enforce once measured on the Mecha Comet in a
/// profile build.
abstract final class Limits {
  static const launchMs = 2000; // PF1: main() → first screen
  static const alarmSaveMs = 1500; // PF4: ✓ → "Alarm set for …"
  static const frameBuildP99Ms = 50; // PF2/PF3: 99th-pct frame build time
  static const soakRssGrowthMb = 150; // PF6: max RSS growth over the soak
}
