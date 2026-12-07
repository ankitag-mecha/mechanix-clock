import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_clock/features/world_clock/bloc/world_clock_bloc.dart';
import 'package:mechanix_clock/features/world_clock/bloc/world_clock_state.dart';
import 'package:mechanix_clock/features/world_clock/presentation/screens/world_clock_screen.dart';
import 'package:mechanix_clock/features/world_clock/presentation/widgets/add_city_sheet.dart';
import 'package:mechanix_clock/features/world_clock/presentation/widgets/world_clock_item.dart';

import '../helpers/finders.dart';
import '../helpers/selectors.dart';
import '../helpers/waits.dart';
import 'base_robot.dart';

/// One city row as shown: "Tokyo" · "Today, UTC +9" · "9:05 PM".
typedef ClockRow = ({String city, String info, String time});

/// Page object for the World clock tab (lib/features/world_clock).
/// Open the tab first: AppRobot.openTab(ClockTab.worldClock).
///
/// * LIST: one row per added city; swipe left to delete; + adds a city.
/// * ADD SHEET: search field and every city A–Z; tap a city to add it
///   (the sheet then closes).
class WorldClockRobot extends BaseRobot {
  WorldClockRobot(super.tester);

  // ===========================================================================
  // Finders
  // ===========================================================================

  Finder get addButton => find.byKey(WorldClockKeys.addCity);
  Finder get sheet => find.byType(AddCitySheet);
  Finder get searchField => find.byKey(WorldClockKeys.search);
  Finder get rows => find.byType(WorldClockItem);
  Finder get noCitiesFound => find.text(Texts.noCitiesFound);

  /// The editable text inside the search bar.
  Finder get _searchInput =>
      find.descendant(of: searchField, matching: find.byType(EditableText));

  /// × in the search bar (only shown while something is typed).
  Finder get clearSearchButton =>
      find.descendant(of: searchField, matching: findAsset('cancel.png'));

  /// A city in the add sheet (only built when on screen: search first).
  Finder cityTile(String city) => find.byKey(WorldClockKeys.cityTile(city));

  /// The row for [city] in the list.
  Finder row(String city) => find.byWidgetPredicate(
        (w) => w is WorldClockItem && w.clock.cityName == city,
        description: 'world clock row "$city"',
      );

  // ===========================================================================
  // Reading the screen
  // ===========================================================================

  bool get sheetOpen => sheet.evaluate().isNotEmpty;

  static final _timePattern = RegExp(r'^\d{1,2}:\d{2} (AM|PM)$');
  static final _infoPattern = RegExp(r'^(Today|Tomorrow|Yesterday), UTC ');

  /// City rows top to bottom, read from the texts on screen.
  List<ClockRow> get clocks => [
        for (final e in rows.evaluate()) _readRow(e),
      ];

  ClockRow clockFor(String city) {
    final matches = clocks.where((c) => c.city == city).toList();
    expect(matches.length, 1, reason: 'Expected one row for "$city"');
    return matches.single;
  }

  /// Cities listed in the add sheet, top to bottom (only those built,
  /// i.e. on or near the screen).
  List<String> get sheetCities => [
        for (final e in find
            .descendant(of: sheet, matching: find.byWidgetPredicate(_isTile))
            .evaluate())
          _cityFromKey(e.widget.key!),
      ];

  ClockRow _readRow(Element row) {
    final texts = <String>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && w.data != null) texts.add(w.data!);
      e.visitChildren(visit);
    }

    row.visitChildren(visit);
    final city = (row.widget as WorldClockItem).clock.cityName;
    String pick(RegExp p, String what) => texts.firstWhere(p.hasMatch,
        orElse: () => fail('Row "$city" shows no $what. Texts: $texts'));
    expect(texts, contains(city), reason: 'Row should show the city name');
    return (
      city: city,
      info: pick(_infoPattern, 'day/offset text'),
      time: pick(_timePattern, 'h:mm AM/PM time'),
    );
  }

  /// Cities the app has saved (its own state). Used only to WAIT for an add
  /// or delete to finish: the app saves to storage before it redraws, and a
  /// new row may be below the screen where it is not built.
  List<String> get _savedCities {
    final context = tester.element(find.byType(WorldClockScreen));
    final state = context.read<WorldClockBloc>().state;
    return state is WorldClockLoaded
        ? [for (final c in state.clocks) c.cityName]
        : const [];
  }

  static bool _isTile(Widget w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('add_city_tile_');

  static String _cityFromKey(Key key) => (key as ValueKey<String>)
      .value
      .substring('add_city_tile_'.length)
      .replaceAll('_', ' ');

  // ===========================================================================
  // Actions
  // ===========================================================================

  /// + : opens the add-city sheet.
  Future<void> openAddSheet() async {
    await tapUntil(addButton, () => sheetOpen, what: 'add-city sheet to open');
    await tester.settle(); // sheet slide-in
  }

  /// Types [query] into the sheet's search field.
  Future<void> search(String query) async {
    await tester.enterText(_searchInput, query);
    await tester.settle();
  }

  /// × in the search field.
  Future<void> clearSearch() async {
    await tapUntil(clearSearchButton, () => clearSearchButton.evaluate().isEmpty,
        what: 'search to clear');
    await tester.settle();
  }

  /// Taps [city] in the sheet (search for it first so it is on screen).
  /// Done when the sheet has closed and the app has saved the city.
  Future<void> pickCity(String city) async {
    await tapUntil(cityTile(city),
        () => !sheetOpen && _savedCities.contains(city),
        what: 'sheet to close and "$city" to be saved');
    await tester.settle();
  }

  /// The city list's scroll view. Dragging here (its middle is always on
  /// screen) is reliable; the first row can sit half under the app bar.
  Finder get _listScrollable => find
      .descendant(
          of: find.byType(WorldClockScreen),
          matching: find.byType(Scrollable))
      .first;

  /// Scrolls the list down until [city]'s row is built and on screen.
  Future<void> scrollToCity(String city) async {
    await tester.scrollUntilVisible(row(city), 150,
        scrollable: _listScrollable);
    await tester.settle();
  }

  /// Opens the sheet, searches for [city] and adds it.
  Future<void> addCity(String city) async {
    await openAddSheet();
    await search(city);
    await pickCity(city);
  }

  /// Swipes [city]'s row left and taps delete.
  Future<void> deleteCity(String city) async {
    final id = tester.widget<WorldClockItem>(row(city)).clock.id;
    await swipeLeft(row(city));
    await tapUntil(find.byKey(WorldClockKeys.delete(id)),
        () => row(city).evaluate().isEmpty,
        what: '"$city" to be deleted');
    await tester.settle();
  }

  // ===========================================================================
  // Assertions
  // ===========================================================================

  void expectEmptyState() {
    expect(rows, findsNothing, reason: 'No city rows');
    expect(find.text(Texts.noClocks), findsOneWidget);
    expect(find.text(Texts.tapToAddCities), findsOneWidget);
  }

  /// Cities in the list, in order.
  void expectCities(List<String> cities) =>
      expect(clocks.map((c) => c.city).toList(), cities);
}
