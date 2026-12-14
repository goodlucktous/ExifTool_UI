import 'dart:io';

import 'package:exiftool_ui/core/command.dart';
import 'package:exiftool_ui/core/dates.dart';
import 'package:exiftool_ui/core/exiftool.dart';
import 'package:exiftool_ui/core/exiftool_locator.dart';
import 'package:exiftool_ui/core/file_service.dart';
import 'package:exiftool_ui/core/model/file_entry.dart';
import 'package:exiftool_ui/core/paths.dart';
import 'package:exiftool_ui/core/process_runner.dart';
import 'package:exiftool_ui/ops/backup_ops.dart';
import 'package:exiftool_ui/ops/date_ops.dart';
import 'package:exiftool_ui/ops/export_op.dart';
import 'package:exiftool_ui/ops/extract_op.dart';
import 'package:exiftool_ui/ops/gps_ops.dart';
import 'package:exiftool_ui/ops/rename_op.dart';
import 'package:exiftool_ui/ops/runner.dart';
import 'package:exiftool_ui/ops/strip_copy_ops.dart';
import 'package:exiftool_ui/ops/tag_ops.dart';
import 'package:exiftool_ui/ops/verify.dart';
import 'package:exiftool_ui/ops/write_options.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/helpers.dart';

/// Runs every operation against the real ExifTool, in a temporary folder.
///
/// Skipped when no ExifTool can be found.
void main() {
  ExifTool? exiftool;
  late Sandbox box;
  late FileService service;
  late OperationRunner runner;

  const overwrite = WriteOptions(backupMode: BackupMode.overwrite);
  const keep = WriteOptions();
  final creationTime = WriteOptions.canSetCreationTime;

  setUpAll(() async => exiftool = await findExifTool());
  tearDownAll(() async => exiftool?.dispose());

  setUp(() async {
    if (exiftool == null) return;
    box = await Sandbox.create();
    service = FileService(exiftool!);
    runner = OperationRunner(exiftool!, service);
  });

  tearDown(() async => box.dispose());

  Future<List<FileEntry>> entriesOf(List<String> paths) async {
    final entries = await service.load(paths);
    for (final entry in entries) {
      entry.hasBackup = File(backupPathOf(entry.path)).existsSync();
    }
    return entries;
  }

  Future<Map<String, dynamic>> tagsOf(String path) async =>
      (await service.readTags([path]))[pathKey(path)] ?? const {};

  Future<void> expectOk(OpOutcome outcome, [int count = 1]) async {
    expect(outcome.error, isNull, reason: outcome.summary);
    final problems = outcome.outcomes.where((item) => item.isProblem).toList();
    expect(problems, isEmpty, reason: problems.map((item) => '${p.basename(item.path)}: ${item.detail}').join('\n'));
    expect(outcome.outcomes, hasLength(count));
  }

  group('reading', () {
    test('reads tags through the long-lived process', () async {
      final file = box.image('IMG_0001.jpg');
      final objects = await exiftool!.readJson([file]);
      expect(objects.single['SourceFile'], isNotNull);
      expect(tagValue(objects.single, 'ImageWidth'), 64);
      expect(tagValue(objects.single, 'ImageHeight'), 48);
      expect(tagValue(objects.single, 'FileType'), 'JPEG');
    });

    test('handles Chinese names, spaces, emoji and leading dashes', () async {
      final names = ['测试 照片.jpg', 'a & b.jpg', 'emoji 😀.jpg', '-dash.jpg', '#hash.jpg', '(1).jpg'];
      final paths = box.images(names);
      final objects = await exiftool!.readJson(paths, tags: ['FileName']);
      final byPath = indexByPath(objects);
      for (final path in paths) {
        expect(byPath[pathKey(path)], isNotNull, reason: path);
      }
    });

    test('a file that cannot be read simply has no entry', () async {
      final file = box.image('a.jpg');
      final objects = await exiftool!.readJson([file, box.path('missing.jpg')]);
      expect(objects, hasLength(1));
    });

    test('many files are read in chunks', () async {
      final paths = box.images([for (var index = 0; index < 450; index++) 'IMG_${index.toString().padLeft(4, '0')}.jpg']);
      expect(await exiftool!.readJson(paths), hasLength(450));
    });

    test('reads every tag with readable values', () async {
      final file = box.image('a.jpg');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 1, 15, 10, 30), write: overwrite));
      final all = await service.readAllTags(file);
      expect(all, isNotNull);
      expect(all!['ExifIFD:DateTimeOriginal'], '2024:01:15 10:30:00');
      expect(all['System:FileSize'], endsWith('bytes'));
    });

    test('refuses a file name with a line break', () async {
      await expectLater(
        exiftool!.readJson(['a\nb.jpg']),
        throwsA(isA<ArgFormatException>()),
      );
    });
  });

  group('FileService', () {
    test('scans a folder and fills the table columns', () async {
      box.images(['IMG_0001.jpg', 'sub/IMG_0002.jpg', 'a.jpg_original', '.hidden.jpg', 'notes.txt']);
      await runner.run(setDates([FileEntry(path: box.path('IMG_0001.jpg'))], DateTime(2024, 1, 15, 10, 30), write: overwrite));

      final shallow = await service.scan(box.root.path, recursive: false, allTypes: false);
      expect(shallow.map((entry) => entry.name), ['IMG_0001.jpg']);
      expect(shallow.single.dateOriginal, DateTime(2024, 1, 15, 10, 30));
      expect(shallow.single.sizeLabel, isNotNull);
      expect(shallow.single.fileType, 'JPEG');
      expect(shallow.single.warning, isNull);

      final deep = await service.scan(box.root.path, recursive: true, allTypes: false);
      expect(deep.map((entry) => entry.name).toSet(), {'IMG_0001.jpg', 'IMG_0002.jpg'});
      expect(deep.last.dateOriginal, isNull);
    });

    test('shows whether a file has a backup', () async {
      final file = box.image('a.jpg');
      final entry = (await entriesOf([file])).single;
      await runner.run(setDates([entry], DateTime(2024), write: keep));
      final after = (await entriesOf([file])).single;
      expect(after.hasBackup, isTrue);
      expect(after.dateOriginal, DateTime(2024));
    });
  });

  group('notes, command 1: set the dates', () {
    test('writes the three EXIF dates and the check confirms them', () async {
      final files = box.images(['IMG_0001.jpg', 'IMG_0002.jpg', '测试.jpg']);
      final outcome = await runner.run(setDates(await entriesOf(files), DateTime(2024, 1, 15, 10, 30), write: overwrite));
      await expectOk(outcome, 3);
      final tags = await tagsOf(files.last);
      expect(tagValue(tags, 'DateTimeOriginal'), '2024:01:15 10:30:00');
      expect(tagValue(tags, 'CreateDate'), '2024:01:15 10:30:00');
      expect(tagValue(tags, 'ModifyDate'), '2024:01:15 10:30:00');
    });

    test('the shooting time is kept while a file is written (the -P option)', () async {
      final file = box.image('a.jpg');
      final old = DateTime(2020, 6, 1, 12);
      File(file).setLastModifiedSync(old);
      await runner.run(
        setDates(
          [FileEntry(path: file)],
          DateTime(2024),
          write: const WriteOptions(backupMode: BackupMode.overwrite, preserveModifyTime: true),
        ),
      );
      final lastWrite = File(file).lastModifiedSync();
      expect(lastWrite.year, 2020);
      expect(lastWrite.month, 6);
      expect(lastWrite.day, 1);
      expect(lastWrite.hour, 12);
    });

    test('a broken thumbnail is removed instead of failing the write', () async {
      final thumbnail = box.image('thumb.jpg');
      Future<void> addThumbnail(String path) => exiftool!.run(
        ExifCommand(
          title: 'thumbnail',
          args: ['-overwrite_original', '-ThumbnailImage<=$thumbnail', path],
          display: const [],
        ),
      );
      final broken = box.image('broken.jpg');
      final healthy = box.image('healthy.jpg');
      await addThumbnail(broken);
      await addThumbnail(healthy);
      _breakThumbnail(broken);

      final outcome = await runner.run(
        setDates(await entriesOf([broken, healthy]), DateTime(2024, 1, 15, 10, 30), write: overwrite),
      );

      expect(outcome.error, isNull, reason: outcome.summary);
      final byName = {for (final item in outcome.outcomes) p.basename(item.path): item};
      expect(byName['broken.jpg']!.status, OutcomeStatus.warning);
      expect(byName['broken.jpg']!.detail, contains('缩略图'));
      expect(byName['healthy.jpg']!.status, OutcomeStatus.ok);
      final brokenTags = await tagsOf(broken);
      expect(tagValue(brokenTags, 'DateTimeOriginal'), '2024:01:15 10:30:00');
      expect(tagValue(brokenTags, 'ThumbnailLength'), isNull);
      expect(tagValue(await tagsOf(healthy), 'ThumbnailLength'), isNotNull);
    });
  });

  group('notes, command 2: file time follows the shooting time', () {
    test('sets the modification and creation time from the EXIF date', () async {
      final file = box.image('a.jpg');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 1, 15, 10, 30), write: overwrite));
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      final outcome = await runner.run(syncFileTimesFromExif(await entriesOf([file]), write: overwrite));
      await expectOk(outcome);
      final modified = File(file).lastModifiedSync();
      expect(formatExifDate(modified), '2024:01:15 10:30:00');
      final tags = await tagsOf(file);
      expect(tagValue(tags, 'FileModifyDate'), startsWith('2024:01:15 10:30:00'));
      if (creationTime) {
        expect(tagValue(tags, 'FileCreateDate'), startsWith('2024:01:15 10:30:00'));
      }
    }, skip: creationTime ? false : 'creation time is Windows and macOS only');

    test('a file without a shooting date is skipped and left alone', () async {
      final file = box.image('nodate.jpg');
      final before = File(file).lastModifiedSync();
      final plan = syncFileTimesFromExif(await entriesOf([file]), write: overwrite);
      expect(plan.hasWork, isFalse);
      expect(plan.changes.single.problem, isTrue);
      expect(File(file).lastModifiedSync(), before);
    });
  });

  group('notes, command 3: dates and file time together', () {
    test('writes all five in one command', () async {
      final file = box.image('a.jpg');
      final outcome = await runner.run(setDates(
        await entriesOf([file]),
        DateTime(2024, 1, 15, 10, 30),
        write: overwrite,
        setFileModifyTime: true,
        setFileCreateTime: true,
      ));
      await expectOk(outcome);
      expect(formatExifDate(File(file).lastModifiedSync()), '2024:01:15 10:30:00');
      expect(tagValue(await tagsOf(file), 'DateTimeOriginal'), '2024:01:15 10:30:00');
    });
  });

  group('notes, command 6: consecutive times', () {
    test('gives each file a time ten seconds after the previous one', () async {
      final files = box.images(['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg']);
      final outcome = await runner.run(
        sequenceDates(await entriesOf(files), DateTime(2024, 1, 15, 10), const Duration(seconds: 10), write: overwrite),
      );
      await expectOk(outcome, 4);
      for (var index = 0; index < files.length; index++) {
        expect(
          tagValue(await tagsOf(files[index]), 'DateTimeOriginal'),
          '2024:01:15 10:00:${(index * 10).toString().padLeft(2, '0')}',
        );
      }
    });
  });

  group('moving dates', () {
    Future<void> giveDates(List<String> paths, List<DateTime> dates) async {
      await exiftool!.run(ExifCommand(
        title: 'set dates',
        args: [
          for (var index = 0; index < paths.length; index++) ...[
            '-overwrite_original',
            '-AllDates=${formatExifDate(dates[index])}',
            paths[index],
            '-execute',
          ],
        ],
        display: const [],
      ));
    }

    test('moves every date by the same amount', () async {
      final files = box.images(['a.jpg', 'b.jpg']);
      await giveDates(files, [DateTime(2024, 1, 30, 12), DateTime(2024, 1, 31)]);
      final outcome = await runner.run(shiftDates(await entriesOf(files), const DateShift(days: 1, hours: 1), write: overwrite));
      await expectOk(outcome, 2);
      expect(tagValue(await tagsOf(files.first), 'DateTimeOriginal'), '2024:01:31 13:00:00');
      expect(tagValue(await tagsOf(files.last), 'DateTimeOriginal'), '2024:02:01 01:00:00');
    });

    test('a month is a month for every file, not only for the first', () async {
      // A month on from January 31 is March 2 in a leap year, a month on
      // from April 15 is May 15, a month on from February 29 is March 29.
      final files = box.images(['a.jpg', 'b.jpg', 'c.jpg']);
      final dates = [DateTime(2024, 1, 31, 10), DateTime(2024, 4, 15, 10), DateTime(2024, 2, 29, 10)];
      final wanted = ['2024:03:02 10:00:00', '2024:05:15 10:00:00', '2024:03:29 10:00:00'];
      await giveDates(files, dates);
      final entries = [
        for (var index = 0; index < files.length; index++)
          FileEntry(path: files[index])
            ..dateOriginal = dates[index]
            ..createDate = dates[index]
            ..modifyDate = dates[index],
      ];
      await expectOk(await runner.run(shiftDates(entries, const DateShift(months: 1), write: overwrite)), 3);
      for (var index = 0; index < files.length; index++) {
        final tags = await tagsOf(files[index]);
        expect(tagValue(tags, 'DateTimeOriginal'), wanted[index]);
        expect(tagValue(tags, 'CreateDate'), wanted[index]);
        expect(tagValue(tags, 'ModifyDate'), wanted[index]);
      }
    });

    test('ExifTool\'s own shift, given both files at once, moves the second one by the first one\'s days', () async {
      // This is why the app works out every file's new dates itself. Should
      // ExifTool ever change here, the workaround in shiftDates is no
      // longer needed.
      final files = box.images(['a.jpg', 'b.jpg']);
      await giveDates(files, [DateTime(2024, 1, 31, 10), DateTime(2024, 4, 15, 10)]);
      await exiftool!.run(ExifCommand(
        title: 'ExifTool shift, both files at once',
        args: ['-overwrite_original', const DateShift(months: 1).assignment('AllDates'), ...files],
        display: const [],
      ));
      final shifted = await service.readTags(files, tags: ['DateTimeOriginal']);
      // 31 days, the distance from January 31 to March 2, put on April 15.
      expect(tagValue(shifted[pathKey(files[0])] ?? const {}, 'DateTimeOriginal'), '2024:03:02 10:00:00');
      expect(tagValue(shifted[pathKey(files[1])] ?? const {}, 'DateTimeOriginal'), '2024:05:16 10:00:00');
    });

    test('a file without any date is skipped and reported as such', () async {
      final files = box.images(['a.jpg', 'b.jpg']);
      await giveDates([files.first], [DateTime(2024, 1, 31)]);
      final outcome = await runner.run(shiftDates(await entriesOf(files), const DateShift(months: 1), write: overwrite));
      await expectOk(outcome, 2);
      expect(outcome.count(OutcomeStatus.skipped), 1);
      expect(outcome.skipped.single.path, files.last);
      expect(outcome.skipped.single.detail, contains('没有可平移的日期'));
      expect(tagValue(await tagsOf(files.first), 'DateTimeOriginal'), '2024:03:02 00:00:00');
    });

    test('keeps the time zone and the sub-second part', () async {
      final file = box.image('tz.jpg');
      await giveDates([file], [DateTime(2024, 1, 31, 10)]);
      await exiftool!.run(ExifCommand(
        title: 'zone',
        args: [
          '-overwrite_original',
          '-OffsetTimeOriginal=+08:00', '-OffsetTimeDigitized=+08:00', '-OffsetTime=+08:00',
          '-SubSecTimeOriginal=550',
          file,
        ],
        display: const [],
      ));
      await expectOk(await runner.run(shiftDates(await entriesOf([file]), const DateShift(days: 1), write: overwrite)));
      final tags = await tagsOf(file);
      expect(tagValue(tags, 'DateTimeOriginal'), '2024:02:01 10:00:00');
      expect(tagValue(tags, 'OffsetTimeOriginal'), '+08:00');
      expect(tagValue(tags, 'OffsetTimeDigitized'), '+08:00');
      expect(tagValue(tags, 'SubSecTimeOriginal'), 550);
    });

    test('the times worked out here are the times ExifTool shifts to', () async {
      // Month ends, leap days, year ends, and carries across units.
      final dates = <DateTime>[
        DateTime(2024, 1, 31, 10),
        DateTime(2023, 1, 31, 23, 59, 59),
        DateTime(2024, 2, 29, 12),
        DateTime(2024, 12, 31, 23, 59, 59),
        DateTime(2024, 3, 31),
        DateTime(2024, 1, 1),
        DateTime(2023, 11, 30),
        DateTime(2024, 10, 15, 5, 6, 7),
      ];
      const shifts = [
        DateShift(months: 1),
        DateShift(months: 1, backwards: true),
        DateShift(months: 2, days: 3),
        DateShift(days: 1),
        DateShift(seconds: 1, backwards: true),
        DateShift(months: 1, days: 1, backwards: true),
        DateShift(months: 3, days: 31, hours: 20),
        DateShift(years: 1, months: 2, days: 3, hours: 4, minutes: 5, seconds: 6, backwards: true),
      ];
      // For every start date a file. ExifTool then shifts each one with its
      // own shift assignment, one file per segment so that every file gets
      // the calendar arithmetic. What it wrote is compared with what
      // DateShift.apply predicts for the same file.
      var run = 0;
      for (final shift in shifts) {
        final paths = [for (final _ in dates) box.image('case${run++}.jpg')];
        await giveDates(paths, dates);
        await exiftool!.run(ExifCommand(
          title: 'ExifTool shift',
          args: [
            for (final path in paths) ...[
              '-overwrite_original',
              shift.assignment('AllDates'),
              path,
              '-execute',
            ],
          ],
          display: const [],
        ));
        final shifted = await service.readTags(paths, tags: ['DateTimeOriginal']);
        for (var index = 0; index < paths.length; index++) {
          final actual = tryParseExifDate(tagValue(shifted[pathKey(paths[index])] ?? const {}, 'DateTimeOriginal'));
          expect(
            actual,
            shift.apply(dates[index]),
            reason: 'shift ${shift.value} from ${formatExifDate(dates[index])}',
          );
        }
      }
    });
  });

  group('notes, command 5: rename by date', () {
    test('the dry run renames nothing', () async {
      final files = box.images(['a.jpg', 'b.jpg']);
      final entries = await entriesOf(files);
      await runner.run(sequenceDates(entries, DateTime(2024, 1, 15, 10), const Duration(seconds: 5), write: overwrite));
      final before = box.root.listSync().map((entity) => p.basename(entity.path)).toList()..sort();

      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: files, sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e'),
      );
      final after = box.root.listSync().map((entity) => p.basename(entity.path)).toList()..sort();
      expect(after, before);
      expect(preview.renamedCount, 2);
      expect(preview.plan.renamedTo[files[0]], box.path('20240115_100000.jpg'));
      expect(preview.plan.renamedTo[files[1]], box.path('20240115_100005.jpg'));
    });

    test('renames, adds a number when names would clash, keeps the extension', () async {
      final files = box.images(['x.jpg', 'y.jpg', 'z.JPG', 'no-date.jpg']);
      final entries = await entriesOf(files);
      await runner.run(sequenceDates(entries.take(3).toList(), DateTime(2024, 1, 15, 10, 30, 15), Duration.zero, write: overwrite));
      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: files, sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e'),
      );
      expect(preview.plan.changes.last.problem, isTrue);
      expect(preview.renamedCount, 3);

      final outcome = await runner.run(preview.plan);
      await expectOk(outcome, 4);
      // Files processed in the order they were given: the first keeps the
      // plain name, the others get a number.
      final names = box.root.listSync().map((entity) => p.basename(entity.path)).toSet();
      expect(names, {
        '20240115_103015.jpg',
        '20240115_103015-1.jpg',
        '20240115_103015-2.JPG', // the extension is kept as it was
        'no-date.jpg',
      });
      expect(outcome.count(OutcomeStatus.renamed), 3);
      expect(outcome.renamedTo[files[0]], box.path('20240115_103015.jpg'));
      expect(outcome.renamedTo[files[1]], box.path('20240115_103015-1.jpg'));
      // The preview could not see that `.JPG` clashes with the `.jpg` it
      // had just planned: Windows does not tell them apart. ExifTool added
      // a number while renaming, reported the real name, and so does the app.
      expect(preview.plan.renamedTo[files[2]], box.path('20240115_103015.JPG'));
      expect(preview.plan.note, contains('大小写'));
      expect(outcome.renamedTo[files[2]], box.path('20240115_103015-2.JPG'));
      final warnings = outcome.outcomes.where((item) => item.status == OutcomeStatus.renamed && (item.detail?.isNotEmpty ?? false)).toList();
      expect(warnings.single.path, files[2]);
      expect(warnings.single.detail, contains('20240115_103015-2.JPG'));
      expect(outcome.problems.single.path, files[2]);
      expect(outcome.renamedTo.keys.any((path) => File(path).existsSync()), isFalse);
      // The file without a date was never given to ExifTool and is reported
      // as skipped, with the reason.
      expect(outcome.count(OutcomeStatus.skipped), 1);
      expect(outcome.skipped.single.path, files.last);
      expect(outcome.skipped.single.detail, contains('拍摄时间'));
      expect(preview.plan.commands.single.args, isNot(contains(files.last)));
    });

    test('a file whose name is already right is left alone', () async {
      final file = box.image('20240115_103000.jpg');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 1, 15, 10, 30), write: overwrite));
      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: [file], sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e'),
      );
      expect(preview.renamedCount, 0);
      expect(preview.plan.hasWork, isFalse);
      expect(preview.plan.changes.single.problem, isTrue);
      expect(preview.plan.changes.single.after, contains('已经符合'));

      final outcome = await runner.run(preview.plan);
      expect(outcome.count(OutcomeStatus.skipped), 1);
      expect(File(file).existsSync(), isTrue);
    });

    test('a name that is already taken in the folder gets a number', () async {
      final file = box.image('a.jpg');
      // Sits in the folder, but is not among the files to rename.
      final taken = box.image('20240115_103000.jpg');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 1, 15, 10, 30), write: overwrite));
      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: [file], sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e'),
      );
      expect(preview.plan.renamedTo[file], box.path('20240115_103000-1.jpg'));
      final outcome = await runner.run(preview.plan);
      await expectOk(outcome);
      expect(outcome.count(OutcomeStatus.renamed), 1);
      expect(outcome.renamedTo[file], box.path('20240115_103000-1.jpg'));
      expect(File(taken).existsSync(), isTrue);
      expect(File(box.path('20240115_103000-1.jpg')).existsSync(), isTrue);
    });

    test('moves files to another folder', () async {
      final file = box.image('m.jpg');
      final target = box.path('sorted');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 5, 1), write: overwrite));
      await Directory(target).create();
      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: [file], sourceTag: 'DateTimeOriginal', format: '%Y-%m-%d%%-c.%%e', destinationDirectory: target),
      );
      expect(preview.plan.renamedTo[file], p.join(target, '2024-05-01.jpg'));
      await runner.run(preview.plan);
      expect(File(p.join(target, '2024-05-01.jpg')).existsSync(), isTrue);
      expect(File(file).existsSync(), isFalse);
    });

    test('numbering goes on over files that are not selected', () async {
      final files = box.images(['a.jpg', 'gap1.jpg', 'b.jpg', 'gap2.jpg', 'c.jpg']);
      await runner.run(sequenceDates(await entriesOf(files), DateTime(2024, 1, 15, 10, 30, 15), Duration.zero, write: overwrite));
      final selected = [files[0], files[2], files[4]];
      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: selected, sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e'),
      );
      expect(preview.plan.renamedTo[files[0]], box.path('20240115_103015.jpg'));
      expect(preview.plan.renamedTo[files[2]], box.path('20240115_103015-1.jpg'));
      expect(preview.plan.renamedTo[files[4]], box.path('20240115_103015-2.jpg'));
      final outcome = await runner.run(preview.plan);
      await expectOk(outcome, 3);
      expect(File(box.path('20240115_103015-2.jpg')).existsSync(), isTrue);
    });

    test('numbering goes on across folders', () async {
      final a = box.image('sub1/a.jpg');
      final b = box.image('sub2/b.jpg');
      final c = box.image('sub3/c.jpg');
      await runner.run(setDates(await entriesOf([a, b, c]), DateTime(2024, 1, 15, 10, 30, 15), write: overwrite));
      final preview = await previewRename(
        exiftool!,
        RenameRequest(files: [a, b, c], sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e'),
      );
      expect(preview.plan.renamedTo[a], p.join(box.root.path, 'sub1', '20240115_103015.jpg'));
      expect(preview.plan.renamedTo[b], p.join(box.root.path, 'sub2', '20240115_103015-1.jpg'));
      expect(preview.plan.renamedTo[c], p.join(box.root.path, 'sub3', '20240115_103015-2.jpg'));
      final outcome = await runner.run(preview.plan);
      await expectOk(outcome, 3);
      expect(File(p.join(box.root.path, 'sub3', '20240115_103015-2.jpg')).existsSync(), isTrue);
    });
  });

  group('tags', () {
    test('sets, reads back and deletes tags, also in Chinese', () async {
      final file = box.image('t.jpg');
      final outcome = await runner.run(await setTags(
        [file],
        const [
          TagEdit(tag: 'Artist', value: '张三 (摄影)'),
          TagEdit(tag: 'Copyright', value: '© 2024 我'),
          TagEdit(tag: 'Rating', value: '4'),
          TagEdit(tag: 'Keywords', value: '旅行, 海边', list: true),
        ],
        overwrite,
        tempDirectory: box.root,
      ));
      await expectOk(outcome);
      var tags = await tagsOf(file);
      expect(tagValue(tags, 'Artist'), '张三 (摄影)');
      expect(tagValue(tags, 'Keywords'), ['旅行', '海边']);
      expect(tagValue(tags, 'Rating'), 4);

      final deleted = await runner.run(await setTags([file], const [TagEdit(tag: 'Artist', delete: true)], overwrite, tempDirectory: box.root));
      await expectOk(deleted);
      tags = await tagsOf(file);
      expect(tagValue(tags, 'Artist'), isNull);
      expect(tagValue(tags, 'Keywords'), ['旅行', '海边']);
    });

    test('writes a value with line breaks through a file', () async {
      final file = box.image('lines.jpg');
      final outcome = await runner.run(await setTags(
        [file],
        const [TagEdit(tag: 'ImageDescription', value: '第一行\nsecond line')],
        overwrite,
        tempDirectory: box.root,
      ));
      await expectOk(outcome);
      expect(tagValue(await tagsOf(file), 'ImageDescription'), '第一行\nsecond line');
    });

    test('an unknown tag fails every file with the reason', () async {
      final file = box.image('u.jpg');
      final outcome = await runner.run(await setTags([file], const [TagEdit(tag: 'NoSuchTag', value: 'x')], overwrite, tempDirectory: box.root));
      expect(outcome.outcomes.single.status, OutcomeStatus.failed);
      expect(outcome.outcomes.single.detail, contains('NoSuchTag'));
    });
  });

  group('strip and copy', () {
    Future<String> prepared(String name) async {
      final file = box.image(name);
      await runner.run(await setTags(
        [file],
        const [
          TagEdit(tag: 'Make', value: 'TestMake'),
          TagEdit(tag: 'Artist', value: 'me'),
          TagEdit(tag: 'Title', value: 'tt'),
          TagEdit(tag: 'Keywords', value: 'kw', list: true),
          TagEdit(tag: 'GPSLatitude', value: '10'),
          TagEdit(tag: 'GPSLatitudeRef', value: 'N'),
        ],
        overwrite,
        tempDirectory: box.root,
      ));
      await exiftool!.run(ExifCommand(title: 'orient', args: ['-overwrite_original', '-n', '-Orientation=6', file], display: const []));
      return file;
    }

    test('removes everything but the rotation', () async {
      final file = await prepared('s1.jpg');
      final before = await readCheckTags(exiftool!, [file]);
      final outcome = await runner.run(stripMetadata([file], const StripOptions(keepColorProfile: false), overwrite, before: before));
      await expectOk(outcome);
      final tags = await tagsOf(file);
      expect(tagValue(tags, 'Orientation'), 6);
      expect(tagValue(tags, 'Artist'), isNull);
      expect(tagValue(tags, 'Make'), isNull);
      expect(tagValue(tags, 'GPSLatitude'), isNull);
    });

    test('keeps the shooting information but not the position', () async {
      final file = await prepared('s2.jpg');
      final before = await readCheckTags(exiftool!, [file]);
      final outcome = await runner.run(stripMetadata([file], const StripOptions(keepExif: true, dropGps: true, keepColorProfile: false), overwrite, before: before));
      await expectOk(outcome);
      final tags = await tagsOf(file);
      expect(tagValue(tags, 'Make'), 'TestMake');
      expect(tagValue(tags, 'Orientation'), 6);
      expect(tagValue(tags, 'GPSLatitude'), isNull);
      expect(tagValue(tags, 'Title'), isNull);
    });

    test('keeps XMP and IPTC as whole groups', () async {
      final file = await prepared('s3.jpg');
      final before = await readCheckTags(exiftool!, [file]);
      final outcome = await runner.run(stripMetadata([file], const StripOptions(keepColorProfile: false, keepXmp: true, keepIptc: true), overwrite, before: before));
      await expectOk(outcome);
      final tags = await tagsOf(file);
      expect(tagValue(tags, 'Title'), 'tt');
      // A list with one item comes back from ExifTool as a plain string.
      expect(describeValue(tagValue(tags, 'Keywords')), 'kw');
      expect(tagValue(tags, 'Artist'), isNull);
    });

    test('copies everything, without the position, or only the position', () async {
      final reference = await prepared('ref.jpg');
      final all = box.image('c_all.jpg');
      final noGps = box.image('c_nogps.jpg');
      final gpsOnly = box.image('c_gps.jpg');
      final referenceTags = await readCheckTags(exiftool!, [reference]);
      final targetTags = await readCheckTags(exiftool!, [all, noGps, gpsOnly]);

      await expectOk(await runner.run(copyMetadata([all], reference, CopyMode.everything, overwrite, referenceTags: referenceTags, targetTags: targetTags)));
      await expectOk(await runner.run(copyMetadata([noGps], reference, CopyMode.allButGps, overwrite, referenceTags: referenceTags, targetTags: targetTags)));
      await expectOk(await runner.run(copyMetadata([gpsOnly], reference, CopyMode.gpsOnly, overwrite, referenceTags: referenceTags, targetTags: targetTags)));

      final copied = await tagsOf(all);
      expect(tagValue(copied, 'Make'), 'TestMake');
      expect(tagValue(copied, 'GPSLatitude'), 10);
      final withoutGps = await tagsOf(noGps);
      expect(tagValue(withoutGps, 'Make'), 'TestMake');
      expect(tagValue(withoutGps, 'GPSLatitude'), isNull);
      final only = await tagsOf(gpsOnly);
      expect(tagValue(only, 'GPSLatitude'), 10);
      expect(tagValue(only, 'Make'), isNull);
    });
  });

  group('GPS', () {
    test('writes and clears a position', () async {
      final file = box.image('g.jpg');
      await expectOk(await runner.run(setGps([file], -33.8688, -151.2093, altitude: 50, write: overwrite)));
      var tags = await tagsOf(file);
      expect(tagValue(tags, 'GPSLatitude'), closeTo(33.8688, 1e-6));
      expect(tagValue(tags, 'GPSLatitudeRef'), 'S');
      expect(tagValue(tags, 'GPSLongitudeRef'), 'W');
      expect(tagValue(tags, 'GPSAltitude'), closeTo(50, 1e-6));

      await expectOk(await runner.run(clearGps([file], overwrite)));
      tags = await tagsOf(file);
      expect(tagValue(tags, 'GPSLatitude'), isNull);
    });
  });

  group('previews', () {
    test('extracts the embedded thumbnail and says which file has none', () async {
      final withThumb = box.image('with.jpg');
      final without = box.image('without.jpg');
      // Any JPEG can be stored as the thumbnail.
      await exiftool!.run(ExifCommand(title: 'thumb', args: ['-ThumbnailImage<=$withThumb', withThumb], display: const []));
      final out = box.path('thumbs');
      await Directory(out).create();

      final outcome = await runner.run(extractImages([withThumb, without], out, thumbnail: true, largePreview: false));
      expect(File(p.join(out, 'with_thumb.jpg')).existsSync(), isTrue);
      expect(outcome.outcomes.map((item) => item.status).toSet(), {OutcomeStatus.ok, OutcomeStatus.noImage});
      expect(outcome.count(OutcomeStatus.noImage), 1);
    });
  });

  group('backups', () {
    test('a normal write leaves a backup, which can be put back or deleted', () async {
      final file = box.image('b.jpg');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 1, 1), write: overwrite));
      await expectOk(await runner.run(setDates([FileEntry(path: file)], DateTime(2025, 6, 6), write: keep)));
      expect(File(backupPathOf(file)).existsSync(), isTrue);

      await expectOk(await runner.run(restoreBackups([FileEntry(path: file, hasBackup: true)])));
      expect(File(backupPathOf(file)).existsSync(), isFalse);
      expect(tagValue(await tagsOf(file), 'DateTimeOriginal'), '2024:01:01 00:00:00');

      await runner.run(setDates([FileEntry(path: file)], DateTime(2025, 6, 6), write: keep));
      await expectOk(await runner.run(deleteBackups([FileEntry(path: file, hasBackup: true)])));
      expect(File(backupPathOf(file)).existsSync(), isFalse);
      expect(tagValue(await tagsOf(file), 'DateTimeOriginal'), '2025:06:06 00:00:00');
    });
  });

  group('what can go wrong', () {
    test('a missing file and a text file fail, the others are done', () async {
      final good = box.image('good.jpg');
      final text = box.textFile('note.txt');
      final entries = await entriesOf([good, text]);
      final plan = setDates([...entries, FileEntry(path: box.path('missing.jpg'))], DateTime(2024), write: overwrite);
      final outcome = await runner.run(plan);
      expect(outcome.count(OutcomeStatus.ok), 1);
      expect(outcome.count(OutcomeStatus.failed), 2);
      expect(outcome.outcomes[1].detail, anyOf(contains('not yet supported'), contains('TXT')));
      expect(outcome.outcomes[2].detail, contains('File not found'));
      expect(tagValue(await tagsOf(good), 'DateTimeOriginal'), '2024:01:01 00:00:00');
    });

    test('an operation that could not run says so for every file', () async {
      final broken = ExifTool(
        const ExifToolLocation(command: ['no-such-exiftool.exe'], kind: ExifToolKind.windowsExecutable, description: 'x', version: '0'),
        runner: const ProcessRunner(),
      );
      final outcome = await OperationRunner(broken, FileService(broken)).run(setDates([FileEntry(path: box.image('a.jpg'))], DateTime(2024), write: overwrite));
      expect(outcome.error, contains('无法运行'));
      expect(outcome.count(OutcomeStatus.failed), 1);
    });
  });

  group('export', () {
    test('prints the metadata in the chosen format', () async {
      final file = box.image('e.jpg');
      await runner.run(setDates([FileEntry(path: file)], DateTime(2024, 1, 15, 10, 30), write: overwrite));
      final csv = await exiftool!.run(exportCommand(ExportFormat.csv, [file]));
      expect(csv.stdout, startsWith('SourceFile,'));
      expect(csv.stdout, contains('2024:01:15 10:30:00'));
      final json = await exiftool!.run(exportCommand(ExportFormat.json, [file]));
      expect(json.stdout.trimLeft(), startsWith('['));
      expect(json.stdout, contains('2024:01:15 10:30:00'));
      final text = await exiftool!.run(exportCommand(ExportFormat.text, [file]));
      expect(text.stdout, contains('Date/Time Original'));
    });
  });
}

