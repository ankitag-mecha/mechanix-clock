import 'package:mechanix_clock/core/services/clockd_client.dart';

export 'package:mechanix_clock/core/services/clockd_client.dart'
    show ClockdAlarm;

/// Direct access to mxclockd, the service that stores, schedules and rings
/// alarms and timers (the app only shows them). Uses the app's own D-Bus
/// client, so tests talk to the daemon exactly like the app does.
///
/// Used to start every test with an empty daemon, and to check what the
/// daemon really has (e.g. that a replaced timer will not ring later).
abstract final class Clockd {
  /// True if mxclockd answers on the session bus.
  static Future<bool> isRunning() => _ok((c) async {
        await c.listTimers();
      });

  /// Removes every timer and alarm. Removing also stops one that is ringing.
  /// Returns false if mxclockd isn't running (there is nothing to clear).
  static Future<bool> clearAll() => _ok((c) async {
        for (final timer in await c.listTimers()) {
          await c.removeTimer(timer.id);
        }
        for (final alarm in await c.listAlarms()) {
          await c.removeAlarm(alarm.id);
        }
      });

  /// Every alarm mxclockd has, as it stores them: 24-hour time, days as a
  /// bitmask (bit 0 = Monday … bit 6 = Sunday; 0 = once).
  static Future<List<ClockdAlarm>> alarms() async {
    final client = ClockdClient();
    try {
      return await client.listAlarms();
    } finally {
      await client.dispose();
    }
  }

  /// Adds [count] alarms straight to mxclockd (no UI), [step] minutes
  /// apart from [first]. Much faster than the editor for big lists.
  /// Returns false if mxclockd isn't running.
  static Future<bool> addAlarms(
    int count, {
    required DateTime first,
    Duration step = const Duration(minutes: 7),
  }) =>
      _ok((c) async {
        for (var i = 0; i < count; i++) {
          final t = first.add(step * i);
          await c.addAlarm(
            label: 'Load $i',
            hour: t.hour,
            minute: t.minute,
            days: 0,
            sound: '',
            ringMinutes: 5,
            snoozeEnabled: true,
            snoozeMinutes: 10,
          );
        }
      });

  /// Timers mxclockd is counting down right now.
  static Future<int> runningTimerCount() async {
    final client = ClockdClient();
    try {
      final timers = await client.listTimers();
      return timers.where((t) => t.status == ClockdTimerStatus.running).length;
    } finally {
      await client.dispose();
    }
  }

  /// Daemon ids of the timers counting down now.
  static Future<List<String>> runningTimerIds() async {
    final client = ClockdClient();
    try {
      final timers = await client.listTimers();
      return [
        for (final t in timers)
          if (t.status == ClockdTimerStatus.running) t.id,
      ];
    } finally {
      await client.dispose();
    }
  }

  /// Removes timers by daemon id. This also stops one that is ringing: a
  /// timer that fired is off the list but rings for up to 5 minutes until
  /// removed (mxclockd core.rs: RemoveTimer dismisses first).
  static Future<bool> removeTimers(List<String> ids) => _ok((c) async {
        for (final id in ids) {
          await c.removeTimer(id);
        }
      });

  static Future<bool> _ok(Future<void> Function(ClockdClient) body) async {
    final client = ClockdClient();
    try {
      await body(client);
      return true;
    } on ClockdException {
      return false; // Not running / not reachable.
    } finally {
      await client.dispose();
    }
  }
}
