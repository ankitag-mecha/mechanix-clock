/// Expected world clock values, computed independently of the app.
///
/// Uses only cities WITHOUT daylight saving, so the right answer is simply
/// "UTC now + a fixed offset". The app uses the timezone database; if both
/// agree, the app is right. (Cities with daylight saving are left out on
/// purpose: checking them would mean copying the app's own logic.)
library;

/// City name (as in the app's list) → its fixed UTC offset.
const fixedOffsetCities = <String, Duration>{
  'Tokyo': Duration(hours: 9),
  'Kolkata': Duration(hours: 5, minutes: 30),
  'Kathmandu': Duration(hours: 5, minutes: 45),
  'Honolulu': Duration(hours: -10),
};

/// Offset as the app writes it: "UTC +9", "UTC +5:30", "UTC -10".
String offsetLabel(Duration offset) {
  final sign = offset.isNegative ? '-' : '+';
  final hours = offset.inHours.abs();
  final minutes = offset.inMinutes.remainder(60).abs();
  return minutes == 0
      ? 'UTC $sign$hours'
      : 'UTC $sign$hours:${minutes.toString().padLeft(2, '0')}';
}

/// Wall-clock time in a city at [utc]: e.g. 9:05 PM.
DateTime cityTime(Duration offset, DateTime utc) => utc.add(offset);

/// Time as the app shows it: "9:05 PM" (12-hour, no leading zero).
String clockLabel(DateTime t) {
  final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  return '$hour12:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "Today" / "Tomorrow" / "Yesterday": the city's date compared with the
/// date on this device, at the moment [utc].
String dayLabel(Duration offset, DateTime utc) {
  final city = cityTime(offset, utc);
  final local = utc.toLocal();
  final days = DateTime.utc(city.year, city.month, city.day)
      .difference(DateTime.utc(local.year, local.month, local.day))
      .inDays;
  if (days >= 1) return 'Tomorrow';
  if (days <= -1) return 'Yesterday';
  return 'Today';
}

/// Values the app may correctly show for [offset] right now. The screen
/// redraws on the minute, so one minute either side is also accepted.
({Set<String> times, Set<String> infos}) acceptableNow(Duration offset) {
  final now = DateTime.now().toUtc();
  final moments = [
    now.subtract(const Duration(minutes: 1)),
    now,
    now.add(const Duration(minutes: 1)),
  ];
  return (
    times: {for (final m in moments) clockLabel(cityTime(offset, m))},
    infos: {
      for (final m in moments) '${dayLabel(offset, m)}, ${offsetLabel(offset)}'
    },
  );
}
