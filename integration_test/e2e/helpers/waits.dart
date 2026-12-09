import 'package:flutter/material.dart' show CircularProgressIndicator, debugPrint;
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
  /// One frame.
  ///
  /// This used to race pump() against a timeout and throw "No new frame" when
  /// the window was throttled. That was a mistake: throwing while a pump() is
  /// still in flight leaves the test binding expecting a frame, which corrupts
  /// every test after it (`!inTest` / `!_expectingFrame` assertions). So it is
  /// a plain pump() again. Keep the test window visible and the screen
  /// unlocked so frames keep coming; a fully frozen window still stalls a run,
  /// which you stop with Ctrl+C and re-run — far better than a poisoned run.
  Future<void> frame() => pump();

  /// Lets [duration] of real time pass while rendering frames.
  Future<void> pumpFor(
    Duration duration, {
    Duration step = const Duration(milliseconds: 50),
  }) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < duration) {
      await Future<void>.delayed(step);
      await frame();
    }
  }

  /// Like pumpAndSettle, but never hangs: renders until nothing is animating,
  /// or gives up quietly after [max] and carries on (returns false).
  ///
  /// pumpAndSettle has no real limit on a device: one endless animation (a
  /// loading spinner that never stops) froze a whole run for over an hour.
  /// When it gives up it prints what was on screen, to help find the cause.
  Future<bool> settle({Duration max = const Duration(seconds: 3)}) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < max) {
      await frame();
      if (!binding.hasScheduledFrame) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    debugPrint('settle(): still animating after ${max.inMilliseconds} ms; '
        'loading spinners on screen: '
        '${find.byType(CircularProgressIndicator).evaluate().length}');
    return false;
  }

  /// Enough time for a tap / page transition animation to finish.
  Future<void> pumpBriefly() => pumpFor(const Duration(milliseconds: 400));

  /// Pumps until [condition] is true, or fails after [timeout].
  /// [what] describes the condition in the failure message.
  Future<void> pumpUntil(
    bool Function() condition, {
    required String what,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < timeout) {
      await frame();
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw TestFailure('Timed out after ${timeout.inMilliseconds} ms '
        'waiting for: $what');
  }

  /// Pumps until [finder] matches something, or fails after [timeout].
  Future<void> pumpUntilFound(
    Finder finder, {
    Duration timeout = const Duration(seconds: 10),
  }) =>
      pumpUntil(
        () => finder.evaluate().isNotEmpty,
        what: finder.describeMatch(Plurality.one),
        timeout: timeout,
      );
}
