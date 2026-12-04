import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/features/stopwatch/bloc/stopwatch_bloc.dart';
import 'package:mechanix_clock/features/stopwatch/bloc/stopwatch_event.dart';
import 'package:mechanix_clock/features/stopwatch/bloc/stopwatch_state.dart';
import 'package:mechanix_clock/features/stopwatch/data/repository/stopwatch_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now; // wall clock
  late Duration mono; // boot clock
  String? boot; // boot id; null when unreadable
  final blocs = <StopwatchBloc>[];

  /// Time passes: both clocks move on.
  void advance(Duration d) {
    now = now.add(d);
    mono += d;
  }

  StopwatchBloc open() {
    final bloc = StopwatchBloc(
      repository: StopwatchRepository(),
      now: () => now,
      monotonic: () => mono,
      bootId: () => boot,
    )..add(const LoadStopwatch());
    blocs.add(bloc);
    return bloc;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 11, 19, 10);
    mono = Duration.zero;
    boot = 'boot-1';
  });

  /// The system restarts: new boot id, boot clock from 0.
  void reboot() {
    boot = 'boot-2';
    mono = Duration.zero;
  }

  tearDown(() async {
    for (final bloc in blocs) {
      await bloc.close();
    }
    blocs.clear();
  });

  test('starts fresh', () async {
    final bloc = open();
    await settle();
    expect(bloc.state, const StopwatchState());
  });

  test('keeps counting while the app is closed', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    await first.close();

    advance(const Duration(minutes: 3, seconds: 5));
    final reopened = open();
    await settle();

    expect(reopened.state.status, StopwatchStatus.running);
    expect(reopened.state.elapsed, const Duration(minutes: 3, seconds: 5));
  });

  test('a paused stopwatch stays paused at its time', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 10));
    first.add(StopStopwatch());
    await settle();
    await first.close();

    advance(const Duration(hours: 1));
    final reopened = open();
    await settle();

    expect(reopened.state.status, StopwatchStatus.stopped);
    expect(reopened.state.elapsed, const Duration(seconds: 10));
  });

  test('resume adds to the time counted before the pause', () async {
    final bloc = open();
    await settle();
    bloc.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 10));
    bloc.add(StopStopwatch());
    await settle();
    advance(const Duration(minutes: 5)); // paused: doesn't count
    bloc.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 2));
    bloc.add(LapStopwatch());
    await settle();

    expect(bloc.state.elapsed, const Duration(seconds: 12));
  });

  test('laps are kept across restarts', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 4));
    first.add(LapStopwatch());
    await settle();
    advance(const Duration(seconds: 6));
    first.add(LapStopwatch());
    await settle();
    await first.close();

    final reopened = open();
    await settle();

    final laps = reopened.state.laps;
    expect(laps.map((l) => l.lapNumber), [2, 1]);
    expect(laps.first.duration, const Duration(seconds: 6));
    expect(laps.first.totalTime, const Duration(seconds: 10));
    expect(laps.last.duration, const Duration(seconds: 4));
  });

  test('reset clears what was saved', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 30));
    first.add(ResetStopwatch());
    await settle();
    await first.close();

    final reopened = open();
    await settle();
    expect(reopened.state, const StopwatchState());
  });

  test('a clock change while running does not change the time', () async {
    final bloc = open();
    await settle();
    bloc.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 5));
    now = now.subtract(const Duration(minutes: 1)); // set back
    bloc.add(LapStopwatch());
    await settle();
    expect(bloc.state.elapsed, const Duration(seconds: 5));

    advance(const Duration(seconds: 3));
    now = now.add(const Duration(hours: 5)); // e.g. NTP sync after boot
    bloc.add(StopStopwatch());
    await settle();
    expect(bloc.state.elapsed, const Duration(seconds: 8));
  });

  test('a reboot resets a running stopwatch to 0, stopped', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 7));
    first.add(LapStopwatch());
    await settle();
    await first.close();

    advance(const Duration(minutes: 2));
    reboot();
    final reopened = open();
    await settle();
    expect(reopened.state, const StopwatchState());
    await reopened.close();

    // Cleared, not just hidden.
    final again = open();
    await settle();
    expect(again.state, const StopwatchState());
  });

  test('a reboot resets a paused stopwatch too', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    advance(const Duration(seconds: 10));
    first.add(StopStopwatch());
    await settle();
    await first.close();

    reboot();
    final reopened = open();
    await settle();
    expect(reopened.state, const StopwatchState());
  });

  test('reopened in the same boot, counts by the boot clock', () async {
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    await first.close();

    mono += const Duration(seconds: 10);
    now = now.add(const Duration(hours: 5)); // e.g. NTP sync while closed
    final reopened = open();
    await settle();
    expect(reopened.state.status, StopwatchStatus.running);
    expect(reopened.state.elapsed, const Duration(seconds: 10));
  });

  test('without a boot id, restores from the wall clock', () async {
    boot = null;
    final first = open();
    await settle();
    first.add(StartStopwatch());
    await settle();
    await first.close();

    reboot();
    boot = null;
    now = now.add(const Duration(seconds: 20));
    final reopened = open();
    await settle();
    expect(reopened.state.status, StopwatchStatus.running);
    expect(reopened.state.elapsed, const Duration(seconds: 20));
  });

  test(
    'without a boot id, a clock set back never shows negative time',
    () async {
      boot = null;
      final first = open();
      await settle();
      first.add(StartStopwatch());
      await settle();
      await first.close();

      now = now.subtract(const Duration(minutes: 1));
      final reopened = open();
      await settle();
      expect(reopened.state.elapsed, Duration.zero);
    },
  );
}
