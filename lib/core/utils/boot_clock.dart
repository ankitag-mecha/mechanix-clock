import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart'; // calloc

/// Time since boot: keeps counting during suspend and ignores clock changes
/// (Linux `CLOCK_BOOTTIME`). Falls back to a monotonic [Stopwatch].
Duration bootTime() => (_bootClock ??= _BootClock.open())();

_BootClock? _bootClock;

/// Id of the current boot; changes on every reboot. Null if unreadable.
String? currentBootId() => _bootId ??= _readBootId();

String? _bootId;

String? _readBootId() {
  try {
    final id = File(
      '/proc/sys/kernel/random/boot_id',
    ).readAsStringSync().trim();
    return id.isEmpty ? null : id;
  } catch (_) {
    return null;
  }
}

final class _Timespec extends Struct {
  @Long()
  external int seconds;
  @Long()
  external int nanoseconds;
}

typedef _ClockGettimeC = Int32 Function(Int32, Pointer<_Timespec>);
typedef _ClockGettime = int Function(int, Pointer<_Timespec>);

class _BootClock {
  _BootClock(this._clockGettime, this._time);

  static const _clockBoottime = 7;
  static final _fallback = Stopwatch()..start();

  final _ClockGettime? _clockGettime;
  final Pointer<_Timespec> _time; // Reused; lives as long as the app.

  factory _BootClock.open() {
    try {
      final fn = DynamicLibrary.process()
          .lookupFunction<_ClockGettimeC, _ClockGettime>('clock_gettime');
      return _BootClock(fn, calloc<_Timespec>());
    } catch (_) {
      return _BootClock(null, nullptr);
    }
  }

  Duration call() {
    final fn = _clockGettime;
    if (fn == null || fn(_clockBoottime, _time) != 0) return _fallback.elapsed;
    final t = _time.ref;
    return Duration(microseconds: t.seconds * 1000000 + t.nanoseconds ~/ 1000);
  }
}
