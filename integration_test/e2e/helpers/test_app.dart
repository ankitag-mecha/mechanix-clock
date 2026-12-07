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

/// Same as flutter_test's testWidgets, but records the name if the test
/// fails so the full list is printed at the end of the run.
/// Feature files import flutter_test with `hide testWidgets` to use this one.
void testWidgets(
  String name,
  WidgetTesterCallback body, {
  dynamic tags,
  bool? skip,
}) {
  ft.testWidgets(name, (tester) async {
    try {
      await body(tester);
    } catch (_) {
      _failed.add(name);
      rethrow;
    }
  }, tags: tags, skip: skip);
}

/// Clears all saved data so every test starts like a fresh install:
///
/// * the app's SharedPreferences: last_tab (the app reopens on the last tab
///   used), world_clocks_list, timer_presets_list, timer_paused,
///   stopwatch_state, clockd_timer_ids;
/// * every alarm and timer in mxclockd (also stops one that is ringing).
///
/// WARNING: on your own PC this deletes the alarms you set by hand.
/// If mxclockd isn't running, only the app's data is cleared.
Future<void> resetAppData() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await Clockd.clearAll();
}
