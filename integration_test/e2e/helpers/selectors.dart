// Single source of truth for everything the tests look up on screen.
// Values marked VERIFY come from the design, not the source code: check them
// against the widgets before relying on them, then remove the marker.

/// Bottom navigation tabs. Enum order = bar index (0..3) and is used by
/// AppRobot.expectOnTab, so keep it in bar order. Source:
/// lib/features/navigation/presentation/screens/main_navigation_container.dart
enum ClockTab {
  alarm('ALARMS', 'alarm.png'),
  stopwatch('Stopwatch', 'stopwatch.png'),
  worldClock('World Clock', 'world_clock.png'),
  timer('Timer', 'timer.png');

  const ClockTab(this.title, this.iconAsset);

  /// Screen title (lib/l10n/app_en.arb), for messages only.
  final String title;

  /// PNG in assets/icons/ used for the bottom-bar button.
  final String iconAsset;
}

/// Texts the app shows today (lib/l10n/app_en.arb, core/utils/constants.dart).
/// The design frames describe a newer UI; update these when it lands.
abstract final class Texts {
  // Alarm: empty list (l10n.no_alarms)
  static const noAlarms = 'NO ALARMS';
  // World clock: empty state (l10n.no_world_clocks)
  static const noClocks = 'No world clocks added yet';
  // Stopwatch: idle display, minutes:seconds part
  static const stopwatchZero = '00:00';
  // Timer: defaultTimerPresets (1, 5, 10, 30 min), shown as mm:ss
  static const timerPresets = ['01:00', '05:00', '10:00', '30:00'];
}