/// Moves the IFD1 thumbnail offset past the end of the file: the damage
/// ExifTool reports as "Error reading ThumbnailImage data in IFD1".
void _breakThumbnail(String path) {
  final bytes = File(path).readAsBytesSync();
  var exif = -1;
  for (var index = 0; index + 6 <= bytes.length; index++) {
    if (bytes[index] == 0x45 &&
        bytes[index + 1] == 0x78 &&
        bytes[index + 2] == 0x69 &&
        bytes[index + 3] == 0x66 &&
        bytes[index + 4] == 0 &&
        bytes[index + 5] == 0) {
      exif = index;
      break;
    }
  }
  expect(exif, isNot(-1), reason: 'the JPEG has an APP1 EXIF segment');
  final tiff = exif + 6;
  final little = bytes[tiff] == 0x49;
  int u16(int at) =>
      little ? bytes[at] | (bytes[at + 1] << 8) : (bytes[at] << 8) | bytes[at + 1];
  int u32(int at) => little
      ? bytes[at] | (bytes[at + 1] << 8) | (bytes[at + 2] << 16) | (bytes[at + 3] << 24)
      : (bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3];
  final ifd0 = tiff + u32(tiff + 4);
  final ifd1 = tiff + u32(ifd0 + 2 + 12 * u16(ifd0));
  const beyond = 999999;
  for (var index = 0; index < u16(ifd1); index++) {
    final entry = ifd1 + 2 + 12 * index;
    if (u16(entry) != 0x0201) continue; // ThumbnailOffset
    final value = little
        ? [beyond & 0xFF, (beyond >> 8) & 0xFF, (beyond >> 16) & 0xFF, (beyond >> 24) & 0xFF]
        : [(beyond >> 24) & 0xFF, (beyond >> 16) & 0xFF, (beyond >> 8) & 0xFF, beyond & 0xFF];
    bytes.setRange(entry + 8, entry + 12, value);
  }
  File(path).writeAsBytesSync(bytes);
}
