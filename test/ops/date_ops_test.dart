import 'package:exiftool_ui/core/command.dart';
import 'package:exiftool_ui/core/dates.dart';
import 'package:exiftool_ui/core/model/file_entry.dart';
import 'package:exiftool_ui/ops/date_ops.dart';
import 'package:exiftool_ui/ops/plan.dart';
import 'package:exiftool_ui/ops/write_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const keep = WriteOptions();
  const overwrite = WriteOptions(backupMode: BackupMode.overwrite);

  FileEntry entry(String name, {DateTime? original, DateTime? fileModified}) => FileEntry(
    path: name,
  )
    ..dateOriginal = original
    ..fileModifyDate = fileModified;

  List<String> argsOf(OpPlan plan) => plan.commands.single.args;

  void expectArgs(OpPlan plan, List<String> expected) {
    expect(argsOf(plan), expected);
  }

  group('setDates', () {
    final files = [
      entry('C:/p/a.jpg', original: DateTime(2020, 1, 1)),
      entry('C:/p/b.jpg'),
    ];

    test('writes all three EXIF dates with -AllDates (notes, command 1)', () {
      final plan = setDates(files, DateTime(2024, 1, 15, 10, 30), write: keep);
      expectArgs(plan, ['-AllDates=2024:01:15 10:30:00', 'C:/p/a.jpg', 'C:/p/b.jpg']);
      expect(plan.expected['C:/p/a.jpg'], {
        'DateTimeOriginal': '2024:01:15 10:30:00',
        'CreateDate': '2024:01:15 10:30:00',
        'ModifyDate': '2024:01:15 10:30:00',
      });
      expect(plan.fileTimesChanged, isFalse);
    });

    test('writes the file dates too when asked (notes, command 3)', () {
      final plan = setDates(
        files,
        DateTime(2024, 1, 15, 10, 30),
        write: overwrite,
        setFileModifyTime: true,
        setFileCreateTime: true,
        canSetCreationTime: true,
      );
      expectArgs(plan, [
        '-overwrite_original',
        '-AllDates=2024:01:15 10:30:00',
        '-FileModifyDate=2024:01:15 10:30:00',
        '-FileCreateDate=2024:01:15 10:30:00',
        'C:/p/a.jpg',
        'C:/p/b.jpg',
      ]);
      expect(plan.fileTimesChanged, isTrue);
      expect(plan.expected['C:/p/a.jpg']!['FileCreateDate'], '2024:01:15 10:30:00');
    });

    test('leaves out the creation date where it cannot be set', () {
      final plan = setDates(
        files,
        DateTime(2024),
        write: keep,
        setFileModifyTime: true,
        setFileCreateTime: true,
        canSetCreationTime: false,
      );
      expect(argsOf(plan), isNot(contains('-FileCreateDate=2024:01:01 00:00:00')));
      expect(argsOf(plan), contains('-FileModifyDate=2024:01:01 00:00:00'));
      expect(plan.expected['C:/p/a.jpg']!.containsKey('FileCreateDate'), isFalse);
      expect(plan.changes.where((row) => row.field == '文件创建时间').every((row) => row.problem), isTrue);
    });

    test('writes one tag only when one is selected', () {
      final plan = setDates(
        files,
        DateTime(2024),
        write: keep,
        dateTags: DateTags.originalOnly,
      );
      expectArgs(plan, ['-DateTimeOriginal=2024:01:01 00:00:00', 'C:/p/a.jpg', 'C:/p/b.jpg']);
      expect(plan.expected['C:/p/a.jpg']!.keys, ['DateTimeOriginal']);
    });

    test('shows the old and the new value of every file', () {
      final plan = setDates(files, DateTime(2024), write: keep);
      final first = plan.changes.first;
      expect(first.before, '2020-01-01 00:00:00');
      expect(first.after, '2024-01-01 00:00:00');
      expect(plan.changes[3].before, '（无）');
    });
  });

  group('syncFileTimesFromExif', () {
    test('copies the shooting date onto the file dates (notes, command 2)', () {
      final files = [
        entry('C:/p/a.jpg', original: DateTime(2024, 1, 15, 10, 30), fileModified: DateTime(2026)),
        entry('C:/p/b.jpg'),
      ];
      final plan = syncFileTimesFromExif(files, write: keep, canSetCreationTime: true);
      expectArgs(plan, [
        '-FileModifyDate<DateTimeOriginal',
        '-FileCreateDate<DateTimeOriginal',
        'C:/p/a.jpg',
      ]);
      expect(plan.targets, ['C:/p/a.jpg']);
      expect(plan.expected['C:/p/a.jpg'], {
        'FileModifyDate': '2024:01:15 10:30:00',
        'FileCreateDate': '2024:01:15 10:30:00',
      });
      expect(plan.changes.first.before, '2026-01-01 00:00:00');
      expect(plan.changes.last.problem, isTrue);
      expect(plan.changes.last.after, contains('没有拍摄时间'));
    });

    test('only the modification date where the creation date cannot be set', () {
      final plan = syncFileTimesFromExif(
        [entry('a.jpg', original: DateTime(2024))],
        write: keep,
        canSetCreationTime: false,
      );
      expectArgs(plan, ['-FileModifyDate<DateTimeOriginal', 'a.jpg']);
    });
  });

  group('shiftDates', () {
    FileEntry withAllDates(String name, DateTime date) => entry(name, original: date)
      ..createDate = date
      ..modifyDate = date;

    test('a month is a month for every file, not only for the first', () {
      // A month on from January 31 is March 2: 31 days. A month on from
      // April 15 is May 15: 30 days. ExifTool's own shift, handed both
      // files at once, moves the second file by the 31 days it worked out
      // for the first, which lands on May 16.
      final files = [
        entry('a.jpg', original: DateTime(2024, 1, 31, 10)),
        entry('b.jpg', original: DateTime(2024, 4, 15, 10)),
      ];
      final plan = shiftDates(files, const DateShift(months: 1), write: overwrite);
      expectArgs(plan, [
        '-overwrite_original', '-DateTimeOriginal=2024:03:02 10:00:00', 'a.jpg', '-execute',
        '-overwrite_original', '-DateTimeOriginal=2024:05:15 10:00:00', 'b.jpg', '-execute',
      ]);
      expect(plan.expected['a.jpg'], {'DateTimeOriginal': '2024:03:02 10:00:00'});
      expect(plan.expected['b.jpg'], {'DateTimeOriginal': '2024:05:15 10:00:00'});
      expect(plan.changes[0].before, '2024-01-31 10:00:00');
      expect(plan.changes[0].after, '2024-03-02 10:00:00');
      expect(plan.changes[1].before, '2024-04-15 10:00:00');
      expect(plan.changes[1].after, '2024-05-15 10:00:00');
    });

    test('moves all three dates of a file that has them', () {
      final plan = shiftDates(
        [withAllDates('a.jpg', DateTime(2024, 1, 31, 10))],
        const DateShift(months: 1, backwards: true),
        write: overwrite,
      );
      expectArgs(plan, [
        '-overwrite_original',
        '-DateTimeOriginal=2023:12:31 10:00:00',
        '-CreateDate=2023:12:31 10:00:00',
        '-ModifyDate=2023:12:31 10:00:00',
        'a.jpg',
        '-execute',
      ]);
      expect(plan.changes, hasLength(3));
      expect(plan.changes.map((row) => row.field), ['拍摄时间', 'EXIF 创建时间', 'EXIF 修改时间']);
    });

    test('only moves the dates a file has', () {
      final onlyOriginal = entry('a.jpg', original: DateTime(2024));
      final all = withAllDates('b.jpg', DateTime(2024));
      final plan = shiftDates([onlyOriginal, all], const DateShift(days: 1), write: keep);
      final args = argsOf(plan);
      expect(args, containsAll(['-DateTimeOriginal=2024:01:02 00:00:00', '-CreateDate=2024:01:02 00:00:00']));
      expect(args.where((arg) => arg == '-execute'), hasLength(2));
      // a.jpg comes first and has the one date; b.jpg has all three.
      expect(args.takeWhile((arg) => arg != '-execute'), [
        '-DateTimeOriginal=2024:01:02 00:00:00',
        'a.jpg',
      ]);
      expect(plan.expected['b.jpg'], {
        'DateTimeOriginal': '2024:01:02 00:00:00',
        'CreateDate': '2024:01:02 00:00:00',
        'ModifyDate': '2024:01:02 00:00:00',
      });
      expect(plan.expected['a.jpg']!.keys, ['DateTimeOriginal']);
      expect(plan.changes, hasLength(4));
    });

    test('shows the shift the way it would be typed for a single file', () {
      final plan = shiftDates(
        [entry('a.jpg', original: DateTime(2024))],
        const DateShift(months: 1),
        write: keep,
      );
      expect(plan.commands.single.display.first, '-AllDates+=0:1:0 0:0:0');
      expect(plan.commands.single.display.last.toString(), 'a.jpg');
      // One file: the shift is exactly what would have been typed.
      expect(plan.note, isNull);
      // The shift itself is never handed to ExifTool.
      expect(argsOf(plan).any((arg) => arg.startsWith('-AllDates')), isFalse);
    });

    test('skips files without any date and says so', () {
      final plan = shiftDates([entry('a.jpg')], const DateShift(days: 1), write: keep);
      expect(plan.hasWork, isFalse);
      expect(plan.changes.single.problem, isTrue);
      expect(plan.expected, isEmpty);
    });

    test('skips a file whose moved date leaves the writable years', () {
      final plan = shiftDates(
        [entry('a.jpg', original: DateTime(9999, 12, 31))],
        const DateShift(days: 1),
        write: keep,
      );
      expect(plan.hasWork, isFalse);
      expect(plan.changes.single.after, contains('年份'));
    });
  });

  group('sequenceDates', () {
    test('gives every file its own time, ten seconds apart (notes, command 6)', () {
      final files = [entry('a.jpg'), entry('b.jpg'), entry('c.jpg')];
      final plan = sequenceDates(files, DateTime(2024, 1, 15, 10), const Duration(seconds: 10), write: keep);
      expectArgs(plan, [
        '-AllDates=2024:01:15 10:00:00', 'a.jpg', '-execute',
        '-AllDates=2024:01:15 10:00:10', 'b.jpg', '-execute',
        '-AllDates=2024:01:15 10:00:20', 'c.jpg', '-execute',
      ]);
      expect(plan.expected['c.jpg']!['DateTimeOriginal'], '2024:01:15 10:00:20');
      expect(plan.changes[2].field, '日期（第 3 个）');
    });

    test('a step of zero puts all files in one segment', () {
      final files = [entry('a.jpg'), entry('b.jpg')];
      final plan = sequenceDates(files, DateTime(2024), Duration.zero, write: overwrite);
      expectArgs(plan, ['-overwrite_original', '-AllDates=2024:01:01 00:00:00', 'a.jpg', 'b.jpg', '-execute']);
    });

    test('keeps the order the files were given in, also backwards', () {
      final files = [entry('a.jpg'), entry('b.jpg')];
      final plan = sequenceDates(files, DateTime(2024, 1, 15, 10), const Duration(seconds: -5), write: keep);
      expect(plan.expected['a.jpg']!['DateTimeOriginal'], '2024:01:15 10:00:00');
      expect(plan.expected['b.jpg']!['DateTimeOriginal'], '2024:01:15 09:59:55');
    });

    test('writes the file dates of every file as well', () {
      final plan = sequenceDates(
        [entry('a.jpg'), entry('b.jpg')],
        DateTime(2024, 1, 15, 10),
        const Duration(seconds: 10),
        write: keep,
        setFileModifyTime: true,
        setFileCreateTime: true,
        canSetCreationTime: true,
      );
      expectArgs(plan, [
        '-AllDates=2024:01:15 10:00:00', '-FileModifyDate=2024:01:15 10:00:00', '-FileCreateDate=2024:01:15 10:00:00',
        'a.jpg', '-execute',
        '-AllDates=2024:01:15 10:00:10', '-FileModifyDate=2024:01:15 10:00:10', '-FileCreateDate=2024:01:15 10:00:10',
        'b.jpg', '-execute',
      ]);
      expect(plan.expected['b.jpg'], {
        'DateTimeOriginal': '2024:01:15 10:00:10',
        'CreateDate': '2024:01:15 10:00:10',
        'ModifyDate': '2024:01:15 10:00:10',
        'FileModifyDate': '2024:01:15 10:00:10',
        'FileCreateDate': '2024:01:15 10:00:10',
      });
      expect(plan.fileTimesChanged, isTrue);
      expect(plan.changes.map((row) => row.field), containsAll(['文件修改时间', '文件创建时间']));
    });

    test('leaves out the file creation date where it cannot be set', () {
      final plan = sequenceDates(
        [entry('a.jpg')],
        DateTime(2024),
        const Duration(seconds: 10),
        write: keep,
        setFileModifyTime: true,
        setFileCreateTime: true,
        canSetCreationTime: false,
      );
      expect(argsOf(plan), contains('-FileModifyDate=2024:01:01 00:00:00'));
      expect(argsOf(plan).any((arg) => arg.startsWith('-FileCreateDate')), isFalse);
      expect(plan.expected['a.jpg']!.containsKey('FileCreateDate'), isFalse);
      expect(plan.changes.where((row) => row.field == '文件创建时间').single.problem, isTrue);
    });

    test('writes only the file dates when every EXIF tag is deselected', () {
      final plan = sequenceDates(
        [entry('a.jpg')],
        DateTime(2024),
        Duration.zero,
        write: keep,
        dateTags: const DateTags(dateOriginal: false, createDate: false, modifyDate: false),
        setFileModifyTime: true,
        canSetCreationTime: true,
      );
      expectArgs(plan, ['-FileModifyDate=2024:01:01 00:00:00', 'a.jpg', '-execute']);
      expect(plan.expected['a.jpg'], {'FileModifyDate': '2024:01:01 00:00:00'});
    });
  });

  group('datesFromFileNames', () {
    test('reads the usual date-and-time names', () {
      expect(dateFromFileName('IMG_20240115_103000.jpg', defaultFileNameDatePattern), DateTime(2024, 1, 15, 10, 30));
      expect(dateFromFileName('2024-01-15 10.30.45.jpg', defaultFileNameDatePattern), DateTime(2024, 1, 15, 10, 30, 45));
      expect(dateFromFileName('20240115.jpg', defaultFileNameDatePattern), DateTime(2024, 1, 15));
      expect(dateFromFileName('20241225123045.jpg', defaultFileNameDatePattern), DateTime(2024, 12, 25, 12, 30, 45));
    });

    test('does not take a number that is not a date', () {
      expect(dateFromFileName('IMG_0001.jpg', defaultFileNameDatePattern), isNull);
      expect(dateFromFileName('photo.jpg', defaultFileNameDatePattern), isNull);
    });

    test('takes the first run of digits that is a real date', () {
      // 1234_20 would be "year 1234, month 20": not a date, so the search goes on.
      expect(dateFromFileName('DSC_1234_20240115.jpg', defaultFileNameDatePattern), DateTime(2024, 1, 15));
      expect(dateFromFileName('IMG_001_20240115.jpg', defaultFileNameDatePattern), DateTime(2024, 1, 15));
    });

    test('gives each file its own segment and skips the rest', () {
      final files = [
        entry('C:/p/IMG_20240115_103000.jpg'),
        entry('C:/p/nothing.jpg'),
      ];
      final plan = datesFromFileNames(files, write: keep);
      expectArgs(plan, ['-AllDates=2024:01:15 10:30:00', 'C:/p/IMG_20240115_103000.jpg', '-execute']);
      expect(plan.targets, ['C:/p/IMG_20240115_103000.jpg']);
      expect(plan.changes.last.problem, isTrue);
    });
  });

  group('copyFileTimeToExif', () {
    test('takes the dates from the file modification time', () {
      final plan = copyFileTimeToExif(
        [entry('a.jpg', fileModified: DateTime(2023, 5, 6, 7, 8, 9))],
        write: keep,
      );
      expectArgs(plan, ['-AllDates<FileModifyDate', 'a.jpg']);
      expect(plan.expected['a.jpg']!['CreateDate'], '2023:05:06 07:08:09');
    });
  });

  group('OpPlan', () {
    test('a plan without files has nothing to do', () {
      final plan = OpPlan(title: 't', commands: const [], files: const ['a.jpg']);
      expect(plan.hasWork, isFalse);
    });

    test('refuses a file name with a line break', () {
      expect(
        () => setDates([entry('a\nb.jpg')], DateTime(2024), write: keep),
        throwsA(isA<ArgFormatException>()),
      );
    });
  });
}
