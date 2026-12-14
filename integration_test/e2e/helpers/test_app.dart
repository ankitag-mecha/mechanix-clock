import 'package:flutter_test/flutter_test.dart' as ft show testWidgets;
import 'package:flutter_test/flutter_test.dart' hide testWidgets;
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'clockd.dart';

// =============================================================================
// Tags (declared in dart_test.yaml). Filter with e.g.
//   --exclude-tags assumption,clean-state,slow
// =============================================================================

/// Asserts a product decision that is not confirmed yet.
/// A failure means "check the spec", not necessarily a bug.
const assumption = 'assumption';

/// Needs fresh app data (no saved alarms / clocks / custom timers).
/// Reliable only once [resetAppData] is wired up.
const cleanState = 'clean-state';

/// Waits on real time (stopwatch, timer countdown, alarm ringing).
const slow = 'slow';

/// Performance checks whose limits are tuned for a dev PC and, for some,
/// measure the test harness rather than real rendering. Excluded from default
/// runs until re-measured on the Mecha Comet (see TEST_PLAN.md, review point 8).
const perf = 'perf';

// =============================================================================
// Suite setup
// =============================================================================

final _failed = <String>[];
var _initialised = false;

/// Call first in every feature file's main(). Safe to call more than once
/// (all_test.dart runs several feature files in one process).
void initSuite() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (_initialised) return;
  _initialised = true;

  tearDownAll(() {
    // ignore: avoid_print
    print('\nFAILED TESTS (${_failed.length}):\n${_failed.join('\n')}\n');
  });
}

/// Default per-test wall-clock limit. A fully frozen window (minimised,
/// covered, screen locked) stops producing frames and a bare pump() then
/// waits for ever; this bounds that so one stall can't hang the whole run.
/// Override per test for the long ones (see the soak test).
const defaultTestTimeout = Timeout(Duration(minutes: 2));

/// Same as flutter_test's testWidgets, but records the name if the test
/// fails so the full list is printed at the end of the run, and applies a
/// default [timeout] so a stalled frame loop can't hang indefinitely.
/// Feature files import flutter_test with `hide testWidgets` to use this one.
void testWidgets(
  String name,
  WidgetTesterCallback body, {
  dynamic tags,
  bool? skip,
  Timeout? timeout,
}) {
  ft.testWidgets(name, (tester) async {
    try {
      await body(tester);
    } catch (_) {
      _failed.add(name);
      rethrow;
    }
  }, tags: tags, skip: skip, timeout: timeout ?? defaultTestTimeout);
}

/// Opt-in gate for the destructive reset below. Off unless the run passes
/// `--dart-define=E2E_ALLOW_RESET=true`, so a stray run can't wipe real data.
const allowReset = bool.fromEnvironment('E2E_ALLOW_RESET');

/// Clears all saved data so every test starts like a fresh install:
///
/// * the app's SharedPreferences: last_tab (the app reopens on the last tab
///   used), world_clocks_list, timer_presets_list, timer_paused,
///   stopwatch_state, clockd_timer_ids;
/// * every alarm and timer in mxclockd (also stops one that is ringing).
///
/// This is DESTRUCTIVE: it deletes every alarm and timer, and clears the app's
/// SharedPreferences. So it refuses to run unless [allowReset] is set, and the
/// safe way to run is fully isolated so there is no real data to lose:
///
///   XDG_DATA_HOME="$(mktemp -d)" dbus-run-session -- sh -c \
///     './mxclockd & flutter-elinux test integration_test/e2e/all_test.dart \
///        -d elinux-wayland --dart-define=E2E_ALLOW_RESET=true'
///
/// A private D-Bus session isolates mxclockd; a throwaway XDG_DATA_HOME isolates
/// SharedPreferences (shared_preferences_linux stores under
/// xdg.dataHome = $XDG_DATA_HOME, falling back to $HOME/.local/share) AND
/// mxclockd's own state file, so the person's real clocks/timers/alarms and
/// last tab are untouched.
Future<void> resetAppData() async {
  if (!allowReset) {
    throw StateError(
      'resetAppData() is disabled. It deletes every alarm and timer from '
      'mxclockd and clears app preferences — real data on this machine.\n'
      'Re-run with --dart-define=E2E_ALLOW_RESET=true, ideally inside '
      'dbus-run-session so it runs against a private bus (see test_app.dart).',
    );
  }
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await Clockd.clearAll();
}
