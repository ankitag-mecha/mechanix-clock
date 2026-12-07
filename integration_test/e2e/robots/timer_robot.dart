import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/features/alarm/presentation/widgets/time_picker_column.dart';
import 'package:mechanix_clock/features/timer/presentation/widgets/timer_active_item.dart';
import 'package:mechanix_clock/features/timer/presentation/widgets/timer_custom_picker.dart';
import 'package:mechanix_clock/features/timer/presentation/widgets/timer_preset_item.dart';

import '../helpers/selectors.dart';
import '../helpers/time_parse.dart';
import '../helpers/waits.dart';
import 'base_robot.dart';

/// A timer row that is counting (running) or paused.
typedef ActiveTimer = ({Duration remaining, bool running});

/// Page object for the Timer tab (lib/features/timer).
/// Open the tab first: AppRobot.openTab(ClockTab.timer).
///
/// The tab has two screens:
/// * SETUP: hh:mm:ss picker, × (reset picker), ▶ (start), preset list.
///   Shown when no timer is running or paused.
/// * PLAY: the preset list with running/paused timers on top as big
///   hh:mm:ss rows with ⏸/▶, and + in the app bar to go back to setup.
///
/// Every action waits until the app has really changed (a row appears, a
/// button swaps), so tests never guess with fixed delays.
class TimerRobot extends BaseRobot {
  TimerRobot(super.tester);

  // ===========================================================================
  // Finders
  // ===========================================================================

  Finder get setupPicker => find.byType(TimerCustomPicker);
  Finder get startButton => find.byKey(TimerKeys.start);
  Finder get resetPickerButton => find.byKey(TimerKeys.resetPicker);
  Finder get openSetupButton => find.byKey(TimerKeys.openSetup);
  Finder get pauseButton => find.byKey(TimerKeys.pause);
  Finder get resumeButton => find.byKey(TimerKeys.resume);
  Finder get runningDot => find.byKey(TimerKeys.runningDot);
  Finder get activeRows => find.byType(TimerActiveItem);

  /// The preset row for [duration] (setup or play screen).
  Finder presetRow(Duration duration) => find.byWidgetPredicate(
        (w) => w is TimerPresetItem && w.preset.duration == duration,
        description: 'timer preset row for $duration',
      );

  /// Hours, minutes, seconds wheels of the setup picker, in that order.
  Finder get _pickerColumns =>
      find.descendant(of: setupPicker, matching: find.byType(PickerColumn));

  // ===========================================================================
  // Reading the screen
  // ===========================================================================

  bool get onSetupScreen => setupPicker.evaluate().isNotEmpty;

  /// Picker value as a Duration, e.g. 00:01:00 → 1 min.
  Duration get pickerValue {
    final v = _pickerValues;
    return Duration(hours: v[0], minutes: v[1], seconds: v[2]);
  }

  /// Each wheel's current value. The screen passes its selected value back
  /// to the wheel as initialValue, so this is what the user sees.
  List<int> get _pickerValues {
    final columns = tester.widgetList<PickerColumn>(_pickerColumns).toList();
    expect(columns.length, 3, reason: 'Timer picker should have 3 wheels');
    return [for (final c in columns) c.initialValue];
  }

  /// Preset rows as shown: (time, subtitle), e.g. ('05:00', '5 mins').
  List<(String, String)> get presets => find
      .byType(TimerPresetItem)
      .evaluate()
      .map(_texts)
      .map((t) => (t[0], t[1]))
      .toList();

  /// Running and paused timers, top to bottom.
  List<ActiveTimer> get activeTimers => [
        for (final row in activeRows.evaluate())
          (
            remaining: parseClockText(_richText(row)),
            running: _hasKey(row, TimerKeys.pause),
          ),
      ];

  /// Time left on the running timer.
  Duration get runningRemaining {
    final running = activeTimers.where((t) => t.running).toList();
    expect(running.length, 1, reason: 'Expected exactly one running timer');
    return running.single.remaining;
  }

  /// Time left on the (single) paused timer.
  Duration get pausedRemaining {
    final paused = activeTimers.where((t) => !t.running).toList();
    expect(paused.length, 1, reason: 'Expected exactly one paused timer');
    return paused.single.remaining;
  }

  // ===========================================================================
  // Actions
  // ===========================================================================

  /// Turns the picker wheels to [target] (max 23:59:59), one step at a time.
  Future<void> setPicker(Duration target) async {
    final wanted = [
      target.inHours,
      target.inMinutes.remainder(60),
      target.inSeconds.remainder(60),
    ];
    const sizes = [24, 60, 60];
    await _reveal(setupPicker);
    for (var i = 0; i < 3; i++) {
      var steps = wanted[i] - _pickerValues[i];
      // The wheels loop, so go the short way round.
      if (steps > sizes[i] ~/ 2) steps -= sizes[i];
      if (steps < -sizes[i] ~/ 2) steps += sizes[i];
      for (var s = 0; s < steps.abs(); s++) {
        await _turnWheel(i, up: steps > 0);
      }
    }
    expect(pickerValue, target, reason: 'Picker should show $target');
  }

  /// One wheel step: drag by one item height (up = next value).
  Future<void> _turnWheel(int index, {required bool up}) async {
    final column = _pickerColumns.at(index);
    final widget = tester.widget<PickerColumn>(column);
    final itemHeight = (widget.selectedTextStyle?.fontSize ?? 80) + 2;
    await tester.drag(column, Offset(0, up ? -itemHeight : itemHeight));
    await tester.settle(); // let the wheel snap
  }

