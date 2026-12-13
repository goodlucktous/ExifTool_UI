// Formats and moves date/time values the way ExifTool does.
//
// ExifTool stores EXIF date/time tags as plain local time without a time
// zone, e.g. `2024:01:15 10:30:00`. With `-n` it also prints file system
// dates in that format, followed by the local offset (`+08:00`).

String _two(int value) => value.toString().padLeft(2, '0');
String _four(int value) => value.toString().padLeft(4, '0');

/// `2024:01:15 10:30:00`, as written to and read from ExifTool.
String formatExifDate(DateTime time) =>
    '${_four(time.year)}:${_two(time.month)}:${_two(time.day)} '
    '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';

/// `2024-01-15 10:30:00`, for tables and messages in the app.
String formatDisplayDate(DateTime time) =>
    '${_four(time.year)}-${_two(time.month)}-${_two(time.day)} '
    '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';

final _datePattern = RegExp(
  r'^(\d{4})[:-](\d{1,2})[:-](\d{1,2})[ T](\d{1,2}):(\d{1,2})(?::(\d{1,2}))?',
);

/// Parses the date/time strings ExifTool prints with `-n`.
///
/// Returns null for anything else, such as the plain numbers some video
/// formats store, so that callers can show the raw value instead.
DateTime? tryParseExifDate(Object? value) {
  if (value is! String) return null;
  final match = _datePattern.firstMatch(value.trim());
  if (match == null) return null;
  final parts = [
    for (var group = 1; group <= 6; group++) int.tryParse(match.group(group) ?? '') ?? 0,
  ];
  if (parts[1] < 1 || parts[1] > 12 || parts[2] > 31) return null;
  return DateTime(parts[0], parts[1], parts[2], parts[3], parts[4], parts[5]);
}

/// Parses a date/time typed by the user: `2024-01-15 10:30:00`,
/// `2024:01:15 10:30`, `2024/01/15`, or a time only for today.
DateTime? tryParseUserDate(String text, {DateTime? now}) {
  final cleaned = text.trim().replaceAll('/', '-').replaceAll(':', '-');
  if (cleaned.isEmpty) return null;
  final match = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T-](\d{1,2})-(\d{1,2})(?:-(\d{1,2}))?)?$',
  ).firstMatch(cleaned);
  if (match != null) {
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.tryParse(match.group(4) ?? '') ?? 0;
    final minute = int.tryParse(match.group(5) ?? '') ?? 0;
    final second = int.tryParse(match.group(6) ?? '') ?? 0;
    if (month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59 || second > 59) {
      return null;
    }
    final value = DateTime(year, month, day, hour, minute, second);
    // 31 February would silently turn into 2 March; that is a typo, not a date.
    if (value.year != year || value.month != month || value.day != day) return null;
    return value;
  }
  final timeOnly = RegExp(r'^(\d{1,2})-(\d{1,2})(?:-(\d{1,2}))?$').firstMatch(cleaned);
  if (timeOnly != null) {
    final today = now ?? DateTime.now();
    final hour = int.parse(timeOnly.group(1)!);
    final minute = int.parse(timeOnly.group(2)!);
    final second = int.tryParse(timeOnly.group(3) ?? '') ?? 0;
    if (hour > 23 || minute > 59 || second > 59) return null;
    return DateTime(today.year, today.month, today.day, hour, minute, second);
  }
  return null;
}

/// The local time zone offset the way ExifTool writes it, e.g. `+08:00`.
String localOffsetString([DateTime? at]) {
  final offset = (at ?? DateTime.now()).timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  return '$sign${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
}

/// How far to move a date: each component is added on its own, so "1 month"
/// stays one month even where months have different lengths.
class DateShift {
  const DateShift({
    this.years = 0,
    this.months = 0,
    this.days = 0,
    this.hours = 0,
    this.minutes = 0,
    this.seconds = 0,
    this.backwards = false,
  });

  final int years;
  final int months;
  final int days;
  final int hours;
  final int minutes;
  final int seconds;
  final bool backwards;

  bool get isZero =>
      years == 0 && months == 0 && days == 0 && hours == 0 && minutes == 0 && seconds == 0;

  /// The value part of the assignment, e.g. `1:2:3 4:5:6`.
  String get value =>
      '${_abs(years)}:${_abs(months)}:${_abs(days)} '
      '${_abs(hours)}:${_abs(minutes)}:${_abs(seconds)}';

  static int _abs(int value) => value.abs();

  /// The assignment for [tag], e.g. `-AllDates+=1:2:3 4:5:6`.
  String assignment(String tag) => '-$tag${backwards ? '-' : '+'}=$value';

  int get _sign => backwards ? -1 : 1;

  /// Moves [time] by this shift.
  ///
  /// This mirrors ExifTool: components are moved one by one and overflow is
  /// carried into the next larger unit by the real calendar. Constructing a
  /// [DateTime] with out-of-range fields does exactly that, so the result
  /// matches what ExifTool writes (checked by integration tests).
  DateTime apply(DateTime time) => DateTime(
    time.year + _sign * years,
    time.month + _sign * months,
    time.day + _sign * days,
    time.hour + _sign * hours,
    time.minute + _sign * minutes,
    time.second + _sign * seconds,
  );
}

/// ExifTool refuses years outside 1..9999.
bool isWritableExifYear(int year) => year >= 1 && year <= 9999;
