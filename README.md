# Mechanix Clock

A clock app for Mechanix OS, built with Flutter eLinux: alarms, timers, a stopwatch and world clocks.

## ✨ Features

- **Alarms**: set, edit, switch on/off and swipe to delete. Repeat days, a label, one of four sounds (with preview), snooze on/off and snooze length (1–30 min). Listed by time of day; one alarm per time (as GNOME Clocks). After saving, "Alarm set for X from now".
- **Timers & presets**: custom duration picker (hours, minutes, seconds) and swipe-to-delete presets. One timer runs at a time; starting another pauses the running one. Running and paused timers come back after a restart.
- **Stopwatch**: laps; keeps counting while the app is closed (also across suspend and clock changes) and resets to 0 after a reboot.
- **World Clock**: search and add cities; time difference and Today/Tomorrow/Yesterday.
- **Navigation**: opens on the tab used last; Stopwatch and Timer show a dot while running.
- **Keyboard**: Ctrl+N for a new alarm, Space to start/stop the stopwatch.
- **Localization**: English, through Flutter `l10n` (ARB files).

## ⏰ Alarms and timers: mxclockd

Alarms and timers are kept, scheduled and rung by
[mxclockd](https://github.com/mineshp-mecha/mxclockd), a session-bus daemon
(`org.mechanix.services.Clock`). The app is one of its clients:

- the alarm list lives in the daemon (`ListAlarms`, `AddAlarm`, `UpdateAlarm`,
  `RemoveAlarm`, `SetAlarmEnabled`) and reloads on `AlarmsChanged`;
- timers are started with `AddTimer` and stopped with `RemoveTimer`; they ring
  with the daemon's sound (the Timer screen has no sound picker). `ListTimers`
  gives each timer's status: running ones come back after a restart; missed
  ones (ended while the device or daemon was off, never rang) are not shown
  by the app and are left in mxclockd for the launcher;
- ringing is entirely the daemon's: it shows the notification
  (Snooze/Dismiss), plays the sound, wakes the device from suspend and keeps
  it awake. The app has no ringing screen of its own.

See `lib/core/services/clockd_client.dart`. Snooze on/off and snooze length
are passed to the daemon: an alarm with snooze off rings with Dismiss only.

## 🚀 Getting Started

### Prerequisites

- [Flutter-Elinux SDK](https://github.com/flutter-elinux/flutter-elinux)
- [Dart SDK](https://dart.dev/get-dart)
- mxclockd installed (its systemd user unit and D-Bus activation file), or
  running with `cargo run` from its repository

### Installation

1. Clone the repository:

   ```bash
   git clone https://github.com/mecha-org/mechanix-clock
   ```

2. Navigate to the project directory:

   ```bash
   cd mechanix-clock
   ```

3. Get dependencies:

   ```bash
   flutter-elinux pub get
   ```

### Running the App

To run the app on your connected device or emulator:

```bash
flutter-elinux run
```

## 🧪 Testing

### Unit Tests

To run unit tests:

```bash
flutter-elinux test
```

### Integration Tests

Integration tests use the real mxclockd on the session bus; run a throwaway
one so your own alarms aren't touched (see `integration_test/app_test.dart`).
To run integration tests:

```bash
flutter-elinux test integration_test/app_test.dart -d linux
```

## 🛠 Tech Stack

- **Framework**: [flutter-elinux](https://github.com/flutter-elinux/flutter-elinux)
- **State Management**: [Bloc (flutter_bloc)](https://pub.dev/packages/flutter_bloc)
- **Data Persistence**: [shared_preferences](https://pub.dev/packages/shared_preferences)
- **Localization**: [flutter_localizations](https://api.flutter.dev/flutter/flutter_localizations/flutter_localizations-library.html)
