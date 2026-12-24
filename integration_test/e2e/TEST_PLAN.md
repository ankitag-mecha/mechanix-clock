# Mechanix Clock — Integration Test Plan

Catch regressions in the Clock app on Mecha Comet before release, and give
contributors a suite they can run and extend.

Source of truth is the app on `canary` today; texts come from
`lib/l10n/app_en.arb`. Design frames (C = Alarm, S = Stopwatch, T = Timer,
W = World clock) describe a newer UI. Frame IDs mark which screen a test covers;
expected texts follow the code until that UI ships.

## Conventions

IDs are stable and never reused: `N` navigation, `SW` stopwatch, `TM` timer,
`WC` world clock, `AL` alarm, `PS` persistence, `U` usability, `PF` performance.

Tags: `assumption` = unconfirmed product decision, a failure means check the
spec; `slow` = waits on real time;
Timing/memory performance tests are not in the default suite — they live in
`features/perf_test.dart` (see Performance below).

Times assert ranges and relationships ("advanced", "within ±0.3 s",
"UTC + offset ±1 min"), never exact clock values. Known failures stay failing
on purpose with a comment and an issue link; don't edit a test to make it pass.

Status: ☐ planned · ◐ written · ☑ passing on device · ✗ failing (open issue).

## Test environment

Run with `flutter-elinux` (the embedder Comet uses), not `-d linux`.

Alarms and timers live in the `mxclockd` service (D-Bus
`org.mechanix.services.Clock`). Without it the app logs `ClockdUnavailable` and
can't load or save them, so alarm and timer tests need mxclockd running — on
the Comet, or started on the PC first. Stopwatch and world clock run anywhere.

`resetAppData()` clears alarms and timers through mxclockd as well as local
storage, and is gated (see Running the suite).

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
| N7 | Alarm empty state "NO ALARMS" | C01 | | ☑ |
| N8 | Stopwatch idle at 00:00 | S01 | | ☑ |
| N9 | World clock empty state "No world clocks added yet" | W01 | | ☑ |
| N10 | Timer default presets 01:00 / 05:00 / 10:00 / 30:00 | T01 | | ☑ |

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
| SW19 | Over 1 hour: hours shown in full brightness | S05 | manual |  |
| SW20 | Reboot resets the stopwatch to 0 (by design, boot id) | — | manual | |

## TM — Timer (Phase 2)

SETUP screen (hh:mm:ss picker, × reset, ▶ start, preset list) and a PLAY screen
(running/paused timers with ⏸/▶, + back to setup). One timer runs at a time; a
custom time is saved as a preset. mxclockd schedules and rings timers, and the
app returns to setup at 0. Paused timers are held by the app (mxclockd has no
pause). Needs mxclockd. File: `features/timer_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| TM1 | Fresh install: picker 00:01:00, presets 1/5/10/30 min with subtitles | T01 | | ☑ |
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

Open questions for the team:
- No way to cancel a running timer. `CancelTimer` exists in the bloc but no
  button calls it; design T03 shows a stop button. Planned?
- At 0 the app only returns to setup; ringing is a desktop notification from
  mxclockd. Design T05 shows an in-app "time's up" screen.

## WC — World clock (Phase 3)

+ opens a sheet with a search field and every city A–Z; tapping a city adds it
and closes the sheet. Search matches city or country, any case. Rows show
city · "Today, UTC +5:30" · "9:05 PM", redrawn on the minute; swipe left to
delete. Stored by the app, no mxclockd. Times are checked only for cities
without daylight saving (Tokyo, Kolkata, Kathmandu, Honolulu) against
UTC + offset, computed in `helpers/world_time.dart` independently of the app.
File: `features/world_clock_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| WC1 | Fresh install: empty state with a hint | W01 | | ☑ |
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

Differences from the design:
- WC13: design W06 searches "by name or UTC offset"; the app searches name and
  country only. Fails until built.
- Design W02 sorts the add list by UTC offset; the app sorts A–Z.

## AL — Alarm (Phase 4)

