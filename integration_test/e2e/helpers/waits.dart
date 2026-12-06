import 'package:flutter_test/flutter_test.dart';

/// Waiting helpers for a clock app.
///
/// IMPORTANT: pumpAndSettle() never returns while a stopwatch or timer is
/// ticking (every tick schedules a new frame), so it times out. On screens
/// with a running ticker use [pumpBriefly] / [pumpFor] instead.
///
/// These rely on real time passing, which is true for integration tests on a
/// device (IntegrationTestWidgetsFlutterBinding). They would hang in plain
/// `flutter test` widget tests that use fake async.
extension Waits on WidgetTester {
  /// Lets [duration] of real time pass while rendering frames.
  Future<void> pumpFor(
    Duration duration, {
    Duration step = const Duration(milliseconds: 50),
  }) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < duration) {
      await Future<void>.delayed(step);
      await pump();
    }
  }

  /// Enough time for a tap / page transition animation to finish.
  Future<void> pumpBriefly() => pumpFor(const Duration(milliseconds: 400));

  /// Pumps until [finder] matches something, or fails after [timeout].
  Future<void> pumpUntilFound(
    Finder finder, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < timeout) {
      await pump();
      if (finder.evaluate().isNotEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw TestFailure(
        'Not found within ${timeout.inMilliseconds} ms: ${finder.describeMatch(Plurality.zero)}');
  }
}
