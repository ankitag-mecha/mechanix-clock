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
| 5 | Persistence, non-functional, soak | Cross-cutting; needs the feature robots |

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
| SW1 | Idle: 00:00:00.00, start and a disabled lap button | S01 | | ◐ |
| SW2 | Lap button does nothing before start | S01 | | ◐ |
| SW3 | Start: time advances (~1 s in 1 s) | S02 | | ◐ |
| SW4 | Running: lap + pause shown, running dot on the tab | S02 | | ◐ |
| SW5 | Pause freezes the time | S04 | | ◐ |
| SW6 | Paused: reset + start shown, running dot gone | S04 | | ◐ |
| SW7 | Resume continues from the paused time, not 0 | S04 | | ◐ |
| SW8 | Reset returns to idle and clears laps | S04→S01 | | ◐ |
| SW9 | Lap adds "LAP 01" with split = total | S03 | | ◐ |
| SW10 | Laps in order, latest at the bottom, splits add up to the total | S03 | | ◐ |
| SW11 | Laps stay listed after pause | S04 | | ◐ |
| SW12 | 50 laps: latest shown, no errors | S03 | | ◐ |
| SW13 | Keeps counting on another tab; running dot shows there | — | slow | ◐ |
| SW14 | Accuracy: 3 s real time = 3 s ±0.3 s on the display | S02 | slow | ◐ |
| SW15 | Running stopwatch keeps running after an app restart | — | slow | ◐ |
| SW16 | Paused time and laps are restored after a restart | — | | ◐ |
| SW17 | Space starts and pauses (keyboard shortcut) | — | | ◐ |
| SW18 | 10 fast start/pause rounds cause no errors | — | | ◐ |
| SW19 | Over 1 hour: hours shown in full brightness | S05 | manual* |  |
| SW20 | Reboot resets the stopwatch to 0 (by design, boot id) | — | manual | |

## TM — Timer (Phase 2)

| ID | Test | Frame | Tags |
|---|---|---|---|
| TM1 | Presets listed with labels (2 min, 5 min, Pomodoro 25 min) | T01 | clean-state |
| TM2 | Starting a preset opens running screen at 00:02:00 | T03 | |
| TM3 | Countdown goes down over time | T03 | slow |
| TM4 | Pause freezes; resume continues | T04 | slow |
| TM5 | Reset (while paused) restores the full duration | T04 | |
| TM6 | Stop returns to the preset list | T03→T01 | |
| TM7 | Add timer: set hh mm ss on the picker and start | T02 | |
| TM8 | Add timer: 00:00:00 can't be started | T02 | assumption |
| TM9 | Short timer (00:00:03) reaches 00:00:00 and rings (restart + stop shown) | T05 | slow |
| TM10 | Stop while ringing silences it and returns | T05 | slow |
| TM11 | Restart while ringing runs the same duration again | T05 | slow |
| TM12 | Timer sound: choose another sound, row shows its name | T06 | |
| TM13 | Sound is single choice (one radio selected) | T06 | |
| TM14 | Keeps counting across a tab switch | — | slow |
| TM15 | Picker maximum 23:59:59 accepted | T02 | |
| TM16 | A custom timer is saved as a preset | T01/T02 | assumption |

## WC — World clock (Phase 3)

| ID | Test | Frame | Tags |
|---|---|---|---|
| WC1 | Empty state "No other clocks" | W01 | clean-state |
| WC2 | "+" opens Add clock, cities sorted by UTC offset | W02 | |
| WC3 | Each row shows day, UTC offset, city and time | W02 | |
| WC4 | Tapping a city adds it and returns to the list | W03 | |
| WC5 | Shown time = UTC now + city offset (±1 min) | W03 | |
| WC6 | Relative label (e.g. "Today, -5h 30m") matches the device zone | W03 | |
| WC7 | Day label (Yesterday / Today / Tomorrow) matches the city's date | W02/W03 | |
| WC8 | Swipe left shows delete; trash removes it with no confirmation | W04→W05 | |
| WC9 | Swiping back without tapping trash keeps the city | W04 | assumption |
| WC10 | Search by name: "Lo" → London, Lomé, Los Angeles | W06 | |
| WC11 | Search by UTC offset | W06 | |
| WC12 | Search ignores upper/lower case | W06 | assumption |
| WC13 | No match shows an empty-result message | W06 | assumption |
| WC14 | Clear (×) resets the query and shows the full list | W06 | |
| WC15 | The same city can't be added twice | W02 | assumption |
| WC16 | 10+ cities: list scrolls, no overflow | W03 | |

