import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/features/stopwatch/presentation/widgets/lap_list_item.dart';

import '../helpers/selectors.dart';
import '../helpers/time_parse.dart';
import '../helpers/waits.dart';
import 'base_robot.dart';

/// One lap row as shown on screen.
typedef LapRow = ({String label, Duration split, Duration total});

/// Page object for the Stopwatch tab (lib/features/stopwatch).
/// Open the tab first: AppRobot.openTab(ClockTab.stopwatch).
///
/// Every action waits until the app has really changed state (the next
/// button appears, a new lap row shows), so tests never guess with delays.
class StopwatchRobot extends BaseRobot {
  StopwatchRobot(super.tester);

  // ===========================================================================
  // Finders
  // ===========================================================================

  Finder get startButton => find.byKey(StopwatchKeys.start);
  Finder get pauseButton => find.byKey(StopwatchKeys.pause);
  Finder get lapButton => find.byKey(StopwatchKeys.lap);
  Finder get resetButton => find.byKey(StopwatchKeys.reset);
  Finder get runningDot => find.byKey(StopwatchKeys.runningDot);
  Finder get lapRows => find.byType(LapListItem);

  static final _displayPattern = RegExp(r'^\d{2}:\d{2}:\d{2}\.\d{2}$');

  /// The big time display: a RichText reading hh:mm:ss.cc that is not part
  /// of a lap row (a lap over 1 hour uses the same format).
  Finder get display => find.byElementPredicate(
        (e) =>
            e.widget is RichText &&
            _displayPattern
                .hasMatch((e.widget as RichText).text.toPlainText()) &&
            e.findAncestorWidgetOfExactType<LapListItem>() == null,
        description: 'stopwatch display (hh:mm:ss.cc)',
      );

  // ===========================================================================
  // Reading the screen
  // ===========================================================================

  /// Display text, e.g. "00:00:42.18".
  String get displayText {
    expect(display, findsOneWidget, reason: 'Stopwatch display not found');
    return tester.widget<RichText>(display).text.toPlainText();
  }

  /// Display value as a Duration.
  Duration get elapsed => parseClockText(displayText);

  bool get isRunning => pauseButton.evaluate().isNotEmpty;

  /// Lap rows on screen, LATEST FIRST (the list is reversed: the latest lap
  /// is index 0 and sits at the bottom, next to the display).
  List<LapRow> get laps => [
        for (final row in lapRows.evaluate()) _readRow(row),
      ];

  /// Number of the latest lap (0 if none). Reads the label, so it works even
  /// when older rows have scrolled away.
  int get latestLapNumber {
    final rows = laps;
    if (rows.isEmpty) return 0;
    return int.parse(rows.first.label.replaceAll(RegExp(r'\D'), ''));
  }

  /// A LapListItem shows three texts: "LAP 01", "+ 00:01.23", "00:05.67".
  LapRow _readRow(Element row) {
    final texts = <String>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && w.data != null) texts.add(w.data!);
      e.visitChildren(visit);
    }

    row.visitChildren(visit);
    expect(texts.length, 3, reason: 'Unexpected lap row texts: $texts');
    return (
      label: texts[0],
      split: parseClockText(texts[1].replaceFirst('+', '')),
      total: parseClockText(texts[2]),
    );
  }

  // ===========================================================================
  // Actions
  // ===========================================================================

  Future<void> start() => tapUntil(startButton, () => isRunning,
      what: 'stopwatch to start (pause button shown)');

  Future<void> pause() => tapUntil(
      pauseButton, () => resetButton.evaluate().isNotEmpty,
      what: 'stopwatch to pause (reset button shown)');

  Future<void> reset() => tapUntil(
      resetButton, () => resetButton.evaluate().isEmpty,
      what: 'stopwatch to reset (reset button gone)');

  Future<void> lap() async {
    final before = latestLapNumber;
    await tapUntil(lapButton, () => latestLapNumber == before + 1,
        what: '${Texts.lapLabel(before + 1)} to appear');
  }

  /// Taps the lap button without waiting for a new lap (for the disabled
  /// button before start).
  Future<void> tapLapButton() async {
    await tester.tap(lapButton);
    await tester.pumpBriefly();
  }

  /// Space key: the app's shortcut to start / pause on this tab.
  Future<void> pressSpace() async {
    final wasRunning = isRunning;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpUntil(() => isRunning != wasRunning,
        what: 'Space to ${wasRunning ? 'pause' : 'start'} the stopwatch');
  }

  /// Lets real time pass while the display keeps updating.
  Future<void> wait(Duration duration) => tester.pumpFor(duration);

  // ===========================================================================
  // Assertions
  // ===========================================================================

  /// Fresh stopwatch: 00:00:00.00, start + (disabled) lap, nothing else.
  void expectIdle() {
    expect(displayText, Texts.stopwatchIdle);
    expect(startButton, findsOneWidget, reason: 'Start button');
    expect(lapButton, findsOneWidget, reason: 'Lap button (disabled)');
    expect(pauseButton, findsNothing, reason: 'No pause button when idle');
    expect(resetButton, findsNothing, reason: 'No reset button when idle');
    expect(lapRows, findsNothing, reason: 'No laps when idle');
    expect(runningDot, findsNothing, reason: 'No running dot when idle');
  }

  /// Running: lap + pause, running dot on the Stopwatch tab.
  void expectRunning() {
    expect(pauseButton, findsOneWidget, reason: 'Pause button');
    expect(lapButton, findsOneWidget, reason: 'Lap button');
    expect(startButton, findsNothing, reason: 'No start button while running');
    expect(resetButton, findsNothing, reason: 'No reset button while running');
    expect(runningDot, findsOneWidget, reason: 'Running dot on the tab');
  }

  /// Paused: reset + start, no running dot.
  void expectPaused() {
    expect(resetButton, findsOneWidget, reason: 'Reset button');
    expect(startButton, findsOneWidget, reason: 'Start (resume) button');
    expect(pauseButton, findsNothing, reason: 'No pause button when paused');
    expect(lapButton, findsNothing, reason: 'No lap button when paused');
    expect(runningDot, findsNothing, reason: 'No running dot when paused');
  }

  void expectLapCount(int count) =>
      expect(lapRows, findsNWidgets(count), reason: 'Lap rows on screen');

  /// Labels on screen, latest first, e.g. ['LAP 02', 'LAP 01'].
  void expectLapLabels(List<String> labels) =>
      expect(laps.map((l) => l.label).toList(), labels);
}
