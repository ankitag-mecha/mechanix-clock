import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/core/services/clockd_client.dart';
import 'package:mechanix_clock/main.dart' show buildApp;
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:widgets/widgets.dart' show MechanixNavigationBar;

import '../helpers/finders.dart';
import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../helpers/waits.dart';
import 'base_robot.dart';

/// App-level robot: launching and moving between tabs.
/// Feature robots (StopwatchRobot, TimerRobot, ...) handle each screen.
class AppRobot extends BaseRobot {
  AppRobot(super.tester);

  /// The D-Bus client the current app instance is using. Owned by the test,
  /// so it can be disposed — the app's own main() never disposes it, which
  /// across ~90 tests piles up connections and stale AlarmsChanged handlers.
  ClockdClient? _clockd;

  // Timezone data only needs loading once per process.
  static bool _tzReady = false;

  // ===========================================================================
  // Finders
  // ===========================================================================

  /// The bottom bar (MechanixNavigationBar from the shared widgets package).
  Finder get navBar => find.byType(MechanixNavigationBar);

  /// Bottom-bar button for [tab]: its PNG icon, searched only inside the bar
  /// so the same image elsewhere on a page can't match.
  /// Better long-term: a ValueKey on each tab (see TEST_PLAN.md, testability).
  Finder tabButton(ClockTab tab) =>
      find.descendant(of: navBar, matching: findAsset(tab.iconAsset));

  // ===========================================================================
  // Actions
  // ===========================================================================

  /// Boots the app from fresh data ([clean] = false: keep the data, e.g.
  /// when a test cleared it already and only wants to time the launch).
  Future<void> launch({bool clean = true}) async {
    if (clean) await resetAppData();
    await _pumpApp();
    await tester.pumpUntilFound(navBar); // first screen is up
    await tester.settle();
  }

  /// Restarts the app WITHOUT clearing data, to test what it restores
  /// (last tab, a running stopwatch, ...).
  ///
  /// The old app is removed and its client disposed first. Keeping the old
  /// widget tree would reuse its blocs' in-memory state, so nothing would
  /// really be restored from storage.
  /// Uses pump, not settle: a restored running stopwatch never settles.
  Future<void> relaunch() async {
    await tester.pumpWidget(const SizedBox.shrink()); // "close" the app
    await _disposeClient();
    await _pumpApp();
    await tester.pumpFor(const Duration(seconds: 1));
  }

  /// Builds the app in-test over a single test-owned ClockdClient that is
  /// disposed at the end of the test (addTearDown) and before any relaunch.
  ///
  /// The widget tree, repositories, services and timezone-local setup all come
  /// from [buildApp] in lib/main.dart — the SAME factory main() uses — so the
  /// test can never drift from what ships. The only thing done here and not in
  /// buildApp is owning the client's lifecycle and the once-per-process
  /// timezone-data load (main() does that load itself at startup).
  Future<void> _pumpApp() async {
    await _disposeClient(); // never run two clients at once

    if (!_tzReady) {
      tz_data.initializeTimeZones();
      _tzReady = true;
    }

    final clockd = ClockdClient()..start();
    _clockd = clockd;
    addTearDown(_disposeClient); // dispose even if the test throws

    await tester.pumpWidget(buildApp(clockd));
  }

  Future<void> _disposeClient() async {
    final client = _clockd;
    _clockd = null;
    if (client != null) await client.dispose();
  }

  /// Opens [tab]. Uses pump, not settle: a running stopwatch / timer on any
  /// tab would make pumpAndSettle time out.
  Future<void> openTab(ClockTab tab) => tapAndPump(tabButton(tab));

  // ===========================================================================
  // Assertions
  // ===========================================================================

  /// Index the bar currently shows as selected.
  int get selectedTabIndex =>
      tester.widget<MechanixNavigationBar>(navBar).selectedIndex;

  /// Checks the bar's selected tab rather than a screen title: the app passes
  /// its own _currentIndex to MechanixNavigationBar.selectedIndex, so this
  /// is the app's real state and doesn't depend on wording or translations.
  void expectOnTab(ClockTab tab) => expect(selectedTabIndex, tab.index,
      reason: '${tab.name} tab (index ${tab.index}) should be selected, '
          'but index $selectedTabIndex is');

  /// All four tab icons are present in the bar; reports every missing one.
  void expectTabBarVisible() {
    expect(navBar, findsOneWidget, reason: 'Bottom navigation bar not found');
    final missing = [
      for (final tab in ClockTab.values)
        if (tabButton(tab).evaluate().length != 1) tab.iconAsset,
    ];
    expect(missing, isEmpty, reason: 'Missing tab icons: $missing');
  }
}
