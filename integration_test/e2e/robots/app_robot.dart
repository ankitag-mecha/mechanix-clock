import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/main.dart' as app; // use the name from pubspec.yaml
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
  /// TODO: switch to `tester.pumpWidget(const RootWidget())` so state can't
  /// leak between tests via main() (same note as the calculator suite).
  Future<void> launch({bool clean = true}) async {
    if (clean) await resetAppData();
    app.main();
    await tester.pumpUntilFound(navBar); // first screen is up
    await tester.settle();
  }

  /// Restarts the app WITHOUT clearing data, to test what it restores
  /// (last tab, a running stopwatch, ...).
  ///
  /// The old app is removed first. Calling main() while it is still on screen
  /// would reuse its widgets (same root widget type), keeping every bloc's
  /// in-memory state, so nothing would really be restored from storage.
  /// Uses pump, not settle: a restored running stopwatch never settles.
  Future<void> relaunch() async {
    await tester.pumpWidget(const SizedBox.shrink()); // "close" the app
    app.main();
    await tester.pumpFor(const Duration(seconds: 1));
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
