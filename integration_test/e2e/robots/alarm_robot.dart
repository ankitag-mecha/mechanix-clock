import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/features/alarm/presentation/screens/edit_alarm_screen.dart';
import 'package:mechanix_clock/features/alarm/presentation/screens/repeat_selection_screen.dart';
import 'package:mechanix_clock/features/alarm/presentation/screens/snooze_duration_screen.dart';
import 'package:mechanix_clock/features/alarm/presentation/screens/sound_selection_screen.dart';
import 'package:mechanix_clock/features/alarm/presentation/widgets/am_pm_switch.dart';
import 'package:mechanix_clock/features/alarm/presentation/widgets/day_bubble.dart';
import 'package:mechanix_clock/features/alarm/presentation/widgets/time_picker.dart';
import 'package:mechanix_clock/features/alarm/presentation/widgets/time_picker_column.dart';
import 'package:widgets/widgets.dart' show MechanixIconButton, MechanixSwipableListTile, MechanixSwitch;

import '../helpers/selectors.dart';
import '../helpers/waits.dart';
import 'base_robot.dart';

/// One alarm row as shown in the list.
/// [days]: repeat days, 0 = Sunday … 6 = Saturday; [] = Once.
typedef AlarmRow = ({
  String id,
  String time,
  String label,
  List<int> days,
  bool on,
});

/// Page object for the Alarm tab (lib/features/alarm).
///
/// * LIST: rows sorted by time of day; tap a row to edit, its switch turns
///   it on/off, swipe left + confirm to delete; + adds an alarm.
/// * EDITOR: hour/minute wheels + AM/PM, Label, Repeat, Sound, Snooze,
///   Snooze duration; ✓ saves (greyed out until something changed).
/// * SUB-SCREENS: label sheet, Repeat, Sound and Snooze duration pages.
class AlarmRobot extends BaseRobot {
  AlarmRobot(super.tester);

  // ===========================================================================
  // Finders
  // ===========================================================================

  Finder get addButton => find.byKey(AlarmKeys.add);
  Finder get editor => find.byType(EditAlarmScreen);
  Finder get saveButton => find.byKey(AlarmKeys.save);
  Finder get noAlarms => find.text(Texts.noAlarms);

  /// One per alarm on screen.
  Finder get rows => find.descendant(
      of: find.byKey(AlarmKeys.list),
      matching: find.byType(MechanixSwipableListTile));

  /// The row showing [time], e.g. "07:10 AM".
  Finder row(String time) => find.ancestor(
      of: find.text(time), matching: find.byType(MechanixSwipableListTile));

  Finder _wheel(int index) => find
      .descendant(
          of: find.byType(CustomTimePicker),
          matching: find.byType(PickerColumn))
      .at(index);

  /// A snackbar / message containing [text].
  Finder message(String text) => find.textContaining(text);

  // ===========================================================================
  // Reading: list
  // ===========================================================================

  bool get editorOpen => editor.evaluate().isNotEmpty;

  List<AlarmRow> get alarms => [for (final e in rows.evaluate()) _readRow(e)];

  /// Times in list order, e.g. ['06:30 AM', '09:00 PM'].
  List<String> get times => alarms.map((a) => a.time).toList();

  AlarmRow alarmAt(String time) {
    final found = alarms.where((a) => a.time == time).toList();
    expect(found.length, 1, reason: 'Expected one alarm at $time: $times');
    return found.single;
  }

  static final _timePattern = RegExp(r'^\d{2}:\d{2} (AM|PM)$');

