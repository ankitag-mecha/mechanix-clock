import 'package:flutter_test/flutter_test.dart';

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

  /// Catches layout overflow / build errors.
  void expectNoFrameworkErrors() => expect(tester.takeException(), isNull,
      reason: 'Framework threw (overflow / build error)');

  void _expectOne(Finder finder) => expect(finder, findsOneWidget,
      reason: 'Expected exactly one match to interact with');
}
