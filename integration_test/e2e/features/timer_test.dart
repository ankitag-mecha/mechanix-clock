import 'package:flutter_test/flutter_test.dart' hide testWidgets;

import '../helpers/clockd.dart';
import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../helpers/waits.dart';
import '../robots/app_robot.dart';
import '../robots/timer_robot.dart';

/// Phase 2: Timer. See TEST_PLAN.md, section TM.
///
/// NEEDS mxclockd RUNNING: timers are scheduled and rung by the daemon.
/// Every test starts with an empty daemon (resetAppData clears it).
/// TM9 lets a timer ring: expect a desktop notification and sound.
void main() {
  initSuite();

  late AppRobot app;
  late TimerRobot timer;

  const oneMinute = Duration(minutes: 1);
  const fiveMinutes = Duration(minutes: 5);
  const tenMinutes = Duration(minutes: 10);

  /// Fresh app (empty daemon), on the Timer tab.
  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    timer = TimerRobot(tester);
    expect(await Clockd.isRunning(), isTrue,
        reason: 'Start mxclockd first: timer tests need it');
    await app.launch();
    await app.openTab(ClockTab.timer);
  }

  int ms(Duration d) => d.inMilliseconds;

  // ===========================================================================
  // TM. SETUP SCREEN
  // ===========================================================================
  group('Timer: setup screen', () {
    testWidgets('[TM1] Fresh install: picker 00:01:00 and the default presets',
        tags: cleanState, (tester) async {
      await start(tester);
      timer.expectSetupScreen();
      expect(timer.pickerValue, oneMinute);
      expect(timer.presets, [
        for (var i = 0; i < Texts.timerPresets.length; i++)
          (Texts.timerPresets[i], Texts.timerPresetSubtitles[i]),
      ]);
    });

    testWidgets('[TM2] × sets the picker to 00:00:00; start then does nothing',
        (tester) async {
      await start(tester);
      await timer.resetPicker();
      await timer.tapStartButton();
      timer.expectSetupScreen();
      expect(await Clockd.runningTimerCount(), 0,
          reason: 'Nothing may be scheduled for 00:00:00');
    });

    testWidgets('[TM3] Tapping a preset loads it into the picker',
        (tester) async {
      await start(tester);
      await timer.selectPreset(fiveMinutes);
      expect(timer.pickerValue, fiveMinutes);
      timer.expectSetupScreen(); // selecting does not start it
    });
  });

  // ===========================================================================
  // TM. RUNNING AND PAUSED
  // ===========================================================================
  group('Timer: run and pause', () {
    testWidgets('[TM4] Playing a preset starts it: countdown row, pause, '
        '+ and running dot', (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      timer.expectRunning();
      expect(ms(timer.runningRemaining), inInclusiveRange(58000, 60000));
      expect(await Clockd.runningTimerCount(), 1,
          reason: 'mxclockd should be counting it');
    });

    testWidgets('[TM5] The countdown goes down in real time', tags: slow,
        (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      final before = timer.runningRemaining;
      await timer.wait(const Duration(seconds: 2));
      final after = timer.runningRemaining;
      expect(ms(before - after), inInclusiveRange(1000, 3000),
          reason: 'About 2 s should come off ($before → $after)');
    });

    testWidgets('[TM6] Pause freezes the time; resume shown, running dot gone',
        (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      await timer.wait(const Duration(seconds: 1));
      await timer.pause();
      timer.expectPaused();
      final frozen = timer.pausedRemaining;
      await timer.wait(const Duration(milliseconds: 1500));
      expect(timer.pausedRemaining, frozen,
          reason: 'Paused time must not change');
      expect(await Clockd.runningTimerCount(), 0,
          reason: 'A paused timer must not be scheduled to ring');
    });

    testWidgets('[TM7] Resume continues from the paused time', (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      await timer.wait(const Duration(seconds: 2));
      await timer.pause();
      final paused = timer.pausedRemaining;

      await timer.resume();
      await timer.wait(const Duration(milliseconds: 1200));
      final resumed = timer.runningRemaining;

      expect(resumed <= paused, isTrue,
          reason: 'Should count down from $paused, not restart (got $resumed)');
      expect(ms(paused - resumed), lessThanOrEqualTo(3000),
          reason: 'Paused time should not count ($paused → $resumed)');
    });

    testWidgets('[TM8] Only one timer runs: starting another pauses the first',
        (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      await timer.playPreset(fiveMinutes); // from the play screen

      final rows = timer.activeTimers;
      expect(rows.length, 2, reason: 'Two timers on screen: $rows');
      expect(rows.where((t) => t.running).length, 1,
          reason: 'Exactly one running: $rows');
      expect(ms(timer.runningRemaining), greaterThan(4 * 60 * 1000),
          reason: 'The 5 min timer is the running one');
      expect(ms(timer.pausedRemaining), lessThanOrEqualTo(60000),
          reason: 'The 1 min timer is paused');
      expect(await Clockd.runningTimerCount(), 1);
    });
  });

  // ===========================================================================
  // TM. CUSTOM TIMERS, FINISHING, PRESETS
  // ===========================================================================
  group('Timer: custom, finish and presets', () {
    testWidgets('[TM9] A short custom timer reaches 0 and the setup screen '
        'returns (mxclockd rings it)', tags: slow, (tester) async {
      await start(tester);
      await timer.setPicker(const Duration(seconds: 3));
      await timer.startFromPicker();
      expect(ms(timer.runningRemaining), lessThanOrEqualTo(3000));
      final daemonIds = await Clockd.runningTimerIds();
      expect(daemonIds.length, 1, reason: 'mxclockd should have the timer');
      // After it fires it rings for up to 5 min: stop it when the test ends,
      // pass or fail, so later tests run quietly.
      addTearDown(() => Clockd.removeTimers(daemonIds));

      await timer.waitUntilFinished(timeout: const Duration(seconds: 10));
      timer.expectSetupScreen();
      expect(await Clockd.runningTimerCount(), 0,
          reason: 'mxclockd should have fired it');

    });

    testWidgets('[TM10] A custom time is saved as a new preset',
        (tester) async {
      await start(tester);
      await timer.setPicker(const Duration(seconds: 7));
      await timer.startFromPicker();
      expect(ms(timer.runningRemaining), lessThanOrEqualTo(7000));

      await timer.pause(); // so it can't finish while we look
      await timer.openSetup();
      expect(timer.presets, contains(('00:07', '7 secs')));
    });

    testWidgets('[TM11] Starting from setup replaces the old timer '
        '(it will not ring)', (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      await timer.openSetup();
      await timer.playPreset(tenMinutes);

      final rows = timer.activeTimers;
      expect(rows.length, 1, reason: 'Old timer should be gone: $rows');
      expect(ms(timer.runningRemaining), greaterThan(9 * 60 * 1000));
      expect(await Clockd.runningTimerCount(), 1,
          reason: 'The replaced timer must be removed from mxclockd');
    });

    testWidgets('[TM12] A deleted preset is gone, also after a restart',
        (tester) async {
      await start(tester);
      await timer.deletePreset(tenMinutes);
      expect(timer.presetRow(tenMinutes), findsNothing);

      await app.relaunch();
      app.expectOnTab(ClockTab.timer);
      await tester.pumpUntilFound(timer.presetRow(fiveMinutes));
      expect(timer.presetRow(tenMinutes), findsNothing,
          reason: 'Deleted preset came back after a restart');
      expect(timer.presetRow(fiveMinutes), findsOneWidget,
          reason: 'Other presets stay');
    });
  });

  // ===========================================================================
  // TM. BACKGROUND AND RESTORE
  // ===========================================================================
  group('Timer: background and restore', () {
    testWidgets('[TM13] Keeps counting on another tab; running dot shows there',
        tags: slow, (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      final before = timer.runningRemaining;

      await app.openTab(ClockTab.stopwatch);
      expect(timer.runningDot, findsOneWidget,
          reason: 'Running dot should show from any tab');
      await timer.wait(const Duration(seconds: 2));

      await app.openTab(ClockTab.timer);
      final after = timer.runningRemaining;
      expect(ms(before - after), greaterThanOrEqualTo(1000),
          reason: 'Timer should count while hidden ($before → $after)');
    });

    testWidgets('[TM14] A running timer keeps running after an app restart',
        tags: slow, (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      final before = timer.runningRemaining;

      await app.relaunch();
      app.expectOnTab(ClockTab.timer);
      await tester.pumpUntilFound(timer.pauseButton); // reloaded from mxclockd
      timer.expectRunning();
      final after = timer.runningRemaining;
      expect(after <= before, isTrue, reason: '$before → $after');
      expect(ms(before - after), lessThan(5000),
          reason: 'Restored from mxclockd, not restarted ($before → $after)');
    });

    testWidgets('[TM15] A paused timer is restored paused, same time left',
        (tester) async {
      await start(tester);
      await timer.playPreset(oneMinute);
      await timer.wait(const Duration(seconds: 1));
      await timer.pause();
      final frozen = timer.pausedRemaining;

      await app.relaunch();
      app.expectOnTab(ClockTab.timer);
      await tester.pumpUntilFound(timer.resumeButton); // reloaded from storage
      timer.expectPaused();
      expect(timer.pausedRemaining, frozen);
    });
  });
}
