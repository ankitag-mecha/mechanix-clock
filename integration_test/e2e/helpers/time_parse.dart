/// Parses clock-style display text into a Duration, so tests can compare
/// times ("did it advance?", "is it within 0.3 s?") instead of exact strings.
///
///   "02:00"        mm:ss        timer preset
///   "00:04:32"     hh:mm:ss     running timer
///   "00:42.18"     mm:ss.cc     stopwatch
///   "01:02:15.42"  hh:mm:ss.cc  stopwatch over 1 hour
Duration parseClockText(String text) {
  final match = RegExp(r'^(?:(\d+):)?(\d{1,2}):(\d{2})(?:\.(\d{2}))?$')
      .firstMatch(text.trim());
  if (match == null) {
    throw FormatException('Not a clock value', text);
  }
  int part(int i) => int.parse(match.group(i) ?? '0');
  return Duration(
    hours: part(1),
    minutes: part(2),
    seconds: part(3),
    milliseconds: part(4) * 10,
  );
}
