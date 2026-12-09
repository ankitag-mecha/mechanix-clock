import 'package:flutter_test/flutter_test.dart' hide testWidgets;

import '../helpers/clockd.dart';
import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../helpers/waits.dart';
import '../robots/alarm_robot.dart';
import '../robots/app_robot.dart';

/// Phase 4: Alarms. See TEST_PLAN.md, section AL.
///
/// NEEDS mxclockd RUNNING: alarms are stored and rung by the daemon.
/// Every test starts with no alarms (resetAppData clears mxclockd).
/// Many tests also check what mxclockd really stored, not just the screen.
///
/// Times used are far from "now" on purpose, so no alarm rings mid-run.
void main() {
  initSuite();

  late AppRobot app;
  late AlarmRobot alarm;

  const mondayToFriday = [1, 2, 3, 4, 5]; // 0 = Sunday … 6 = Saturday
  const everyDay = [0, 1, 2, 3, 4, 5, 6];

  /// Fresh app (no alarms), on the Alarm tab (where the app opens).
  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    alarm = AlarmRobot(tester);
    expect(await Clockd.isRunning(), isTrue,
        reason: 'Start mxclockd first: alarm tests need it');
    await app.launch();
    app.expectOnTab(ClockTab.alarm);
  }

  /// The single alarm mxclockd has (24-hour time, days as a bitmask).
  Future<ClockdAlarm> daemonAlarm() async {
    final all = await Clockd.alarms();
    expect(all.length, 1, reason: 'mxclockd should have exactly one alarm');
    return all.single;
  }

  // ===========================================================================
  // AL. CREATE
  // ===========================================================================
  group('Alarm: create', () {
    testWidgets('[AL1] Fresh install: "NO ALARMS"', tags: cleanState,
        (tester) async {
      await start(tester);
      alarm.expectEmpty();
    });

    testWidgets('[AL2] + opens a new alarm: Once, Digital beeps, snooze on '
        '10 min, no label', (tester) async {
      await start(tester);
      await alarm.openNew();
      expect(alarm.rowTexts(AlarmKeys.repeatRow), contains('ONCE'));
      expect(alarm.rowTexts(AlarmKeys.soundRow), contains('Digital beeps'));
      expect(alarm.rowTexts(AlarmKeys.snoozeDurationRow), contains('10 min'));
      expect(alarm.rowTexts(AlarmKeys.labelRow), contains(Texts.enterLabel));
      expect(alarm.canSave, isTrue, reason: 'A new alarm can be saved as is');
    });

    testWidgets('[AL3] Saving a new alarm: list row, "Alarm set for …", '
        'stored in mxclockd', (tester) async {
      await start(tester);
      final message = await alarm.addAlarm(7, 10, am: true);

      expect(message, startsWith(Texts.alarmSetForPrefix));
      expect(message, endsWith('from now'));
      final row = alarm.alarmAt('07:10 AM');
      expect(row.on, isTrue);
      expect(row.days, isEmpty, reason: 'Shows "Once"');

      final stored = await daemonAlarm();
      expect((stored.hour, stored.minute), (7, 10));
      expect(stored.days, 0, reason: 'Once = no repeat days');
      expect(stored.enabled, isTrue);
    });

    testWidgets('[AL4] A PM time is saved as PM (19:10 in mxclockd)',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: false);
      expect(alarm.times, ['07:10 PM']);
      expect((await daemonAlarm()).hour, 19);
    });

    testWidgets('[AL5] Alarms are listed by time of day (12 AM first)',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(9, 0, am: false);
      await alarm.addAlarm(6, 30, am: true);
      await alarm.addAlarm(12, 15, am: false); // 12:15 PM = noon
      await alarm.addAlarm(12, 5, am: true); // 12:05 AM = just after midnight
      expect(alarm.times, ['12:05 AM', '06:30 AM', '12:15 PM', '09:00 PM']);
    });

    testWidgets('[AL6] Back without saving creates nothing', (tester) async {
      await start(tester);
      await alarm.openNew();
      await alarm.setTime(7, 10, am: true);
      await alarm.back();
      alarm.expectEmpty();
      expect(await Clockd.alarms(), isEmpty);
    });

    testWidgets('[AL7] A second alarm at the same time is refused',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true);
      await alarm.openNew();
      await alarm.setTime(7, 10, am: true);
      await alarm.trySave();

      expect(alarm.message(Texts.alarmAlreadyExists), findsOneWidget);
      expect(alarm.editorOpen, isTrue, reason: 'Editor stays open');
      expect((await Clockd.alarms()).length, 1);
    });
  });

  // ===========================================================================
  // AL. REPEAT, LABEL, SOUND, SNOOZE
  // ===========================================================================
  group('Alarm: options', () {
    testWidgets('[AL8] Repeat Mon–Fri: day bubbles in the list, weekdays in '
        'mxclockd', (tester) async {
      await start(tester);
      await alarm.addAlarm(6, 45, am: true, repeat: mondayToFriday);
      expect(alarm.alarmAt('06:45 AM').days, mondayToFriday);
      // Daemon bits: 0 = Monday … 6 = Sunday → Mon–Fri = 0b0011111.
      expect((await daemonAlarm()).days, 0x1F);
    });

    testWidgets('[AL9] Repeat every day shows "Daily"', (tester) async {
      await start(tester);
      await alarm.addAlarm(6, 45, am: true, repeat: everyDay);
      expect(alarm.alarmAt('06:45 AM').days, everyDay);
      expect(find.text('Daily'), findsOneWidget);
      expect((await daemonAlarm()).days, 0x7F);
    });

    testWidgets('[AL10] Repeat Sat + Sun is kept as those two days',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(9, 0, am: true, repeat: [0, 6]);
      expect(alarm.alarmAt('09:00 AM').days, [0, 6]);
      expect((await daemonAlarm()).days, 0x60, reason: 'Saturday + Sunday bits');
    });

    testWidgets('[AL11] A label shows under the time and is stored',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(8, 0, am: true, label: 'Medicine');
      expect(alarm.alarmAt('08:00 AM').label, 'Medicine');
      expect((await daemonAlarm()).label, 'Medicine');
    });

    testWidgets('[AL12] A label over 40 characters is refused', (tester) async {
      await start(tester);
      await alarm.openNew();
      await alarm.openLabelSheet();
      await alarm.typeLabel('x' * 41);
      expect(alarm.message(Texts.alarmLabelTooLong), findsOneWidget);

      await tester.tap(find.byKey(AlarmKeys.labelSave));
      await tester.settle();
      expect(find.byKey(AlarmKeys.labelField), findsOneWidget,
          reason: 'Sheet stays open: save is disabled');
    });

    testWidgets('[AL13] Sound: Music box is shown and stored', (tester) async {
      await start(tester);
      await alarm.openNew();
      await alarm.setTime(8, 0, am: true);
      await alarm.setSound('music_box');
      expect(alarm.rowTexts(AlarmKeys.soundRow), contains('Music box'));
      await alarm.save();

      expect((await daemonAlarm()).sound, endsWith('music_box.ogg'));
      await alarm.open('08:00 AM');
      expect(alarm.rowTexts(AlarmKeys.soundRow), contains('Music box'),
          reason: 'Reopened alarm keeps its sound');
    });

    testWidgets('[AL14] Snooze duration 5 min is shown and stored',
        (tester) async {
      await start(tester);
      await alarm.openNew();
      await alarm.setTime(8, 0, am: true);
      await alarm.setSnoozeMinutes(5);
      expect(alarm.rowTexts(AlarmKeys.snoozeDurationRow), contains('5 min'));
      await alarm.save();
      final stored = await daemonAlarm();
      expect(stored.snoozeMinutes, 5);
      expect(stored.snoozeEnabled, isTrue);
    });

    testWidgets('[AL15] Snooze off is stored; its duration can no longer '
        'be changed', (tester) async {
      await start(tester);
      await alarm.openNew();
      await alarm.setTime(8, 0, am: true);
      await alarm.toggleSnooze(); // off
      final durationRow = find.byKey(AlarmKeys.snoozeDurationRow);
      await tester.ensureVisible(durationRow);
      await tester.settle();
      await tester.tap(durationRow);
      await tester.settle();
      expect(find.byKey(AlarmKeys.snoozeDone), findsNothing,
          reason: 'The snooze duration page must not open');
      await alarm.save();
      expect((await daemonAlarm()).snoozeEnabled, isFalse);
    });
  });

  // ===========================================================================
  // AL. EDIT, TOGGLE, DELETE
  // ===========================================================================
  group('Alarm: edit, toggle, delete', () {
    testWidgets('[AL16] Editing changes the alarm, not adds one',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true);
      await alarm.open('07:10 AM');
      expect(alarm.editorTime, '07:10 AM', reason: 'Editor opens on its time');
      await alarm.setTime(8, 20, am: true);
      await alarm.save();

      expect(alarm.times, ['08:20 AM']);
      final stored = await daemonAlarm();
      expect((stored.hour, stored.minute), (8, 20));
    });

    testWidgets('[AL17] Save is greyed out until something changes',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true);
      await alarm.open('07:10 AM');
      expect(alarm.canSave, isFalse, reason: 'Nothing changed yet');
      await alarm.setLabel('Gym');
      expect(alarm.canSave, isTrue, reason: 'Label changed');
    });

    testWidgets('[AL18] The switch turns an alarm off and on (also in '
        'mxclockd)', (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true);

      await alarm.toggle('07:10 AM');
      expect(alarm.alarmAt('07:10 AM').on, isFalse);
      expect((await daemonAlarm()).enabled, isFalse);

      await alarm.toggle('07:10 AM');
      expect(alarm.alarmAt('07:10 AM').on, isTrue);
      expect((await daemonAlarm()).enabled, isTrue);
    });

    testWidgets('[AL19] An alarm can\'t be switched on while another alarm '
        'at the same time is on', (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true, label: 'A');
      await alarm.toggle('07:10 AM'); // A off
      await alarm.addAlarm(7, 10, am: true, label: 'B'); // allowed: A is off

      final a = alarm.alarms.firstWhere((r) => r.label == 'A');
      await alarm.tapSwitchOf(a.id); // try to turn A on
      await tester.pumpUntilFound(alarm.message(Texts.alarmAlreadyExists));

      expect(alarm.alarms.firstWhere((r) => r.label == 'A').on, isFalse,
          reason: 'A stays off');
    });

    testWidgets('[AL20] Delete from the list asks first; Cancel keeps it, '
        'Delete removes it', (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true);

      await alarm.deleteFromList('07:10 AM', confirm: false);
      expect(alarm.times, ['07:10 AM'], reason: 'Cancel keeps it');

      await alarm.deleteFromList('07:10 AM');
      alarm.expectEmpty();
      expect(await Clockd.alarms(), isEmpty);
    });

    testWidgets('[AL21] Delete from the editor removes the alarm',
        (tester) async {
      await start(tester);
      await alarm.addAlarm(7, 10, am: true);
      await alarm.open('07:10 AM');
      await alarm.deleteFromEditor();
      await tester.pumpUntilFound(alarm.noAlarms);
      expect(await Clockd.alarms(), isEmpty);
    });

    testWidgets('[AL22] Alarms come back after an app restart (from '
        'mxclockd), with their settings', (tester) async {
      await start(tester);
      await alarm.addAlarm(6, 45, am: true, repeat: mondayToFriday);
      await alarm.addAlarm(9, 30, am: false, label: 'Read');
      await alarm.toggle('09:30 PM'); // off

      await app.relaunch();
      app.expectOnTab(ClockTab.alarm);
      await tester.pumpUntilFound(alarm.row('09:30 PM'));

      expect(alarm.times, ['06:45 AM', '09:30 PM']);
      expect(alarm.alarmAt('06:45 AM').days, mondayToFriday);
      final read = alarm.alarmAt('09:30 PM');
      expect(read.label, 'Read');
      expect(read.on, isFalse);
    });
  });
}
