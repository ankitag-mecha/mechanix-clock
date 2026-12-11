import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/features/alarm/presentation/widgets/time_picker_column.dart';

import '../helpers/waits.dart';

/// Shared actions and checks for every screen robot.
/// Tests describe behaviour; finders, taps and pumps live in robots.
abstract class BaseRobot {
  BaseRobot(this.tester);

  final WidgetTester tester;

  // ===========================================================================
  // Actions
  // ===========================================================================

  /// Tap and wait for animations to finish (at most a few seconds).
  Future<void> tapAndSettle(Finder finder) async {
    _expectOne(finder);
    await tester.tap(finder);
    await tester.settle();
  }

  /// Tap and render briefly. Safe on screens with a running ticker.
  Future<void> tapAndPump(Finder finder) async {
    _expectOne(finder);
    await tester.tap(finder);
    await tester.pumpBriefly();
  }

  /// Tap, then render until [done] is true (e.g. the next button appeared).
  /// Waits only as long as the app needs, and is safe with a running ticker.
  Future<void> tapUntil(
    Finder finder,
    bool Function() done, {
    required String what,
  }) async {
    _expectOne(finder);
    await tester.tap(finder);
    await tester.pumpUntil(done, what: what);
  }

  /// Turns a wheel (the app's PickerColumn, used by the alarm and timer
  /// pickers) to [target], the short way round, one item per drag. One item
  /// at a time is slower but never flings past the target.
  Future<void> turnWheelTo(Finder wheel, int target) async {
    PickerColumn read() => tester.widget<PickerColumn>(wheel);
    final first = read().isHour ? 1 : 0; // hour wheels show 1..12
    final count = read().itemCount;
    final itemHeight = (read().selectedTextStyle?.fontSize ?? 80) + 2;

    var steps = (target - first) - (read().initialValue - first);
    if (steps > count ~/ 2) steps -= count;
    if (steps < -count ~/ 2) steps += count;
    for (var i = 0; i < steps.abs(); i++) {
      await tester.drag(wheel, Offset(0, steps > 0 ? -itemHeight : itemHeight));
      await tester.settle(); // let the wheel snap
    }
    expect(read().initialValue, target, reason: 'Wheel should show $target');
  }

  /// Swipe a list row left to reveal its delete action
  /// (alarm list C04-S1, world clock W04).
  Future<void> swipeLeft(Finder row) async {
    _expectOne(row);
    await tester.drag(row, const Offset(-300, 0));
    await tester.settle();
  }

  // ===========================================================================
  // Assertions
  // ===========================================================================

  /// Catches layout overflow / build errors, but ignores one known-benign
  /// flutter-elinux glitch: the embedder sometimes reports a Num Lock key in
  /// RawKeyboard that HardwareKeyboard doesn't have, tripping a framework
  /// assertion. It has nothing to do with the app, and it depends on the host
  /// keyboard's Num Lock state, so treat it as noise and fail on anything else.
  void expectNoFrameworkErrors() {
    final error = tester.takeException();
    if (error == null) return;
    final text = error.toString();
    final keyboardSyncGlitch = text.contains('physicalKeysPressed') ||
        (text.contains('RawKeyboard') && text.contains('HardwareKeyboard'));
    expect(keyboardSyncGlitch, isTrue,
        reason: 'Framework threw (overflow / build error): $error');
  }

  void _expectOne(Finder finder) => expect(finder, findsOneWidget,
      reason: 'Expected exactly one match to interact with');
}
