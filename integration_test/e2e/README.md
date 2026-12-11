# Clock app — E2E integration tests

## Layout

```
integration_test/
└── e2e/
    ├── all_test.dart          # entry point: runs every feature suite in one build
    ├── TEST_PLAN.md           # what we test, by phase, with IDs and status
    ├── features/              # WHAT to test: one file per feature, tests only
    │   ├── smoke_test.dart    # phase 0: launch, tabs, default screens
    │   ├── stopwatch_test.dart # phase 1: controls, laps, timing, restore
    │   ├── timer_test.dart    # phase 2: presets, run/pause, finish, restore
    │   ├── world_clock_test.dart # phase 3: add, search, times, delete
    │   ├── alarm_test.dart    # phase 4: create, options, edit, toggle, delete
    │   └── non_functional_test.dart # phase 5: tap targets, layout, speed, soak
    ├── robots/                # HOW to use a screen: finders, taps, checks
    │   ├── base_robot.dart    # shared tap / swipe / wheel / error checks
    │   ├── app_robot.dart     # launch, relaunch, bottom-tab navigation
    │   ├── stopwatch_robot.dart # stopwatch buttons, display, laps
    │   ├── timer_robot.dart   # timer picker, presets, countdown rows
    │   ├── world_clock_robot.dart # city list, add sheet, search
    │   └── alarm_robot.dart   # alarm list, editor, repeat/sound/snooze pages
    └── helpers/               # plumbing used by robots and tests, no screen knowledge
        ├── test_app.dart      # binding, tags, failed-test list, resetAppData()
        ├── selectors.dart     # tab icons, titles, texts (single source of truth)
        ├── finders.dart       # findAsset(): finds PNG icons by file name
        ├── clockd.dart        # talks to mxclockd: clear, count, remove timers
        ├── world_time.dart    # expected city time/offset/day, without app code
        ├── waits.dart         # pumpFor / pumpBriefly / pumpUntilFound
        └── time_parse.dart    # "01:02:15.42" → Duration
```

`dart_test.yaml` (tag declarations) stays at the package root, next to
`pubspec.yaml`.

All planned phases are in. Next: run on the Mecha Comet and retune the
speed limits in `features/non_functional_test.dart` (`Limits`).

## Before you run

Timer and alarm tests need **mxclockd**, and every test clears all alarms and
timers before it runs. That is destructive, so it is gated two ways:

- The tests refuse to run unless you pass `--dart-define=E2E_ALLOW_RESET=true`.
  Without it, the first test fails with a message explaining why.
- **Run against a private bus** so there is no real data to lose. `dbus-run-session`
  gives the test its own session bus; start mxclockd on that same bus:

```bash
dbus-run-session -- sh -c '
  RUST_LOG=info ~/mxclockd/target/release/mxclockd &
  flutter-elinux test integration_test/e2e/all_test.dart -d elinux-wayland \
    --dart-define=E2E_ALLOW_RESET=true --exclude-tags assumption,perf'
```

That is the CI-safe form and it never touches your own alarms. If you instead
run against your normal bus (mxclockd already running in another terminal, no
`dbus-run-session`), the reset **will delete the alarms you set by hand** — only
do that on a throwaway machine.

**Keep the test window visible while a run is going** (not minimised, fully
covered or on another workspace). A hidden window stops getting frames on
Wayland and a test stalls. The wrapper caps the whole run with an overall
timeout so a stall is stopped rather than hanging forever — you just re-run.

## Run

Full suite. `timeout` caps the whole run so a stall can't hang it; `dbus-run-session`
gives it a private bus with its own mxclockd (your real alarms stay untouched):

```bash
timeout --foreground 30m \
  dbus-run-session -- sh -c '
    RUST_LOG=warn ~/mxclockd/target/release/mxclockd & sleep 2
    flutter-elinux test integration_test/e2e/all_test.dart -d elinux-wayland \
      --dart-define=E2E_ALLOW_RESET=true --exclude-tags assumption,perf'
```

- One feature file: swap `all_test.dart` for e.g. `features/alarm_test.dart`.
- Performance tests: use `--tags perf` in place of the excludes.
- `--exclude-tags assumption,perf` skips the documented findings (TEST_PLAN.md)
  and the PC-tuned perf checks; add `clean-state` to also skip fresh-install
  checks. The list of failed tests prints at the end.

Adjust `~/mxclockd/target/release/mxclockd` if the daemon lives elsewhere. For a
fully unattended run (CI, or when you can't keep the window visible), prefix with
`xvfb-run -a -s "-screen 0 1280x1024x24"` and use `-d elinux-x11` (needs the
`xvfb` package).

## Rules

- Tests read as behaviour (`stopwatch.start()`, `expectLapCount(2)`). Finders
  live in robots, and strings and icons live in `helpers/selectors.dart`.
- **Never `pumpAndSettle()` while a stopwatch or timer is running**: it never
  settles and times out. Use `tapAndPump` / `tester.pumpFor(...)`.
- Compare times as ranges (`parseClockText` + tolerance), never as exact
  strings.
- Every test gets a stable ID (`[SW3]`) that matches TEST_PLAN.md.

## Adding a feature (checklist)

1. Create `e2e/robots/<feature>_robot.dart` extending `BaseRobot`.
2. Add its strings and icons to `e2e/helpers/selectors.dart`, marking unchecked
   ones VERIFY.
3. Create `e2e/features/<feature>_test.dart`, call `initSuite()`, and import
   flutter_test with `hide testWidgets`.
4. Register it in `e2e/all_test.dart`.
5. Update the statuses in `e2e/TEST_PLAN.md`.
