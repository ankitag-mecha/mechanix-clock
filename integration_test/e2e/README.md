# Clock app — E2E integration tests

## Layout

```
integration_test/
└── e2e/
    ├── all_test.dart          # entry point: runs every feature suite in one build
    ├── TEST_PLAN.md           # what we test, by phase, with IDs and status
    ├── features/              # WHAT to test: one file per feature, tests only
    │   ├── smoke_test.dart    # phase 0: launch, tabs, default screens
    │   └── stopwatch_test.dart # phase 1: controls, laps, timing, restore
    ├── robots/                # HOW to use a screen: finders, taps, checks
    │   ├── base_robot.dart    # shared tap / swipe / wait / error checks
    │   ├── app_robot.dart     # launch, relaunch, bottom-tab navigation
    │   └── stopwatch_robot.dart # stopwatch buttons, display, laps
    └── helpers/               # plumbing used by robots and tests, no screen knowledge
        ├── test_app.dart      # binding, tags, failed-test list, resetAppData()
        ├── selectors.dart     # tab icons, titles, texts (single source of truth)
        ├── finders.dart       # findAsset(): finds PNG icons by file name
        ├── waits.dart         # pumpFor / pumpBriefly / pumpUntilFound
        └── time_parse.dart    # "01:02:15.42" → Duration
```

`dart_test.yaml` (tag declarations) stays at the package root, next to
`pubspec.yaml`.

Planned, one per phase: `robots/timer_robot.dart`,
`world_clock_robot.dart`, `alarm_robot.dart`, plus shared
`robots/widgets/wheel_picker_robot.dart` (alarm + timer pickers) and
`sound_picker_robot.dart` (alarm sound + timer sound pages).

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