List sorted by time of day; each row shows the time, an optional label,
Once / Daily / day bubbles and an on/off switch; swipe left + confirm to delete.
Editor has hour/minute wheels + AM/PM, Label (max 40), Repeat
(Once, Daily, Custom days), Sound (4), Snooze on/off and duration (1–30 min);
✓ is greyed until something changes. One alarm per time: a duplicate, or
switching one on while another at that time is on, is refused. Stored and rung
by mxclockd, so tests also check what mxclockd stored. Needs mxclockd.
File: `features/alarm_test.dart`.

| ID | Test | Frame | Tags | Status |
|---|---|---|---|---|
| AL1 | Fresh install: "NO ALARMS" | C01 | | ☑ |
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

Differences from the design:
- Design C04-S1 deletes with no confirmation; the app asks "Delete alarm?".
- Design C08 has Repeat as one list (Once, Daily, Mon…Sun); the app has
  Once / Daily / Custom with day bubbles.
- Design sound names (Radar, Beacon, …) differ from the app's 4 sounds.

## PS — Persistence

Restart tests live with their feature and use `AppRobot.relaunch()`:
stopwatch SW15–SW16, timer TM12 + TM14–TM15, world clock WC16, alarms AL22,
last tab N3 + SW15. The app has no timer sound setting today, so the old
"timer sound" item was dropped.

## U / PF — Non-functional (Phase 5)

Usability checks hold anywhere. Speed limits (`Limits` in
`features/non_functional_test.dart`) are set for a development PC and must be
re-measured on the Comet.

| ID | Test | Tags | Status |
|---|---|---|---|
| U1 | Every tappable control is at least 48×48 dp (all four tabs) | assumption | ⚠ Num Lock glitch on elinux |
| U2 | The alarm editor's controls are at least 48×48 dp | | ✗ failing: finding #NN (time 26dp, AM/PM 45dp) |
| U3 | Main controls are fully on screen | | ☑ |
| U4 | Text meets the 4.5:1 contrast guideline (all tabs) | assumption | ◐ |
| U5 | Every tappable control has a label for screen readers | | ✗ failing: finding #NN |
| PF5 | 20 alarms: list loads, scrolls to the last, no errors | | ☑ |
| PF7 | Each tab is idle (schedules no frames) when nothing runs | | ☑ |

PF5 and PF7 are stability checks (no tuned numbers), so they run by default.

### Performance measurements — `features/perf_test.dart`

Not in `all_test.dart`, so a normal run never touches them. `flutter-elinux
test` builds in debug, which isn't representative, and `watchPerformance`
returns no timeline in debug — so these only **log** their numbers; they don't
assert limits (which is why PF2/PF3 no longer pass vacuously). Run against a
profile build for real numbers (see Running the suite). `Limits` holds the
target numbers to enforce once baselined on a Comet.

| ID | Measures | Status |
|---|---|---|
| PF1 | Launch time (main → first screen); target 2 s | log-only |
| PF2 | Tab-switch frame build times (profile only) | log-only |
| PF3 | Running-stopwatch frame build times; + asserts time never goes backwards | log-only |
| PF4 | Alarm-save time (✓ → "Alarm set for …"); target 1.5 s | log-only |
| PF6 | Soak: 300 actions, asserts no framework errors; logs RSS growth | slow |

Findings:
- Tap targets below 48×48 dp in the alarm editor: "Alarm time" row ~26 dp,
  AM/PM buttons ~45 dp (U2). Likely other icon buttons too (see U1).
- U1 can abort on flutter-elinux on a Num Lock key-state assertion in the
  framework; run with Num Lock off, or check tap targets on the Comet.

## Manual / outside `integration_test`

Flutter integration tests only drive this app's own widgets. Check by hand, or
later with a device-level tool such as Patrol:

- Stopwatch notification shown over other apps (S08, S08b)
- Timer or alarm ringing while the app is closed or the screen is off
- That sound actually plays and the device vibrates
- Over 1 hour (or automate SW14 once the app takes an injectable clock)
- 18 px vs 22 px text-size layouts (C03, W03b…): a good fit for golden tests

## Running the suite

Every test clears all alarms, timers and saved preferences first, so the run is
fully isolated against throwaway data:

```bash
XDG_DATA_HOME="$(mktemp -d)" \
timeout --foreground 30m \
  dbus-run-session -- sh -c '
    RUST_LOG=warn ~/mxclockd/target/release/mxclockd & sleep 2
    flutter-elinux test integration_test/e2e/all_test.dart -d elinux-wayland \
      --dart-define=E2E_ALLOW_RESET=true --exclude-tags assumption,perf'
```