  /// × on the setup screen: picker back to 00:00:00.
  Future<void> resetPicker() async {
    await _reveal(resetPickerButton);
    await tapUntil(resetPickerButton, () => pickerValue == Duration.zero,
        what: 'picker to reset to 00:00:00');
  }

  /// ▶ on the setup screen: start the time on the picker.
  Future<void> startFromPicker() async {
    await _reveal(startButton);
    await tapUntil(startButton, _hasRunningTimer,
        what: 'a running timer row after start');
  }

  /// Taps ▶ without waiting for a timer (for the disabled button at 0).
  Future<void> tapStartButton() async {
    await _reveal(startButton);
    await tester.tap(startButton);
    await tester.pumpBriefly();
  }

  /// Taps a preset's time (setup screen): loads it into the picker.
  Future<void> selectPreset(Duration duration) async {
    final label = find.descendant(
        of: presetRow(duration), matching: find.byType(Text)).first;
    await _reveal(label);
    await tapUntil(label, () => pickerValue == duration,
        what: 'picker to show $duration');
  }

  /// A preset's ▶ button (setup or play screen). Done when that preset has
  /// become a running timer row (its preset row is replaced).
  Future<void> playPreset(Duration duration) async {
    final row = presetRow(duration);
    final id = tester.widget<TimerPresetItem>(row).preset.id;
    final play = find.byKey(TimerKeys.presetPlay(id));
    await _reveal(play);
    await tapUntil(
      play,
      () => row.evaluate().isEmpty && _hasRunningTimer(),
      what: 'preset $duration to start',
    );
  }

  /// ⏸ on the running timer.
  Future<void> pause() => tapUntil(pauseButton, () => !_hasRunningTimer(),
      what: 'timer to pause (no running timer left)');

  /// ▶ on the (single) paused timer.
  Future<void> resume() => tapUntil(resumeButton, _hasRunningTimer,
      what: 'timer to resume');

  /// + in the app bar (play screen): back to the setup screen.
  Future<void> openSetup() => tapUntil(openSetupButton, () => onSetupScreen,
      what: 'setup screen to open');

  /// Swipe a preset left and tap its delete button.
  Future<void> deletePreset(Duration duration) async {
    final row = presetRow(duration);
    final id = tester.widget<TimerPresetItem>(row).preset.id;
    await _reveal(row);
    await swipeLeft(row);
    await tapUntil(find.byKey(TimerKeys.presetDelete(id)),
        () => row.evaluate().isEmpty,
        what: 'preset $duration to be deleted');
  }

  /// Waits until no timer is counting and the setup screen is back, i.e.
  /// the timer reached 0 (mxclockd rings it).
  Future<void> waitUntilFinished({required Duration timeout}) =>
      tester.pumpUntil(
        () => onSetupScreen && activeRows.evaluate().isEmpty,
        what: 'timer to finish and the setup screen to return',
        timeout: timeout,
      );

  /// Lets real time pass while the countdown keeps updating.
  Future<void> wait(Duration duration) => tester.pumpFor(duration);

  // ===========================================================================
  // Assertions
  // ===========================================================================

  /// Setup screen, nothing counting.
  void expectSetupScreen() {
    expect(setupPicker, findsOneWidget, reason: 'Setup picker');
    expect(startButton, findsOneWidget, reason: 'Start button');
    expect(activeRows, findsNothing, reason: 'No running/paused timers');
    expect(runningDot, findsNothing, reason: 'No running dot');
  }

  /// Play screen with one running timer and the running dot on the tab.
  void expectRunning() {
    expect(setupPicker, findsNothing, reason: 'Play screen, not setup');
    expect(pauseButton, findsOneWidget, reason: 'Pause button');
    expect(openSetupButton, findsOneWidget, reason: '+ in the app bar');
    expect(runningDot, findsOneWidget, reason: 'Running dot on the tab');
  }

  /// Play screen with one paused timer and no running dot.
  void expectPaused() {
    expect(resumeButton, findsOneWidget, reason: 'Resume button');
    expect(pauseButton, findsNothing, reason: 'No pause button');
    expect(runningDot, findsNothing, reason: 'No running dot when paused');
  }

  // ===========================================================================
  // Internals
  // ===========================================================================

  bool _hasRunningTimer() => pauseButton.evaluate().isNotEmpty;

  /// Scrolls [finder] into view: the setup screen is taller than the window,
  /// so lower presets start off screen and a tap there would miss.
  Future<void> _reveal(Finder finder) async {
    expect(finder, findsOneWidget, reason: 'Nothing to scroll to');
    await tester.ensureVisible(finder);
    await tester.settle();
  }

  static List<String> _texts(Element root) {
    final texts = <String>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && w.data != null) texts.add(w.data!);
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    return texts;
  }

  /// The hh:mm:ss RichText of an active timer row.
  static String _richText(Element root) {
    String? found;
    void visit(Element e) {
      final w = e.widget;
      if (found == null && w is RichText) {
        final text = w.text.toPlainText();
        if (RegExp(r'^\d{2}:\d{2}:\d{2}$').hasMatch(text)) found = text;
      }
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    expect(found, isNotNull, reason: 'Active timer row has no hh:mm:ss text');
    return found!;
  }

  static bool _hasKey(Element root, Key key) {
    var hit = false;
    void visit(Element e) {
      if (e.widget.key == key) hit = true;
      if (!hit) e.visitChildren(visit);
    }

    root.visitChildren(visit);
    return hit;
  }
}
