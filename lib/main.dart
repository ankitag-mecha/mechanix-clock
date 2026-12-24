import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_clock/core/services/clockd_client.dart';
import 'package:mechanix_clock/core/utils/system_alarm_service.dart';
import 'package:mechanix_clock/features/alarm/data/repository/alarm_repository.dart';
import 'package:mechanix_clock/features/world_clock/bloc/world_clock_bloc.dart';
import 'package:mechanix_clock/features/world_clock/data/repository/world_clock_repository.dart';
import 'package:mechanix_clock/l10n/app_localizations.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:widgets/widgets.dart';

import 'features/alarm/bloc/alarm_bloc.dart';
import 'features/alarm/bloc/alarm_event.dart';
import 'features/navigation/presentation/screens/main_navigation_container.dart';
import 'features/stopwatch/bloc/stopwatch_bloc.dart';
import 'features/stopwatch/bloc/stopwatch_event.dart';
import 'features/timer/bloc/timer_bloc.dart';
import 'features/timer/bloc/timer_event.dart';
import 'features/timer/data/repository/timer_repository.dart';
import 'features/world_clock/bloc/world_clock_event.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();

  // mxclockd stores, schedules and rings alarms and timers (started by D-Bus
  // activation); the app has no ringing UI of its own.
  final clockd = ClockdClient()..start();

  runApp(buildApp(clockd));
}

/// Wires the repositories, services and widget tree over [clockd]. Shared by
/// [main] and the integration tests so both build the app the same way. The
/// caller owns [clockd] (start/dispose) and loads the timezone data.
MechanixClockApp buildApp(ClockdClient clockd) {
  final systemAlarmService = SystemAlarmService(client: clockd);
  _configureLocalTimezone(systemAlarmService);

  return MechanixClockApp(
    repository: AlarmRepository(client: clockd),
    timerRepository: TimerRepository(),
    worldClockRepository: WorldClockRepository(),
    systemAlarmService: systemAlarmService,
  );
}

void _configureLocalTimezone(SystemAlarmService systemAlarmService) {
  final timezoneName = systemAlarmService.getTimezoneSync();

  try {
    tz.setLocalLocation(tz.getLocation(timezoneName));
  } catch (_) {
    tz.setLocalLocation(tz.UTC);
  }
}

class MechanixClockApp extends StatelessWidget {
  final AlarmRepository repository;
  final TimerRepository timerRepository;
  final WorldClockRepository worldClockRepository;
  final SystemAlarmService systemAlarmService;

  const MechanixClockApp({
    super.key,
    required this.repository,
    required this.timerRepository,
    required this.worldClockRepository,
    required this.systemAlarmService,
  });

  @override
  Widget build(BuildContext context) {
    return MechanixTheme(
      builder: (context, theme, child) {
        final darkTheme = theme.dark;
        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (context) =>
                  AlarmBloc(repository: repository)..add(const LoadAlarms()),
            ),
            BlocProvider(
              create: (context) => StopwatchBloc()..add(const LoadStopwatch()),
            ),
            BlocProvider(
              create: (context) => TimerBloc(
                repository: timerRepository,
                systemAlarmService: systemAlarmService,
              )..add(LoadTimerPresets()),
            ),
            BlocProvider(
              create: (context) =>
                  WorldClockBloc(repository: worldClockRepository)
                    ..add(LoadWorldClocks()),
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'Mechanix Clock',
            theme: darkTheme,
            darkTheme: darkTheme,
            themeMode: theme.mode,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MainNavigationContainer(),
          ),
        );
      },
    );
  }
}