## AL — Alarm (Phase 4)

| ID | Test | Frame | Tags |
|---|---|---|---|
| AL1 | Empty state "No alarms yet" | C01 | clean-state |
| AL2 | "+" opens New alarm with defaults (Repeat Daily, Radar, 10 min snooze, Vibrate on) | C07 | assumption |
| AL3 | Set 07:10 AM on the picker and save; it appears in the list | C07→C03 | |
| AL4 | PM time is saved and shown correctly | C07 | |
| AL5 | List is sorted by time | C03 | assumption |
| AL6 | Toggle off/on changes the switch; off rows are dimmed | C03 | |
| AL7 | Repeat Mon–Fri shows "Weekdays" | C08→C04 | |
| AL8 | Repeat Sat + Sun shows "Weekends" | C08 | |
| AL9 | Repeat all 7 days shows "Daily" | C08 | |
| AL10 | Repeat Mon, Wed, Fri shows "Mon, Wed, Fri" | C08→C03 | |
| AL11 | Repeat "Once" shows no day label | C08 | assumption |
| AL12 | Back from Repeat keeps the selection | C08 | |
| AL13 | Alarm sound: choose another sound, row shows its name | C09 | |
| AL14 | Snooze duration can be changed | C07 | assumption (no frame yet) |
| AL15 | Vibrate toggle is saved | C07 | |
| AL16 | Tapping an alarm opens it with its values; edits are saved | C07 | |
| AL17 | Trash in the editor deletes the alarm | C07 | |
| AL18 | Swipe left shows delete; trash removes it with no confirmation | C04-S1→C04 | |
| AL19 | Leaving New alarm without ✓ creates nothing | C07 | assumption |
| AL20 | Two alarms at the same time are allowed | C03 | assumption |
| AL21 | Alarm set for now + 1 min rings in the app | — | slow, assumption (no frame yet) |
| AL22 | 20 alarms: list scrolls, no overflow | C03 | |

## PS — Persistence (Phase 5)

| ID | Test | Tags |
|---|---|---|
| PS1 | Alarms (time, repeat, sound, on/off) survive an app restart | |
| PS2 | World clocks survive a restart, in the same order | |
| PS3 | Custom timers and the chosen timer sound survive a restart | assumption |
| PS4 | Alarm sound and timer sound are set separately | |

## U / PF — Non-functional (Phase 5)

| ID | Test | Tags |
|---|---|---|
| U1 | Every control has a tap area of at least 48×48 dp (design spec) | |
| U2 | Every control fits on screen (540×590) | |
| U3 | Text meets 4.5:1 contrast | assumption (eLinux support) |
| U4 | Sub-pages (Repeat, Sound, Add clock, Add timer) open and close with one tap each | |
| PF1 | Launch settles within 2 s | |
| PF2 | Tab switch renders within 100 ms | |
| PF3 | Stopwatch keeps updating with no dropped seconds over 30 s | slow |
| PF4 | Soak: 300 random tab switches and start/stop/lap actions, no errors | slow |

## Manual / outside `integration_test`

Flutter integration tests only drive this app's own widgets. Check these by
hand, or later with a device-level tool such as Patrol:

- Stopwatch notification shown over other apps (S08, S08b)
- Timer or alarm ringing while the app is closed or the screen is off
- That sound actually plays and the device vibrates
- *SW14: over 1 hour (or automate it once the app takes an injectable clock)
- 18 px vs 22 px text-size layouts (C03, W03b…): a good fit for golden tests

## Testability requests for app developers

These make the suite faster, stable and easier for contributors to extend:

1. `ValueKey`s on the tab buttons, toggles, picker columns, list rows and their
   delete buttons (e.g. `Key('tab_alarm')`, `Key('alarm_row_0710')`).
2. An injectable clock (e.g. the `clock` package) so tests can check
   over-1-hour formats, day rollover and alarm firing without waiting.
3. A way to clear stored data in tests (wires up `resetAppData()`).
4. A root widget that can be pumped directly instead of calling `main()`.
