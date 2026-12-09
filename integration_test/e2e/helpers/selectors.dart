// Single source of truth for everything the tests look up on screen.
// Values marked VERIFY come from the design, not the source code: check them
// against the widgets before relying on them, then remove the marker.

import 'package:flutter/foundation.dart';

/// Bottom navigation tabs. Enum order = bar index (0..3) and is used by
/// AppRobot.expectOnTab, so keep it in bar order. Source:
/// lib/features/navigation/presentation/screens/main_navigation_container.dart
enum ClockTab {
  alarm('ALARMS', 'alarm.png'),
  stopwatch('Stopwatch', 'stopwatch.png'),
  worldClock('WORLD CLOCK', 'world_clock.png'),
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
  // Alarm: snackbars and messages (l10n)
  static const alarmSetForPrefix = 'Alarm set for'; // "... from now"
  static const alarmAlreadyExists = 'An alarm already exists for this time';
  static const alarmLabelTooLong = 'Label can be at most 40 characters';
  static const deleteAlarmQuestion = 'Delete alarm?';
  static const enterLabel = 'Enter label';
  // World clock: empty state (l10n.no_world_clocks, tap_to_add_cities)
  static const noClocks = 'No world clocks added yet';
  static const tapToAddCities = 'Tap + to add cities around the world.';
  // World clock: add-city search with no match (l10n.no_cities_found)
  static const noCitiesFound = 'No cities found';
  // Stopwatch: idle display (always hh:mm:ss.cc) and part of it
  static const stopwatchIdle = '00:00:00.00';
  static const stopwatchZero = '00:00';
  // Stopwatch lap label (l10n.lap_padded): LAP 01, LAP 02, ...
  static String lapLabel(int n) => 'LAP ${n.toString().padLeft(2, '0')}';
  // Timer: defaultTimerPresets (1, 5, 10, 30 min), shown as mm:ss,
  // with a subtitle built from l10n min_abbr / minutes_abbr / sec_abbr ...
  static const timerPresets = ['01:00', '05:00', '10:00', '30:00'];
  static const timerPresetSubtitles = ['1 min', '5 mins', '10 mins', '30 mins'];
}

/// Keys already in the app (stopwatch_screen.dart, main_navigation_container.dart).
abstract final class StopwatchKeys {
  static const start = Key('stopwatch_start_button');
  static const pause = Key('stopwatch_stop_button'); // pause icon
  static const lap = Key('stopwatch_lap_button'); // disabled before start
  static const reset = Key('stopwatch_reset_button'); // only while paused
  static const runningDot = Key('stopwatch_running_dot'); // on the tab bar
}

/// Keys already in the app (timer_screen.dart and its widgets).
abstract final class TimerKeys {
  static const start = Key('timer_start_button'); // setup screen, play icon
  static const resetPicker = Key('timer_left_button'); // setup screen, ×
  static const openSetup = Key('timer_goto_setting_button'); // + in app bar
  static const pause = Key('timer_active_pause_button');
  static const resume = Key('timer_active_resume_button');
  static const runningDot = Key('timer_running_dot'); // on the tab bar
  static Key presetPlay(String id) => Key('timer_preset_play_button_$id');
  static Key presetDelete(String id) => Key('timer_preset_delete_button_$id');
}

/// Keys already in the app (world_clock_screen.dart, add_city_sheet.dart,
/// world_clock_item.dart).
abstract final class WorldClockKeys {
  static const addCity = Key('world_clock_add_city_button'); // + button
  static const search = Key('add_city_search_field');
  static Key cityTile(String city) =>
      Key('add_city_tile_${city.replaceAll(' ', '_')}');
  static Key delete(String clockId) => Key('delete_clock_$clockId');
}

/// Keys already in the app (alarm list, editor and its sub-screens).
abstract final class AlarmKeys {
  // List
  static const add = Key('add_alarm_button');
  static const list = Key('alarm_item_tap');
  static Key listDelete(String id) => Key('alarm_list_delete_button_$id');
  static Key rowLabel(String id) => Key('alarm_label_$id');
  // Delete confirmation sheet
  static const confirmDelete = Key('delete_alarm_delete_button');
  static const cancelDelete = Key('delete_alarm_cancel_button');
  // Editor
  static const save = Key('save_alarm_button');
  static const delete = Key('delete_alarm_button');
  static const am = Key('am_segment');
  static const pm = Key('pm_segment');
  static const labelRow = Key('option_label');
  static const labelValue = Key('alarm_label_value');
  static const repeatRow = Key('option_repeat');
  static const soundRow = Key('option_sound');
  static const snoozeRow = Key('snooze_switch');
  static const snoozeDurationRow = Key('option_snooze_duration');
  // Label sheet
  static const labelField = Key('alarm_label_field');
  static const labelSave = Key('label_sheet_save');
  static const labelBack = Key('label_sheet_back');
  // Repeat screen (days: 0 = Sunday ... 6 = Saturday)
  static const repeatOnce = Key('option_repeat_once');
  static const repeatDaily = Key('option_repeat_daily');
  static const repeatCustom = Key('option_repeat_custom');
  static Key repeatDay(int day) => Key('day_$day');
  static const repeatDone = Key('repeat_done_button');
  // Sound screen (ids: digital_beeps, bedside_alarm, music_box, morning_melody)
  static Key sound(String id) => Key('sound_$id');
  static const soundDone = Key('sound_done_button');
  // Snooze duration screen (1, 5, 10, 15, 20, 30)
  static Key snoozeMinutes(int m) => Key('snooze_duration_$m');
  static const snoozeDone = Key('snooze_duration_done_button');
}