- `--dart-define=E2E_ALLOW_RESET=true` — the reset refuses to run without it.
- `XDG_DATA_HOME="$(mktemp -d)"` — SharedPreferences (shared_preferences_linux
  → path_provider_linux → xdg_directories) and mxclockd's `state.json` both
  store here, so real clocks, presets, last tab and alarms are untouched.
- `dbus-run-session` — a private bus with its own mxclockd.
- Performance tests are not in the default suite. Run `features/perf_test.dart`
  against a profile build for real device numbers:
  `flutter-elinux drive --profile --driver=test_driver/integration_driver.dart
  --target=integration_test/e2e/features/perf_test.dart -d elinux-wayland`.
- Keep the test window visible on Wayland. A hidden window stops getting frames
  and a test stalls; the `timeout` caps the run so a stall ends instead of
  hanging.

## Changelog

Developer review, round 1:
1. `resetAppData()` is gated behind `E2E_ALLOW_RESET` and runs inside a private
   bus, so a run never wipes real alarms or timers.
2. `AppRobot` owns the `ClockdClient`, disposes it in `addTearDown` and before
   each relaunch, and loads timezones once per process — no piled-up
   connections or stale handlers.
3. The throwing frame-watchdog is gone (`frame()` is a plain `pump()`); each
   test carries a 2-minute `defaultTestTimeout` (soak 5). README matches.
4. `alarm_test.dart` derives every alarm time ~5 h ahead, so none can ring
   before its test ends; sort/PM/restart assertions derive from the same values.
5. PF2/PF3 wrap the interaction in `watchPerformance` and assert the
   99th-pct frame build time; PF3 also checks time never goes backwards.
6. PF7 asserts `hasScheduledFrame` is false on each idle tab — catches a screen
   that redraws forever.
7. PF6 records `ProcessInfo.currentRss` before/after 300 actions and fails on
   growth past `Limits.soakRssGrowthMb`.
8. PF tests tagged `perf`, excluded until limits are measured on the Comet.

Round 2:
- Run command sets a throwaway `XDG_DATA_HOME`, isolating SharedPreferences and
  mxclockd state (round 1 covered only the D-Bus side).
- PF5 and PF7 untagged — they are correctness checks with no tuned numbers, so
  they run by default.

Round 3:
- Perf timing/memory tests (PF1–PF4, PF6) moved to `features/perf_test.dart`,
  out of the default suite. They are measurement-only: debug builds aren't
  representative and `watchPerformance` returns no timeline in debug, so the
  old `perf`-tagged limits (which let PF2/PF3 pass without measuring) are gone.
  Run the file against a profile build for real numbers.
- The `perf` tag is removed entirely — exclusion is now by file, not by tag.
- The `clean-state` tag is removed. Every test resets on launch, so it marked
  nothing special; the per-test reset stays for isolation.
- U2 and U5 (known findings) fail on purpose, each tracking a GitHub issue
  (#NN). They are deliberately NOT skipped: a failing test keeps the
  accessibility gap loud. The default run is red until the app is fixed.
- App wiring is no longer duplicated. `lib/main.dart` exposes
  `buildApp(ClockdClient)`; both `main()` and the test robot's `_pumpApp()`
  call it, so the suite always builds the app as it ships. (App-code change —
  needs maintainer review.)
- Removed the old `integration_test/app_test.dart`. Its four flows (alarm,
  stopwatch, world clock, timer) are all covered by this suite in more detail
  and against real storage; it mocked storage with
  `SharedPreferences.setMockInitialValues`, so it never tested persistence.
  Nothing unique was lost (its timer preset-edit block targeted keys the app
  doesn't have).

Remaining perf work: run `perf_test.dart` in profile on a Comet, record
baselines, set `Limits` and turn the `expect`s back on (marked `TODO(comet)`).

## Testability requests for app developers

1. `ValueKey`s on the tab buttons, toggles, picker columns, list rows and their
   delete buttons (e.g. `Key('tab_alarm')`, `Key('alarm_row_0710')`).
2. An injectable clock (e.g. the `clock` package) so tests can check
   over-1-hour formats, day rollover and alarm firing without waiting.