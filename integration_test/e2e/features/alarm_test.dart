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
/// Alarm times are computed from `now` (see [atHour] / [safeHour]) so they sit
/// hours in the future whatever time the suite runs — an alarm can't ring
/// before its own (few-second) test finishes.
void main() {
  initSuite();

  late AppRobot app;
  late AlarmRobot alarm;

  const mondayToFriday = [1, 2, 3, 4, 5]; // 0 = Sunday … 6 = Saturday
  const everyDay = [0, 1, 2, 3, 4, 5, 6];

  /// A safe alarm time at [hour24]:[minute], with the pieces the editor needs
  /// (12-hour, AM/PM) and the string the list shows.
  ({int hour12, int minute, bool am, int hour24, String display}) atHour(
      int hour24, int minute) {
    final am = hour24 < 12;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return (
      hour12: hour12,
      minute: minute,
      am: am,
      hour24: hour24,
      display: '${hour12.toString().padLeft(2, '0')}:'
          '${minute.toString().padLeft(2, '0')} ${am ? 'AM' : 'PM'}',
    );
  }

  /// An hour-of-day ~5 h ahead of now: far enough that an alarm set there does
  /// not ring during the test. [safePmHour] forces an afternoon/evening hour.
  int safeHour() => (DateTime.now().hour + 5) % 24;
  int safePmHour() {
    final h = safeHour();
    return h < 12 ? h + 12 : h;
  }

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
      final t = atHour(safeHour(), 10);
      final message = await alarm.addAlarm(t.hour12, t.minute, am: t.am);

      expect(message, startsWith(Texts.alarmSetForPrefix));
      expect(message, endsWith('from now'));
      final row = alarm.alarmAt(t.display);
      expect(row.on, isTrue);
      expect(row.days, isEmpty, reason: 'Shows "Once"');

      final stored = await daemonAlarm();
      expect((stored.hour, stored.minute), (t.hour24, t.minute));
      expect(stored.days, 0, reason: 'Once = no repeat days');
      expect(stored.enabled, isTrue);
    });

    testWidgets('[AL4] A PM time is saved as a 24-hour PM time in mxclockd',
        (tester) async {
      await start(tester);
      final t = atHour(safePmHour(), 10);
      expect(t.am, isFalse, reason: 'This slot is a PM time');
      await alarm.addAlarm(t.hour12, t.minute, am: t.am);
      expect(alarm.times, [t.display]);
      final hour = (await daemonAlarm()).hour;
      expect(hour, t.hour24);
      expect(hour, greaterThanOrEqualTo(12), reason: 'PM is 12..23');
    });

    testWidgets('[AL5] Alarms are listed sorted by time of day', (tester) async {
      await start(tester);
      final base = safeHour();
      final times = [
        atHour(base, 0),
        atHour((base + 2) % 24, 30),
        atHour((base + 5) % 24, 15),
        atHour((base + 9) % 24, 45),
      ];
      // Add them out of order; the list must sort them.
      for (final i in [2, 0, 3, 1]) {
        await alarm.addAlarm(times[i].hour12, times[i].minute, am: times[i].am);
      }
      final expected = [...times]..sort((a, b) =>
          (a.hour24 * 60 + a.minute).compareTo(b.hour24 * 60 + b.minute));
      expect(alarm.times, expected.map((t) => t.display).toList());
    });

    testWidgets('[AL6] Back without saving creates nothing', (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.openNew();
      await alarm.setTime(t.hour12, t.minute, am: t.am);
      await alarm.back();
      alarm.expectEmpty();
      expect(await Clockd.alarms(), isEmpty);
    });

    testWidgets('[AL7] A second alarm at the same time is refused',
        (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am);
      await alarm.openNew();
      await alarm.setTime(t.hour12, t.minute, am: t.am);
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
      final t = atHour(safeHour(), 45);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am, repeat: mondayToFriday);
      expect(alarm.alarmAt(t.display).days, mondayToFriday);
      // Daemon bits: 0 = Monday … 6 = Sunday → Mon–Fri = 0b0011111.
      expect((await daemonAlarm()).days, 0x1F);
    });

    testWidgets('[AL9] Repeat every day shows "Daily"', (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 45);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am, repeat: everyDay);
      expect(alarm.alarmAt(t.display).days, everyDay);
      expect(find.text('Daily'), findsOneWidget);
      expect((await daemonAlarm()).days, 0x7F);
    });

    testWidgets('[AL10] Repeat Sat + Sun is kept as those two days',
        (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 0);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am, repeat: [0, 6]);
      expect(alarm.alarmAt(t.display).days, [0, 6]);
      expect((await daemonAlarm()).days, 0x60, reason: 'Saturday + Sunday bits');
    });

    testWidgets('[AL11] A label shows under the time and is stored',
        (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 0);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am, label: 'Medicine');
      expect(alarm.alarmAt(t.display).label, 'Medicine');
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
      final t = atHour(safeHour(), 0);
      await alarm.openNew();
      await alarm.setTime(t.hour12, t.minute, am: t.am);
      await alarm.setSound('music_box');
      expect(alarm.rowTexts(AlarmKeys.soundRow), contains('Music box'));
      await alarm.save();

      expect((await daemonAlarm()).sound, endsWith('music_box.ogg'));
      await alarm.open(t.display);
      expect(alarm.rowTexts(AlarmKeys.soundRow), contains('Music box'),
          reason: 'Reopened alarm keeps its sound');
    });

    testWidgets('[AL14] Snooze duration 5 min is shown and stored',
        (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 0);
      await alarm.openNew();
      await alarm.setTime(t.hour12, t.minute, am: t.am);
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
      final t = atHour(safeHour(), 0);
      await alarm.openNew();
      await alarm.setTime(t.hour12, t.minute, am: t.am);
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
      final t1 = atHour(safeHour(), 10);
      final t2 = atHour((safeHour() + 3) % 24, 20);
      await alarm.addAlarm(t1.hour12, t1.minute, am: t1.am);
      await alarm.open(t1.display);
      expect(alarm.editorTime, t1.display, reason: 'Editor opens on its time');
      await alarm.setTime(t2.hour12, t2.minute, am: t2.am);
      await alarm.save();

      expect(alarm.times, [t2.display]);
      final stored = await daemonAlarm();
      expect((stored.hour, stored.minute), (t2.hour24, t2.minute));
    });

    testWidgets('[AL17] Save is greyed out until something changes',
        (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am);
      await alarm.open(t.display);
      expect(alarm.canSave, isFalse, reason: 'Nothing changed yet');
      await alarm.setLabel('Gym');
      expect(alarm.canSave, isTrue, reason: 'Label changed');
    });

    testWidgets('[AL18] The switch turns an alarm off and on (also in '
        'mxclockd)', (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am);

      await alarm.toggle(t.display);
      expect(alarm.alarmAt(t.display).on, isFalse);
      expect((await daemonAlarm()).enabled, isFalse);

      await alarm.toggle(t.display);
      expect(alarm.alarmAt(t.display).on, isTrue);
      expect((await daemonAlarm()).enabled, isTrue);
    });

    testWidgets('[AL19] An alarm can\'t be switched on while another alarm '
        'at the same time is on', (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am, label: 'A');
      await alarm.toggle(t.display); // A off
      await alarm.addAlarm(t.hour12, t.minute, am: t.am, label: 'B'); // A is off

      final a = alarm.alarms.firstWhere((r) => r.label == 'A');
      await alarm.tapSwitchOf(a.id); // try to turn A on
      await tester.pumpUntilFound(alarm.message(Texts.alarmAlreadyExists));

      expect(alarm.alarms.firstWhere((r) => r.label == 'A').on, isFalse,
          reason: 'A stays off');
    });

    testWidgets('[AL20] Delete from the list asks first; Cancel keeps it, '
        'Delete removes it', (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am);

      await alarm.deleteFromList(t.display, confirm: false);
      expect(alarm.times, [t.display], reason: 'Cancel keeps it');

      await alarm.deleteFromList(t.display);
      alarm.expectEmpty();
      expect(await Clockd.alarms(), isEmpty);
    });

    testWidgets('[AL21] Delete from the editor removes the alarm',
        (tester) async {
      await start(tester);
      final t = atHour(safeHour(), 10);
      await alarm.addAlarm(t.hour12, t.minute, am: t.am);
      await alarm.open(t.display);
      await alarm.deleteFromEditor();
      await tester.pumpUntilFound(alarm.noAlarms);
      expect(await Clockd.alarms(), isEmpty);
    });

    testWidgets('[AL22] Alarms come back after an app restart (from '
        'mxclockd), with their settings', (tester) async {
      await start(tester);
      final t1 = atHour(safeHour(), 45);
      final t2 = atHour((safeHour() + 6) % 24, 30);
      await alarm.addAlarm(t1.hour12, t1.minute, am: t1.am,
          repeat: mondayToFriday);
      await alarm.addAlarm(t2.hour12, t2.minute, am: t2.am, label: 'Read');
      await alarm.toggle(t2.display); // off

      await app.relaunch();
      app.expectOnTab(ClockTab.alarm);
      await tester.pumpUntilFound(alarm.row(t2.display));

      final expected = [t1, t2]..sort((a, b) =>
          (a.hour24 * 60 + a.minute).compareTo(b.hour24 * 60 + b.minute));
      expect(alarm.times, expected.map((e) => e.display).toList());
      expect(alarm.alarmAt(t1.display).days, mondayToFriday);
      final read = alarm.alarmAt(t2.display);
      expect(read.label, 'Read');
      expect(read.on, isFalse);
    });
  });
}