  AlarmRow _readRow(Element row) {
    // The row's alarm id is the ValueKey on its parent _AlarmItem.
    String? id;
    row.visitAncestorElements((a) {
      final key = a.widget.key;
      if (key is ValueKey<String>) {
        id = key.value;
        return false;
      }
      return true;
    });
    final texts = <String>[];
    var label = '';
    final bubbles = <bool>[];
    bool? on;
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && w.data != null) {
        texts.add(w.data!);
        if (w.key == AlarmKeys.rowLabel(id ?? '')) label = w.data!;
      }
      if (w is DayBubble) bubbles.add(w.isSelected);
      if (w is MechanixSwitch) on = w.value;
      e.visitChildren(visit);
    }

    row.visitChildren(visit);
    final time = texts.firstWhere(_timePattern.hasMatch,
        orElse: () => fail('Alarm row shows no time: $texts'));
    final days = texts.contains('Once')
        ? <int>[]
        : texts.contains('Daily')
            ? [0, 1, 2, 3, 4, 5, 6]
            : [
                for (var i = 0; i < bubbles.length; i++)
                  if (bubbles[i]) i,
              ];
    return (id: id ?? '', time: time, label: label, days: days, on: on!);
  }

  // ===========================================================================
  // Reading: editor
  // ===========================================================================

  /// Editor time as shown, e.g. "07:10 AM".
  String get editorTime {
    final hour = tester.widget<PickerColumn>(_wheel(0)).initialValue;
    final minute = tester.widget<PickerColumn>(_wheel(1)).initialValue;
    final am = tester.widget<AmPmSwitch>(find.byType(AmPmSwitch)).isAm;
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')} ${am ? 'AM' : 'PM'}';
  }

  /// Texts shown in an editor row (its label plus what it is set to).
  List<String> rowTexts(Key rowKey) => [
        for (final e in find
            .descendant(of: find.byKey(rowKey), matching: find.byType(Text))
            .evaluate())
          (e.widget as Text).data ?? '',
      ];

  /// Whether ✓ (save) can be tapped.
  bool get canSave =>
      tester.widget<MechanixIconButton>(saveButton).onPressed != null;

  // ===========================================================================
  // Actions: list
  // ===========================================================================

  /// + : opens the editor for a new alarm.
  Future<void> openNew() async {
    await tapUntil(addButton, () => editorOpen, what: 'editor to open');
    await tester.settle();
  }

  /// Taps the row showing [time]: opens its editor.
  Future<void> open(String time) async {
    await tapUntil(find.text(time), () => editorOpen,
        what: 'editor for $time to open');
    await tester.settle();
  }

  /// Taps the on/off switch of the alarm at [time]; waits until it flips
  /// (or a message says why it can't).
  Future<void> toggle(String time) async {
    final before = alarmAt(time).on;
    await tester.tap(find.descendant(
        of: row(time), matching: find.byType(MechanixSwitch)));
    await tester.pumpUntil(
      () =>
          alarmAt(time).on != before ||
          message(Texts.alarmAlreadyExists).evaluate().isNotEmpty,
      what: 'alarm $time to switch ${before ? 'off' : 'on'}',
    );
    await tester.settle();
  }

  /// Taps the switch of the alarm with [id] (when two alarms share a time),
  /// then lets any message show.
  Future<void> tapSwitchOf(String id) async {
    await tester.tap(find.descendant(
        of: find.byKey(ValueKey(id)), matching: find.byType(MechanixSwitch)));
    await tester.pumpFor(const Duration(milliseconds: 600));
  }

  /// Swipe left on [time], tap delete, then Delete (or Cancel) in the sheet.
  Future<void> deleteFromList(String time, {bool confirm = true}) async {
    final id = alarmAt(time).id;
    await swipeLeft(row(time));
    await tapUntil(find.byKey(AlarmKeys.listDelete(id)),
        () => find.text(Texts.deleteAlarmQuestion).evaluate().isNotEmpty,
        what: '"Delete alarm?" to show');
    await tester.settle();
    if (confirm) {
      await tapUntil(find.byKey(AlarmKeys.confirmDelete),
          () => row(time).evaluate().isEmpty,
          what: 'alarm $time to be deleted');
    } else {
      await tapUntil(find.byKey(AlarmKeys.cancelDelete),
          () => find.text(Texts.deleteAlarmQuestion).evaluate().isEmpty,
          what: 'delete sheet to close');
    }
    await tester.settle();
  }

  // ===========================================================================
  // Actions: editor
  // ===========================================================================

  /// Sets the editor time: [hour] 1–12, [minute] 0–59, AM or PM.
  Future<void> setTime(int hour, int minute, {required bool am}) async {
    await tester.ensureVisible(find.byType(CustomTimePicker));
    await tester.settle();
    await turnWheelTo(_wheel(0), hour);
    await turnWheelTo(_wheel(1), minute);
    await _tapIn(find.byKey(am ? AlarmKeys.am : AlarmKeys.pm));
    final expected = '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')} ${am ? 'AM' : 'PM'}';
    expect(editorTime, expected, reason: 'Editor should show $expected');
  }

  /// Label row → type [text] → Save in the sheet.
  Future<void> setLabel(String text) async {
    await openLabelSheet();
    await typeLabel(text);
    await tapUntil(find.byKey(AlarmKeys.labelSave),
        () => find.byKey(AlarmKeys.labelField).evaluate().isEmpty,
        what: 'label sheet to close');
    await tester.settle();
  }

  Future<void> openLabelSheet() async {
    await _tapIn(find.byKey(AlarmKeys.labelRow));
    await tester.pumpUntilFound(find.byKey(AlarmKeys.labelField));
    await tester.settle();
  }

  Future<void> typeLabel(String text) async {
    await tester.enterText(
        find.descendant(
            of: find.byKey(AlarmKeys.labelField),
            matching: find.byType(EditableText)),
        text);
    await tester.settle();
  }

  /// Repeat row → pick Once ([]), Daily (all 7) or the given days → Done.
  /// Days: 0 = Sunday … 6 = Saturday.
  Future<void> setRepeat(List<int> days) async {
    final wanted = {...days};
    await _tapIn(find.byKey(AlarmKeys.repeatRow));
    await tester.pumpUntilFound(find.byType(RepeatSelectionScreen));
    await tester.settle();

    if (wanted.isEmpty) {
      await tester.tap(find.byKey(AlarmKeys.repeatOnce));
    } else if (wanted.length == 7) {
      await tester.tap(find.byKey(AlarmKeys.repeatDaily));
    } else {
      // "Custom" shows the days it keeps; then tap each one that differs.
      await tester.tap(find.byKey(AlarmKeys.repeatCustom));
      await tester.settle();
      for (var day = 0; day < 7; day++) {
        final bubble = find.byKey(AlarmKeys.repeatDay(day));
        if (tester.widget<DayBubble>(bubble).isSelected !=
            wanted.contains(day)) {
          await tester.tap(bubble);
          await tester.settle();
        }
      }
    }
    await tester.settle();
    await tapUntil(find.byKey(AlarmKeys.repeatDone),
        () => find.byType(RepeatSelectionScreen).evaluate().isEmpty,
        what: 'repeat page to close');
    await tester.settle();
  }

  /// Sound row → pick [soundId] → Done.
  Future<void> setSound(String soundId) async {
    await _tapIn(find.byKey(AlarmKeys.soundRow));
    await tester.pumpUntilFound(find.byType(SoundSelectionScreen));
    await tester.settle();
    await _tapIn(find.byKey(AlarmKeys.sound(soundId)));
    await tapUntil(find.byKey(AlarmKeys.soundDone),
        () => find.byType(SoundSelectionScreen).evaluate().isEmpty,
        what: 'sound page to close');
    await tester.settle();
  }

  /// Snooze duration row → pick [minutes] → Done.
  Future<void> setSnoozeMinutes(int minutes) async {
    await _tapIn(find.byKey(AlarmKeys.snoozeDurationRow));
    await tester.pumpUntilFound(find.byType(SnoozeDurationScreen));
    await tester.settle();
    await _tapIn(find.byKey(AlarmKeys.snoozeMinutes(minutes)));
    await tapUntil(find.byKey(AlarmKeys.snoozeDone),
        () => find.byType(SnoozeDurationScreen).evaluate().isEmpty,
        what: 'snooze duration page to close');
    await tester.settle();
  }

  /// Taps the Snooze switch.
  Future<void> toggleSnooze() => _tapIn(find.descendant(
          of: find.byKey(AlarmKeys.snoozeRow),
          matching: find.byType(MechanixSwitch)));

  /// ✓ : saves and closes the editor. Returns the "Alarm set for …" message
  /// shown on the list (waits for it to go, so it can't cover later taps).
  Future<String> save() async {
    await tapUntil(saveButton, () => !editorOpen,
        what: 'editor to close after save');
    final shown = message(Texts.alarmSetForPrefix);
    await tester.pumpUntilFound(shown);
    final text = (tester.widget<Text>(shown.first)).data ?? '';
    await tester.pumpUntil(() => shown.evaluate().isEmpty,
        what: 'save message to go', timeout: const Duration(seconds: 6));
    await tester.settle();
    return text;
  }

  /// ✓ when saving should be refused: taps and lets the message show.
  Future<void> trySave() async {
    await tester.tap(saveButton);
    await tester.pumpFor(const Duration(milliseconds: 600));
  }

  /// Back arrow in the editor, without saving.
  Future<void> back() async {
    await tapUntil(
        find.descendant(
            of: editor, matching: find.byIcon(Icons.arrow_back_ios_new)),
        () => !editorOpen,
        what: 'editor to close');
    await tester.settle();
  }

  /// Delete in the editor, then Delete in the sheet.
  Future<void> deleteFromEditor() async {
    await tapUntil(find.byKey(AlarmKeys.delete),
        () => find.text(Texts.deleteAlarmQuestion).evaluate().isNotEmpty,
        what: '"Delete alarm?" to show');
    await tester.settle();
    await tapUntil(find.byKey(AlarmKeys.confirmDelete), () => !editorOpen,
        what: 'editor to close after delete');
    await tester.settle();
  }

  /// Opens a new alarm, sets it up and saves it. Returns the save message.
  Future<String> addAlarm(
    int hour,
    int minute, {
    required bool am,
    List<int>? repeat,
    String? label,
  }) async {
    await openNew();
    await setTime(hour, minute, am: am);
    if (repeat != null) await setRepeat(repeat);
    if (label != null) await setLabel(label);
    return save();
  }

  /// Scrolls [target] into view (the editor is taller than the window),
  /// then taps it.
  Future<void> _tapIn(Finder target) async {
    expect(target, findsOneWidget, reason: 'Nothing to tap');
    await tester.ensureVisible(target);
    await tester.settle();
    await tester.tap(target);
    await tester.settle();
  }

  // ===========================================================================
  // Assertions
  // ===========================================================================

  void expectEmpty() {
    expect(noAlarms, findsOneWidget, reason: '"NO ALARMS" should show');
    expect(rows, findsNothing);
  }
}
