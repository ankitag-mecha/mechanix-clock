import 'package:flutter_test/flutter_test.dart' hide testWidgets;

import '../helpers/selectors.dart';
import '../helpers/test_app.dart';
import '../helpers/waits.dart';
import '../helpers/world_time.dart';
import '../robots/app_robot.dart';
import '../robots/world_clock_robot.dart';

/// Phase 3: World clock. See TEST_PLAN.md, section WC.
///
/// Times are checked only for cities without daylight saving (Tokyo,
/// Kolkata, Kathmandu, Honolulu): the right answer is UTC now + a fixed
/// offset, computed here without using the app's code (helpers/world_time).
void main() {
  initSuite();

  late AppRobot app;
  late WorldClockRobot wc;

  /// Fresh app (no cities), on the World clock tab.
  Future<void> start(WidgetTester tester) async {
    app = AppRobot(tester);
    wc = WorldClockRobot(tester);
    await app.launch();
    await app.openTab(ClockTab.worldClock);
  }

  // ===========================================================================
  // WC. ADDING CITIES
  // ===========================================================================
  group('World clock: adding cities', () {
    testWidgets('[WC1] Fresh install: empty state with a hint',
        tags: cleanState, (tester) async {
      await start(tester);
      wc.expectEmptyState();
    });

    testWidgets('[WC2] + opens the add sheet: search field, cities A–Z',
        (tester) async {
      await start(tester);
      await wc.openAddSheet();
      expect(wc.searchField, findsOneWidget);

      final shown = wc.sheetCities;
      expect(shown.length, greaterThanOrEqualTo(5),
          reason: 'Several cities should be listed: $shown');
      final sorted = [...shown]
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      expect(shown, sorted, reason: 'Cities should be A–Z');
    });

    testWidgets('[WC3] Tapping a city adds it and closes the sheet',
        (tester) async {
      await start(tester);
      await wc.addCity('Tokyo');
      expect(wc.sheetOpen, isFalse);
      wc.expectCities(['Tokyo']);
      expect(find.text(Texts.noClocks), findsNothing);
    });

    testWidgets('[WC4] Cities are listed in the order they were added',
        (tester) async {
      await start(tester);
      for (final city in ['Tokyo', 'Honolulu', 'Kolkata']) {
        await wc.addCity(city);
      }
      wc.expectCities(['Tokyo', 'Honolulu', 'Kolkata']);
    });

    testWidgets('[WC5] Adding the same city twice lists it once',
        (tester) async {
      await start(tester);
      await wc.addCity('Tokyo');
      await wc.openAddSheet();
      await wc.search('Tokyo');
      await tester.tap(wc.cityTile('Tokyo'));
      await tester.pumpUntil(() => !wc.sheetOpen, what: 'sheet to close');
      await tester.settle();
      wc.expectCities(['Tokyo']);
    });
  });

  // ===========================================================================
  // WC. TIME, DAY AND OFFSET
  // ===========================================================================
  group('World clock: time, day and offset', () {
    testWidgets('[WC6] Each city shows its UTC offset and day '
        '(Today/Tomorrow/Yesterday)', (tester) async {
      await start(tester);
      for (final city in fixedOffsetCities.keys) {
        await wc.addCity(city);
      }
      for (final MapEntry(key: city, value: offset)
          in fixedOffsetCities.entries) {
        final shown = wc.clockFor(city).info;
        expect(acceptableNow(offset).infos, contains(shown),
            reason: '$city shows "$shown", expected '
                '"<day>, ${offsetLabel(offset)}"');
      }
    });

    testWidgets('[WC7] Each city shows the right time (UTC + offset, ±1 min)',
        (tester) async {
      await start(tester);
      for (final city in fixedOffsetCities.keys) {
        await wc.addCity(city);
      }
      for (final MapEntry(key: city, value: offset)
          in fixedOffsetCities.entries) {
        final shown = wc.clockFor(city).time;
        final ok = acceptableNow(offset).times;
        expect(ok, contains(shown),
            reason: '$city shows $shown, expected one of $ok');
      }
    });

    testWidgets('[WC8] Times update when the minute changes', tags: slow,
        (tester) async {
      await start(tester);
      await wc.addCity('Tokyo');
      final before = wc.clockFor('Tokyo').time;

      final minute = DateTime.now().minute;
      await tester.pumpUntil(() => DateTime.now().minute != minute,
          what: 'the next minute', timeout: const Duration(seconds: 65));
      await tester.pumpFor(const Duration(seconds: 2)); // app redraws on the minute

      final after = wc.clockFor('Tokyo').time;
      expect(after, isNot(before), reason: 'Time should move on');
      expect(acceptableNow(fixedOffsetCities['Tokyo']!).times, contains(after));
    });
  });

  // ===========================================================================
  // WC. SEARCH
  // ===========================================================================
  group('World clock: search', () {
    testWidgets('[WC9] Search by city name, ignoring case: "toKYo" → Tokyo',
        (tester) async {
      await start(tester);
      await wc.openAddSheet();
      await wc.search('toKYo');
      expect(wc.sheetCities, ['Tokyo']);
    });

    testWidgets('[WC10] Search by country: "india" → only Indian cities',
        (tester) async {
      await start(tester);
      await wc.openAddSheet();
      await wc.search('india');
      final shown = wc.sheetCities;
      expect(shown, containsAll(['Kolkata', 'Mumbai', 'New Delhi']));
      expect(shown, isNot(contains('Tokyo')));
    });

    testWidgets('[WC11] No match shows "No cities found"', (tester) async {
      await start(tester);
      await wc.openAddSheet();
      await wc.search('zzqx');
      expect(wc.noCitiesFound, findsOneWidget);
      expect(wc.sheetCities, isEmpty);
    });

    testWidgets('[WC12] × clears the search and the full list returns',
        (tester) async {
      await start(tester);
      await wc.openAddSheet();
      final fullStart = wc.sheetCities;
      await wc.search('tokyo');
      await wc.clearSearch();
      expect(wc.sheetCities, fullStart);
    });

    testWidgets('[WC13] Search by UTC offset: "+5:30" finds Kolkata',
        tags: assumption, (tester) async {
      // Design W06: "filters by name or UTC offset". The app today searches
      // name and country only, so this is expected to fail until built.
      await start(tester);
      await wc.openAddSheet();
      await wc.search('+5:30');
      expect(wc.sheetCities, contains('Kolkata'));
    });
  });

  // ===========================================================================
  // WC. DELETE AND RESTORE
  // ===========================================================================
  group('World clock: delete and restore', () {
    testWidgets('[WC14] Swipe left + delete removes the city (no confirmation)',
        (tester) async {
      await start(tester);
      await wc.addCity('Tokyo');
      await wc.addCity('Honolulu');
      await wc.deleteCity('Tokyo');
      wc.expectCities(['Honolulu']);
    });

    testWidgets('[WC15] Deleting the last city shows the empty state again',
        (tester) async {
      await start(tester);
      await wc.addCity('Tokyo');
      await wc.deleteCity('Tokyo');
      wc.expectEmptyState();
    });

    testWidgets('[WC16] Cities survive a restart, in the same order; '
        'deleted ones stay deleted', (tester) async {
      await start(tester);
      for (final city in ['Tokyo', 'Kathmandu', 'Honolulu']) {
        await wc.addCity(city);
      }
      await wc.deleteCity('Kathmandu');

      await app.relaunch();
      app.expectOnTab(ClockTab.worldClock);
      await tester.pumpUntilFound(wc.row('Honolulu'));
      wc.expectCities(['Tokyo', 'Honolulu']);
    });

    testWidgets('[WC17] 10 cities: the list scrolls, no errors',
        (tester) async {
      await start(tester);
      const cities = [
        'Tokyo', 'Kolkata', 'Kathmandu', 'Honolulu', 'London',
        'New York', 'Dubai', 'Singapore', 'Seoul', 'Lima',
      ];
      for (final city in cities) {
        await wc.addCity(city);
      }
      wc.expectNoFrameworkErrors();

      await wc.scrollToCity('Lima'); // the last one, below the screen
      expect(wc.row('Lima'), findsOneWidget);
      wc.expectNoFrameworkErrors();
    });
  });
}
