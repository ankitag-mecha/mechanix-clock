import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_clock/core/utils/boot_clock.dart';

import '../data/models/lap_time_model.dart';
import '../data/repository/stopwatch_repository.dart';
import 'stopwatch_event.dart';
import 'stopwatch_state.dart';

/// Stopwatch that keeps counting with the app closed and resets after a
/// reboot (like GNOME Clocks). Counts with [bootTime] (counts suspend, ignores
/// clock changes); the wall clock is only a fallback without a boot id.
/// The display ticks itself.
class StopwatchBloc extends Bloc<StopwatchEvent, StopwatchState> {
  StopwatchBloc({
    StopwatchRepository? repository,
    DateTime Function()? now,
    Duration Function()? monotonic,
    String? Function()? bootId,
  }) : _repository = repository ?? StopwatchRepository(),
       _now = now ?? DateTime.now,
       _monotonic = monotonic ?? bootTime,
       _bootId = (bootId ?? currentBootId)(),
       super(const StopwatchState()) {
    on<LoadStopwatch>((_, emit) => _onLoad(emit), transformer: _inOrder());
    on<StartStopwatch>((_, emit) => _onStart(emit), transformer: _inOrder());
    on<StopStopwatch>((_, emit) => _onStop(emit), transformer: _inOrder());
    on<ResetStopwatch>((_, emit) => _onReset(emit), transformer: _inOrder());
    on<LapStopwatch>((_, emit) => _onLap(emit), transformer: _inOrder());
  }

  final StopwatchRepository _repository;
  final DateTime Function() _now;
  final Duration Function() _monotonic;
  final String? _bootId;
  SavedStopwatch _saved = const SavedStopwatch();

  /// [bootTime] reading when the current run started (null when stopped).
  Duration? _runStart;

  /// The last event's run. Every event waits for it, so events of all types
  /// run one at a time, in order (`sequential()` only orders one type).
  Future<void> _last = Future.value();

  EventTransformer<E> _inOrder<E>() =>
      (events, mapper) => concurrent<E>()(events, (event) {
        var cancelled = false; // The bloc closed: drop the queued event.
        final run = _last.then((_) async {
          if (!cancelled) await mapper(event).drain<void>();
        });
        // A failed handler doesn't hold up the events after it.
        _last = run.catchError((Object _) {});
        final done = StreamController<E>(onCancel: () => cancelled = true);
        run.then(
          (_) => done.close(),
          onError: (Object e, StackTrace s) => done
            ..addError(e, s)
            ..close(),
        );
        return done.stream;
      });

  /// Picks up a stopwatch left running (or paused) in this boot.
  Future<void> _onLoad(Emitter<StopwatchState> emit) async {
    final saved = await _repository.load();
    final bootId = _bootId;
    if (saved.bootId != null && bootId != null && saved.bootId != bootId) {
      // Rebooted since: start over at 0, stopped, no laps.
      await _repository.clear();
      emit(const StopwatchState());
      return;
    }
    final startedAtBoot = saved.startedAtBoot;
    if (!saved.isRunning) {
      _saved = saved;
      _runStart = null;
    } else if (bootId != null &&
        saved.bootId == bootId &&
        startedAtBoot != null) {
      _saved = saved; // Same boot: the boot clock counts on.
      _runStart = startedAtBoot;
    } else {
      // No boot id: restore once from the wall clock.
      _saved = _anchored(saved.elapsedAt(_now()), saved.laps);
      _runStart = _saved.startedAtBoot;
    }
    _emitSaved(emit);
  }

  Future<void> _onStart(Emitter<StopwatchState> emit) async {
    if (_saved.isRunning) return;
    _saved = _anchored(_saved.accumulated, _saved.laps);
    _runStart = _saved.startedAtBoot;
    await _repository.save(_saved);
    _emitSaved(emit);
  }

  Future<void> _onStop(Emitter<StopwatchState> emit) async {
    if (!_saved.isRunning) return;
    _saved = SavedStopwatch(
      accumulated: _elapsed(),
      laps: _saved.laps,
      bootId: _bootId,
    );
    _runStart = null;
    await _repository.save(_saved);
    _emitSaved(emit);
  }

  Future<void> _onReset(Emitter<StopwatchState> emit) async {
    _saved = const SavedStopwatch();
    _runStart = null;
    await _repository.clear();
    emit(const StopwatchState());
  }

  Future<void> _onLap(Emitter<StopwatchState> emit) async {
    final total = _elapsed();
    final lastTotal = _saved.laps.isEmpty
        ? Duration.zero
        : _saved.laps.first.totalTime;
    final lap = LapTime(
      lapNumber: _saved.laps.length + 1,
      duration: total - lastTotal,
      totalTime: total,
    );
    final laps = [lap, ..._saved.laps];
    if (_saved.isRunning) {
      // Re-anchor what's saved, so a restart restores from a fresh start time.
      _saved = _anchored(total, laps);
      _runStart = _saved.startedAtBoot;
    } else {
      _saved = SavedStopwatch(accumulated: total, laps: laps, bootId: _bootId);
    }
    // Emit first, so the display restarts from [total] without the write's delay.
    emit(state.copyWith(laps: _saved.laps, elapsed: total));
    await _repository.save(_saved);
  }

  /// Time counted: the saved part plus this run.
  Duration _elapsed() {
    final runStart = _runStart;
    if (!_saved.isRunning || runStart == null) return _saved.accumulated;
    return _saved.accumulated + (_monotonic() - runStart);
  }

  /// Running since now with [counted] already on it (saved for a restart).
  SavedStopwatch _anchored(Duration counted, List<LapTime> laps) =>
      SavedStopwatch(
        startedAt: _now(),
        startedAtBoot: _monotonic(),
        bootId: _bootId,
        accumulated: counted,
        laps: laps,
      );

  void _emitSaved(Emitter<StopwatchState> emit) {
    final elapsed = _elapsed();
    final status = _saved.isRunning
        ? StopwatchStatus.running
        : (elapsed == Duration.zero && _saved.laps.isEmpty
              ? StopwatchStatus.initial
              : StopwatchStatus.stopped);
    emit(StopwatchState(status: status, elapsed: elapsed, laps: _saved.laps));
  }
}
