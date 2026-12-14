# Mechanix Clock — Integration Test Plan

**Goal:** catch regressions in the Clock app on Mecha Comet before release, and
give contributors a suite they can run and extend.
**Source of truth:** the app as it is on `canary` today (texts from
`lib/l10n/app_en.arb`). The design frames (C = Alarm, S = Stopwatch,
T = Timer, W = World clock) describe a newer UI: frame IDs show which screen a
test covers, and expected texts follow the code until that UI lands.

## Conventions

- **IDs** are stable and never reused: `N` navigation, `SW` stopwatch,
  `TM` timer, `WC` world clock, `AL` alarm, `PS` persistence, `U` usability,
  `PF` performance.
- **Tags:** `assumption` = unconfirmed product decision (failure means "check
  the spec"); `clean-state` = needs fresh app data; `slow` = waits on real time.
- **Known failures** stay failing on purpose, with a comment and an issue link.
  Don't change a test so that it passes.
- **Time:** assert ranges and relationships ("time advanced", "within ±0.3 s",
  "UTC + offset ±1 min"), never exact clock values.
- **Status:** ☐ planned · ◐ written · ☑ passing on device.

## Test environment

- Run with **flutter-elinux** (the embedder Mecha Comet uses), not `-d linux`.
- Alarms and timers are stored in the **mxclockd** system service
  (D-Bus name `org.mechanix.services.Clock`). Without it the app logs
  `ClockdUnavailable` and can't load or save alarms or timers. Stopwatch and
  world clock tests can run on a PC; **alarm and timer tests need mxclockd**:
  run them on the Comet, or start the service on the PC first.
- `resetAppData()` will need to clear alarms and timers through mxclockd,
  not just local storage.

## Phases

| Phase | Scope | Why this order |
|---|---|---|
| 0 | Structure, robots, smoke and navigation | Proves the harness works on the device |
| 1 | Stopwatch | No storage, no system time, simplest controls |
| 2 | Timer | Adds pickers, sound page and the ringing state |
| 3 | World clock | Adds search, swipe-to-delete and system time |
| 4 | Alarm | Most complex: pickers, repeat rules, sound, toggles, storage |
| 5 | Non-functional: tap targets, layout, speed, soak | Cross-cutting; needs the feature robots |

---

## N — Smoke and navigation (Phase 0)

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| N1 | App launches without framework errors | — | | ☑ |
| N2 | Bottom bar shows all 4 tabs | all | | ☑ |
| N3 | Fresh install opens on the Alarm tab | C01 | | ☑ |
| N11 | App reopens on the last tab used | — | | ☐ |
| N4 | Each tab opens its own screen | all | | ☑ |
| N5 | Tabs can be revisited in any order | all | | ☑ |
| N6 | Tapping the active tab again keeps the screen | — | | ☑ |
| N7 | Alarm empty state "NO ALARMS" | C01 | clean-state | ☑ |
| N8 | Stopwatch idle at 00:00 | S01 | | ☑ |
| N9 | World clock empty state "No world clocks added yet" | W01 | clean-state | ☑ |
| N10 | Timer default presets 01:00 / 05:00 / 10:00 / 30:00 | T01 | clean-state | ☑ |

## SW — Stopwatch (Phase 1)

Display is always `hh:mm:ss.cc`. Laps: latest at the bottom, as
"LAP 01  + split  total". Keys exist in the app (`stopwatch_*_button`,
`stopwatch_running_dot`). File: `features/stopwatch_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| SW1 | Idle: 00:00:00.00, start and a disabled lap button | S01 | | ☑ |
| SW2 | Lap button does nothing before start | S01 | | ☑ |
| SW3 | Start: time advances (~1 s in 1 s) | S02 | | ☑ |
| SW4 | Running: lap + pause shown, running dot on the tab | S02 | | ☑ |
| SW5 | Pause freezes the time | S04 | | ☑ |
| SW6 | Paused: reset + start shown, running dot gone | S04 | | ☑ |
| SW7 | Resume continues from the paused time, not 0 | S04 | | ☑ |
| SW8 | Reset returns to idle and clears laps | S04→S01 | | ☑ |
| SW9 | Lap adds "LAP 01" with split = total | S03 | | ☑ |
| SW10 | Laps in order, latest at the bottom, splits add up to the total | S03 | | ☑ |
| SW11 | Laps stay listed after pause | S04 | | ☑ |
| SW12 | 50 laps: latest shown, no errors | S03 | | ☑ |
| SW13 | Keeps counting on another tab; running dot shows there | — | slow | ☑ |
| SW14 | Accuracy: 3 s real time = 3 s ±0.3 s on the display | S02 | slow | ☑ |
| SW15 | Running stopwatch keeps running after an app restart | — | slow | ☑ |
| SW16 | Paused time and laps are restored after a restart | — | | ☑ |
| SW17 | Space starts and pauses (keyboard shortcut) | — | | ☑ |
| SW18 | 10 fast start/pause rounds cause no errors | — | | ☑ |
| SW19 | Over 1 hour: hours shown in full brightness | S05 | manual* |  |
| SW20 | Reboot resets the stopwatch to 0 (by design, boot id) | — | manual | |

## TM — Timer (Phase 2)

How it works today: a SETUP screen (hh:mm:ss picker, × reset, ▶ start, preset
list) and a PLAY screen (running/paused timers on top with ⏸/▶, + to go back
to setup). Only one timer runs at a time. A custom time is saved as a preset.
mxclockd schedules and rings timers; the app returns to setup at 0. Paused
timers are kept by the app (mxclockd has no pause). **Needs mxclockd running.**
File: `features/timer_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| TM1 | Fresh install: picker 00:01:00, presets 1/5/10/30 min with subtitles | T01 | clean-state | ☑ |
| TM2 | × sets the picker to 00:00:00; start then does nothing | T02 | | ☑ |
| TM3 | Tapping a preset loads it into the picker (does not start it) | T01→T02 | | ☑ |
| TM4 | Playing a preset: countdown row, pause, +, running dot; scheduled in mxclockd | T03 | | ☑ |
| TM5 | The countdown goes down in real time | T03 | slow | ☑ |
| TM6 | Pause freezes the time; not scheduled in mxclockd while paused | T04 | | ☑ |
| TM7 | Resume continues from the paused time | T04 | | ☑ |
| TM8 | Only one timer runs: starting another pauses the first | — | | ☑ |
| TM9 | A 3 s custom timer reaches 0, setup returns, mxclockd fires it | T05 | slow | ☑ |
| TM10 | A custom time is saved as a new preset ("00:07", "7 secs") | T02 | | ☑ |
| TM11 | Starting from setup replaces the old timer; it is removed from mxclockd | — | | ☑ |
| TM12 | A deleted preset is gone, also after a restart | T01 | | ☑ |
| TM13 | Keeps counting on another tab; running dot shows there | — | slow | ☑ |
| TM14 | A running timer keeps running after an app restart (from mxclockd) | — | slow | ☑ |
| TM15 | A paused timer is restored paused with the same time left | — | | ☑ |
| TM16 | Ringing: notification + sound when a timer ends | T05 | manual | |
| TM17 | mxclockd stopped: starting shows a "couldn't start" message | — | manual | |

**Questions for the team (found while reading the code):**
- There is no way to stop or cancel a running timer: `CancelTimer` exists in
  the bloc but no button uses it. Design T03 shows a stop button. Planned?
- When a timer ends, the app only returns to setup; ringing is a desktop
  notification from mxclockd. Design T05 shows an in-app "time's up" screen.

## WC — World clock (Phase 3)

How it works today: + opens a sheet with a search field and every city A–Z;
tapping a city adds it (sheet closes). Search matches city name or country,
any case. Rows show city · "Today, UTC +5:30" · "9:05 PM", redrawn on the
minute; swipe left to delete. Stored by the app (no mxclockd).
Times are checked only for cities without daylight saving (Tokyo, Kolkata,
Kathmandu, Honolulu) against UTC + offset, computed in
`helpers/world_time.dart` without the app's code.
File: `features/world_clock_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| WC1 | Fresh install: empty state with a hint | W01 | clean-state | ☑ |
| WC2 | + opens the add sheet: search field, cities A–Z | W02 | | ☑ |
| WC3 | Tapping a city adds it and closes the sheet | W02→W03 | | ☑ |
| WC4 | Cities are listed in the order they were added | W03 | | ☑ |
| WC5 | Adding the same city twice lists it once | W02 | | ☑ |
| WC6 | Each city shows its UTC offset and day (Today/Tomorrow/Yesterday) | W03 | | ☑ |
| WC7 | Each city shows the right time (UTC + offset, ±1 min) | W03 | | ☑ |
| WC8 | Times update when the minute changes | W03 | slow | ☑ |
| WC9 | Search by city name, ignoring case | W06 | | ☑ |
| WC10 | Search by country: "india" → only Indian cities | W06 | | ☑ |
| WC11 | No match shows "No cities found" | W06 | | ☑ |
| WC12 | × clears the search and the full list returns | W06 | | ☑ |
| WC13 | Search by UTC offset: "+5:30" finds Kolkata | W06 | assumption | ✗ not built |
| WC14 | Swipe left + delete removes the city (no confirmation) | W04→W05 | | ☑ |
| WC15 | Deleting the last city shows the empty state again | W05→W01 | | ☑ |
| WC16 | Cities survive a restart in the same order; deleted stay deleted | — | | ☑ |
| WC17 | 10 cities: the list scrolls, no errors | W03 | | ☑ |
| WC18 | Cities with daylight saving (London, New York) show the right time | — | manual | |

**Differences from the design (questions for the team):**
- WC13: design W06 says search works "by name or UTC offset"; the app
  searches name and country only. Expected to fail until built.
- Design W02 sorts the add list by UTC offset; the app sorts A–Z.

## AL — Alarm (Phase 4)

How it works today: the list is sorted by time of day; each row shows the
time, an optional label, Once / Daily / day bubbles and an on/off switch;
swipe left + confirm to delete. The editor has hour/minute wheels + AM/PM,
Label (max 40), Repeat (Once, Daily, Custom days), Sound (4), Snooze on/off
and Snooze duration (1–30 min); ✓ is greyed out until something changes.
One alarm per time: a second alarm at the same time, or switching one on
while another at that time is on, is refused. Stored and rung by mxclockd,
so tests also check what mxclockd stored. **Needs mxclockd running.**
File: `features/alarm_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| AL1 | Fresh install: "NO ALARMS" | C01 | clean-state | ☑ |
| AL2 | + opens a new alarm: Once, Digital beeps, snooze 10 min, no label | C07 | | ☑ |
| AL3 | Saving: list row, "Alarm set for … from now", stored in mxclockd | C07→C03 | | ☑ |
| AL4 | A PM time is saved as a 24-hour PM time in mxclockd | C07 | | ☑ |
| AL5 | Alarms are listed sorted by time of day | C03 | | ☑ |
| AL6 | Back without saving creates nothing | C07 | | ☑ |
| AL7 | A second alarm at the same time is refused | C07 | | ☑ |
| AL8 | Repeat Mon–Fri: day bubbles in the list, weekdays in mxclockd | C08→C04 | | ☑ |
| AL9 | Repeat every day shows "Daily" | C08 | | ☑ |
| AL10 | Repeat Sat + Sun is kept as those two days | C08 | | ☑ |
| AL11 | A label shows under the time and is stored | C07 | | ☑ |
| AL12 | A label over 40 characters is refused | — | | ☑ |
| AL13 | Sound: Music box is shown, stored, kept when reopened | C09 | | ☑ |
| AL14 | Snooze duration 5 min is shown and stored | C07 | | ☑ |
| AL15 | Snooze off is stored; its duration can't be changed | C07 | | ☑ |
| AL16 | Editing changes the alarm, not adds one | C07 | | ☑ |
| AL17 | Save is greyed out until something changes | C07 | | ☑ |
| AL18 | The switch turns an alarm off and on (also in mxclockd) | C03 | | ☑ |
| AL19 | Can't switch an alarm on while another at the same time is on | C03 | | ☑ |
| AL20 | Delete from the list asks first; Cancel keeps it, Delete removes it | C04-S1 | | ☑ |
| AL21 | Delete from the editor removes the alarm | C07 | | ☑ |
| AL22 | Alarms come back after an app restart, with their settings | — | | ☑ |
| AL23 | An alarm set for 1 minute ahead rings (notification + sound) | — | manual | |
| AL24 | Snooze and Dismiss on the ringing notification | — | manual | |
| AL25 | mxclockd stopped: "alarms unavailable" message with Retry | — | manual | |

**Differences from the design (questions for the team):**
- Design C04-S1 deletes with no confirmation; the app asks "Delete alarm?".
- Design C08 has Repeat as one list (Once, Daily, Mon…Sun); the app has
  Once / Daily / Custom with day bubbles.
- Design sound names (Radar, Beacon, …) differ from the app's 4 sounds.

## PS — Persistence (covered in each feature)

Restart tests live with their feature (they use `AppRobot.relaunch()`):
stopwatch SW15–SW16, timer TM12 + TM14–TM15, world clock WC16, alarms AL22,
last tab N3 + SW15. The app has no timer sound setting today, so the old
"timer sound" item was dropped.

## U / PF — Non-functional (Phase 5)

Usability checks hold anywhere. Speed limits (`Limits` in
`features/non_functional_test.dart`) are set for a development PC;
**re-measure and adjust them on the Mecha Comet**.

| ID | Test | Tags | Status |
|---|---|---|---|
| U1 | Every tappable control is at least 48×48 dp (all four tabs) | assumption | ⚠ Num Lock glitch on elinux |
| U2 | The alarm editor's controls are at least 48×48 dp | assumption | ✗ finding: Alarm time 26dp, AM/PM 45dp |
| U3 | Main controls are fully on screen | | ☑ |
| U4 | Text meets the 4.5:1 contrast guideline (all tabs) | assumption | ◐ |
| U5 | Every tappable control has a label for screen readers | assumption | ◐ |
| PF1 | Launch is ready within 2 s | perf | ☑ (218 ms) |
| PF2 | Tab switches: 99th-pct frame build time (watchPerformance) | perf | ◐ reports on Comet |
| PF3 | Running stopwatch: 99th-pct frame build time; time never backwards | perf | ◐ reports on Comet |
| PF4 | Saving an alarm is confirmed within 1.5 s | perf | ☑ (375 ms) |
| PF5 | 20 alarms: list loads, scrolls to the last, no errors | | ◐ |
| PF6 | Soak: 300 actions, no errors, RSS growth under limit | perf, slow | ☑ |
| PF7 | Each tab is idle (schedules no frames) when nothing runs | | ◐ |

**Findings for the team (from Phase 5):**
- **Tap targets below 48×48 dp** in the alarm editor: the "Alarm time" row is
  ~26 dp tall and the AM/PM buttons ~45 dp (U2). Accessibility guideline is
  48×48. Likely other icon buttons too (see U1 when it can run).
- U1 can abort on flutter-elinux because of a Num Lock key-state assertion in
  the framework; run with Num Lock off, or check tap targets on the Comet.

## Manual / outside `integration_test`

Flutter integration tests only drive this app's own widgets. Check these by
hand, or later with a device-level tool such as Patrol:

- Stopwatch notification shown over other apps (S08, S08b)
- Timer or alarm ringing while the app is closed or the screen is off
- That sound actually plays and the device vibrates
- *SW14: over 1 hour (or automate it once the app takes an injectable clock)
- 18 px vs 22 px text-size layouts (C03, W03b…): a good fit for golden tests

## Review round 1 — fixes applied

From the developer review of the first commit:

1. **Destructive reset is now gated.** `resetAppData()` refuses to run without
   `--dart-define=E2E_ALLOW_RESET=true`, and the README's main command runs the
   suite inside `dbus-run-session` on a private bus, so a run never wipes real
   alarms/timers. (Review point 1.)
2. **The app's D-Bus client is disposed.** `AppRobot` builds the app with
   `pumpWidget(MechanixClockApp(...))` over a test-owned `ClockdClient`, disposes
   it in `addTearDown` and before every relaunch, and loads timezones once per
   process — no more piled-up connections or stale `AlarmsChanged` handlers.
   (Review point 2.)
3. **Stalls are bounded, README matches code.** The old throwing frame-watchdog
   is gone (`frame()` is a plain `pump()`); instead every test carries a
   2-minute `defaultTestTimeout` (the soak test 5). README updated. (Point 3.)

4. **Alarm times are computed from `now`.** `alarm_test.dart` derives every
   alarm time ~5 h ahead (`atHour` / `safeHour`), so an alarm can't ring before
   its own test ends, whatever time the suite runs. Assertions (sort order, PM,
   restart) are derived from the same values, not hardcoded. (Point 4.)
5. **PF2/PF3 measure real frames.** They now wrap the interaction in
   `binding.watchPerformance(...)` and report/assert the 99th-percentile frame
   build time (`Limits.frameBuildP99Ms`, generous until Comet-measured) instead
   of counting harness frames. PF3 also keeps a monotonic-time check. (Point 5.)
6. **Idle-CPU check (PF7).** Opens each tab with nothing running and asserts
   `hasScheduledFrame` is false — catches a screen that redraws forever (the
   never-ending spinner the suite used to only tolerate). (Point 6.)
7. **Soak leak check.** PF6 records `ProcessInfo.currentRss` before/after the
   300 actions and fails if RSS grows past `Limits.soakRssGrowthMb`. (Point 7.)
8. **PF tests tagged `perf`, excluded by default** until their limits are
   measured on the Comet. Run them with `--tags perf`. (Point 8.)

All review points addressed (round 1).

## Review round 2 — fixes applied

- **SharedPreferences no longer touches real data.** The run command sets a
  throwaway `XDG_DATA_HOME="$(mktemp -d)"`. The Linux `shared_preferences`
  plugin (shared_preferences_linux → path_provider_linux → xdg_directories)
  stores under `$XDG_DATA_HOME`, and mxclockd's `state.json` lives there too,
  so world clocks, timer presets, last tab and alarms are all isolated —
  `dbus-run-session` alone only covered the D-Bus side.
- **PF5 and PF7 are no longer `perf`-tagged.** They are correctness checks with
  no PC-tuned numbers (20 alarms scroll without errors; an idle tab schedules
  no frames), so they now run by default — a never-ending spinner would be
  caught, not hidden. The genuinely PC-tuned ones (PF1–PF4, PF6) stay `perf`. The `perf`-tagged limits (frame build p99, RSS
growth, launch, alarm-save) are deliberately generous and must be tightened
once measured on the Mecha Comet — that is the only remaining perf work.

## Testability requests for app developers

These make the suite faster, stable and easier for contributors to extend:

1. `ValueKey`s on the tab buttons, toggles, picker columns, list rows and their
   delete buttons (e.g. `Key('tab_alarm')`, `Key('alarm_row_0710')`).
2. An injectable clock (e.g. the `clock` package) so tests can check
   over-1-hour formats, day rollover and alarm firing without waiting.
