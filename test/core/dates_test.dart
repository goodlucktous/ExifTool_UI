import 'package:exiftool_ui/core/dates.dart';
import 'package:exiftool_ui/ops/verify.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExifTool date text', () {
    test('formats the way ExifTool stores it', () {
      expect(formatExifDate(DateTime(2024, 1, 5, 9, 7, 3)), '2024:01:05 09:07:03');
    });

    test('reads the values ExifTool prints with -n', () {
      final value = tryParseExifDate('2024:01:15 10:30:00');
      expect(value, DateTime(2024, 1, 15, 10, 30));
      expect(tryParseExifDate('2024:01:15 10:30:00+08:00'), value);
      expect(tryParseExifDate('2024-01-15T10:30:00Z'), value);
    });

    test('refuses what is not a date', () {
      expect(tryParseExifDate(1719350400), isNull);
      expect(tryParseExifDate('2024:13:01 00:00:00'), isNull);
      expect(tryParseExifDate('2024:01:32 00:00:00'), isNull);
      expect(tryParseExifDate(''), isNull);
      expect(tryParseExifDate(null), isNull);
    });
  });

  group('date typed by the user', () {
    final noon = DateTime(2024, 6, 1, 12);
    test('accepts the usual spellings', () {
      final expected = DateTime(2024, 1, 15, 10, 30);
      expect(tryParseUserDate('2024-01-15 10:30', now: noon), expected);
      expect(tryParseUserDate('2024:01:15 10:30:00', now: noon), expected);
      expect(tryParseUserDate('2024/01/15 10:30:00', now: noon), expected);
      expect(tryParseUserDate('2024-01-15', now: noon), DateTime(2024, 1, 15));
      expect(tryParseUserDate('10:30', now: noon), DateTime(2024, 6, 1, 10, 30));
    });

    test('refuses impossible dates instead of guessing', () {
      expect(tryParseUserDate('2024-13-01', now: noon), isNull);
      expect(tryParseUserDate('2024-02-31', now: noon), isNull);
      expect(tryParseUserDate('2023-02-29', now: noon), isNull);
      expect(tryParseUserDate('2024-02-29', now: noon), DateTime(2024, 2, 29));
      expect(tryParseUserDate('25:00', now: noon), isNull);
      expect(tryParseUserDate('next tuesday', now: noon), isNull);
    });
  });

  group('DateShift.apply', () {
    test('moves each part on its own', () {
      final start = DateTime(2024, 1, 15, 10, 0, 0);
      expect(
        const DateShift(years: 1, months: 2, days: 3, hours: 4, minutes: 5, seconds: 6).apply(start),
        DateTime(2025, 3, 18, 14, 5, 6),
      );
    });

    test('carries overflow into the next unit', () {
      expect(const DateShift(days: 20).apply(DateTime(2024, 1, 15)), DateTime(2024, 2, 4));
      expect(const DateShift(hours: 14).apply(DateTime(2024, 1, 15, 12)), DateTime(2024, 1, 16, 2));
      expect(
        const DateShift(seconds: 1, backwards: true).apply(DateTime(2024, 3, 1, 0, 0, 0)),
        DateTime(2024, 2, 29, 23, 59, 59),
      );
    });

    test('a month stays a month at the end of a month', () {
      expect(const DateShift(months: 1).apply(DateTime(2024, 1, 31)), DateTime(2024, 3, 2));
      expect(const DateShift(months: 1).apply(DateTime(2023, 1, 31)), DateTime(2023, 3, 3));
      expect(
        const DateShift(months: 1, backwards: true).apply(DateTime(2024, 3, 31)),
        DateTime(2024, 3, 2),
      );
    });

    test('builds the assignment ExifTool is given', () {
      const forward = DateShift(months: 1, days: 2);
      expect(forward.assignment('AllDates'), '-AllDates+=0:1:2 0:0:0');
      const backward = DateShift(hours: 3, backwards: true);
      expect(backward.assignment('DateTimeOriginal'), '-DateTimeOriginal-=0:0:0 3:0:0');
      expect(const DateShift().isZero, isTrue);
    });
  });

  group('localOffsetString', () {
    test('has the form ExifTool writes', () {
      expect(localOffsetString(), matches(RegExp(r'^[+-]\d{2}:\d{2}$')));
    });
  });

  group('valueMatches', () {
    test('a null expectation means the tag must be gone', () {
      expect(valueMatches(null, null), isTrue);
      expect(valueMatches('x', null), isFalse);
      expect(valueMatches(null, 'x'), isFalse);
    });

    test('numbers match across spellings', () {
      expect(valueMatches(39.9042, '39.9042'), isTrue);
      expect(valueMatches(4, 4.0), isTrue);
      expect(valueMatches('39.904200', '39.9042'), isTrue);
      expect(valueMatches(4, 5), isFalse);
    });

    test('a file date with its time zone matches the plain date', () {
      expect(valueMatches('2024:01:15 10:30:00+08:00', '2024:01:15 10:30:00'), isTrue);
      expect(valueMatches('2024:01:15 10:31:00+08:00', '2024:01:15 10:30:00'), isFalse);
    });

    test('a value that is shorter than what was expected simply differs', () {
      expect(valueMatches('2024:01:15 10:30', '2024:01:15 10:30:00'), isFalse);
      expect(valueMatches('2024', '2024:01:15 10:30:00'), isFalse);
    });

    test('lists match however they are spaced', () {
      expect(valueMatches(['one', 'two'], 'one, two'), isTrue);
      expect(valueMatches(['one', 'two'], 'one,two'), isTrue);
      expect(valueMatches(['one'], 'one, two'), isFalse);
    });
  });
}
