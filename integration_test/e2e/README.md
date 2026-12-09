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

Timer and alarm tests need **mxclockd** running in another terminal
(`RUST_LOG=info ./target/release/mxclockd`). Each test empties it first, so
**alarms you set by hand on this PC are deleted** by any test run.

Keep the screen on, the lid open and **the test window visible** (not
minimised, fully covered or on another workspace). Otherwise the window gets
no new frames and tests stall; they now fail after 10 s with "No new frame".
To block lock and sleep for the length of a run only:

```bash
gnome-session-inhibit --inhibit idle:suspend \
  flutter-elinux test integration_test/e2e/all_test.dart -d elinux-wayland
```

## Run

```bash
# everything
flutter test integration_test/e2e/all_test.dart -d <device-id>

# one feature
flutter test integration_test/e2e/features/smoke_test.dart -d <device-id>

# confirmed behaviour only
flutter test integration_test/e2e/all_test.dart -d <device-id> \
  --exclude-tags assumption,clean-state
```

Use the same device or runner command as the calculator suite on Mecha Comet.
The list of failed tests is printed at the end of each run.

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
