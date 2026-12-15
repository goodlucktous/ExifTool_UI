import 'dart:io';

import 'package:exiftool_ui/core/model/file_entry.dart';
import 'package:exiftool_ui/core/paths.dart';
import 'package:exiftool_ui/ops/backup_ops.dart';
import 'package:exiftool_ui/ops/export_op.dart';
import 'package:exiftool_ui/ops/extract_op.dart';
import 'package:exiftool_ui/ops/gps_ops.dart';
import 'package:exiftool_ui/ops/plan.dart';
import 'package:exiftool_ui/ops/rename_op.dart';
import 'package:exiftool_ui/ops/strip_copy_ops.dart';
import 'package:exiftool_ui/ops/tag_ops.dart';
import 'package:exiftool_ui/ops/write_options.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/helpers.dart';

void main() {
  const keep = WriteOptions();
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('exiftool_ui_ops_'));
  tearDown(() => deleteTemp(temp));

  List<String> argsOf(OpPlan plan) => plan.commands.single.args;

  group('rename', () {
    final files = ['C:/p/IMG_0001.jpg', 'C:/p/中文 照片.jpg'];

    test('the dry run can only print, never rename', () {
      final request = RenameRequest(files: files, sourceTag: 'DateTimeOriginal', format: '%Y%m%d_%H%M%S%%-c.%%e');
      final dryRun = argsOf(OpPlan(title: 't', commands: [request.dryRunCommands().single], files: files));
      expect(dryRun.first, '-TestName<DateTimeOriginal');
      expect(dryRun.any((arg) => arg.contains('FileName')), isFalse);
      // Nothing that starts a write.
      expect(dryRun.any((arg) => arg == '-overwrite_original' || arg.startsWith('-execute')), isFalse);
      expect(dryRun.skip(3), files);
    });

    test('the real rename uses FileName', () {
      final request = RenameRequest(files: files, sourceTag: 'DateTimeOriginal', format: '%Y%m%d%%-c.%%e');
      expect(argsOf(OpPlan(title: 't', commands: [request.applyCommands().single], files: files))[1], '-FileName<DateTimeOriginal');
    });

    test('renames only the files it is given, and has ExifTool report the real names', () {
      final request = RenameRequest(files: files, sourceTag: 'DateTimeOriginal', format: '%Y%m%d%%-c.%%e');
      expect(request.applyCommands([files.first]).single.args, [
        '-v0', '-FileName<DateTimeOriginal', '-d', '%Y%m%d%%-c.%%e', files.first,
      ]);
      expect(request.applyCommands().single.display.first, '-v0');
    });

    test('puts a target folder in front of the format', () {
      final request = RenameRequest(
        files: files,
        sourceTag: 'FileModifyDate',
        format: '%Y-%m-%d%%-c.%%e',
        destinationDirectory: p.join(temp.path, 'sorted'),
      );
      expect(
        request.dryRunCommands().single.args[2],
        '${p.join(temp.path, 'sorted')}${p.separator}%Y-%m-%d%%-c.%%e',
      );
      expect(request.dryRunCommands().single.args.first, '-TestName<FileModifyDate');
    });

    test('the default prefix follows the file kind', () {
      final request = RenameRequest(
        files: ['C:/p/a.jpg', 'C:/p/b.mp4'],
        sourceTag: 'DateTimeOriginal',
        format: 'IMG_%Y%m%d_%H%M%S%%-c.%%e',
      );
      expect(request.formatFor('C:/p/a.jpg'), 'IMG_%Y%m%d_%H%M%S%%-c.%%e');
      expect(request.formatFor('C:/p/b.mp4'), 'VID_%Y%m%d_%H%M%S%%-c.%%e');
      final dryRuns = request.dryRunCommands();
      expect(dryRuns, hasLength(2));
      expect(dryRuns.first.args[2], 'IMG_%Y%m%d_%H%M%S%%-c.%%e');
      expect(dryRuns.last.args[2], 'VID_%Y%m%d_%H%M%S%%-c.%%e');
      expect(dryRuns.first.args.skip(3), ['C:/p/a.jpg']);
      expect(dryRuns.last.args.skip(3), ['C:/p/b.mp4']);
      expect(
        request.applyCommands().map((command) => command.args[3]),
        ['IMG_%Y%m%d_%H%M%S%%-c.%%e', 'VID_%Y%m%d_%H%M%S%%-c.%%e'],
      );
    });

    test('a format without a media prefix stays as typed', () {
      final request = RenameRequest(files: ['C:/p/a.jpg', 'C:/p/b.mp4'], sourceTag: 'DateTimeOriginal', format: '%Y%m%d%%-c.%%e');
      expect(request.dryRunCommands(), hasLength(1));
      expect(request.formatFor('C:/p/b.mp4'), '%Y%m%d%%-c.%%e');
    });

    test('tells a format that cannot work', () {
      expect(validateRenameFormat('%Y%m%d_%H%M%S%%-c.%%e'), isNull);
      expect(validateRenameFormat(''), isNotNull);
      expect(validateRenameFormat('photo'), isNotNull);
      expect(validateRenameFormat('%Y/%m%d.jpg'), isNotNull);
      expect(validateRenameFormat('%Y%m%d'), isNotNull);
      expect(validateRenameFormat('a\nb%Y%%e'), isNotNull);
    });

    test('every offered pattern passes that check', () {
      for (final (_, format) in renamePresets) {
        expect(validateRenameFormat(format), isNull, reason: format);
      }
    });

    test('custom rename asks ExifTool for the literal text plus the fixed tail', () {
      final request = RenameRequest.custom(files: files, text: '旅行_');
      expect(request.mode, RenameMode.custom);
      expect(request.format, '旅行_%%-c.%%e');
      expect(request.dryRunCommands().single.args, ['-TestName=旅行_%-c.%e', ...files]);
      expect(request.applyCommands().single.args, ['-v0', '-FileName=旅行_%-c.%e', ...files]);
      expect(request.applyCommands().single.display, ['-v0', '-FileName=旅行_%-c.%e', anything]);
    });

    test('custom rename puts a target folder in front of the literal pattern', () {
      final folder = p.join(temp.path, 'sorted');
      final request = RenameRequest.custom(files: files, text: 'my photo', destinationDirectory: folder);
      final pattern = '${p.normalize(p.absolute(folder))}${p.separator}my photo%-c.%e';
      expect(request.dryRunCommands().single.args.first, '-TestName=$pattern');
      expect(request.applyCommands().single.args[1], '-FileName=$pattern');
    });

    test('custom rename keeps its text for videos too', () {
      final request = RenameRequest.custom(files: ['C:/p/clip.mp4'], text: 'IMG_');
      expect(request.formatFor('C:/p/clip.mp4'), 'IMG_%%-c.%%e');
      expect(request.dryRunCommands(), hasLength(1));
      expect(request.dryRunCommands().single.args.first, '-TestName=IMG_%-c.%e');
    });

    test('custom text is checked for name codes and paths', () {
      expect(validateCustomRename('旅行_'), isNull);
      expect(validateCustomRename('50%'), isNull);
      expect(validateCustomRename('100%%'), isNull);
      expect(validateCustomRename(''), isNotNull);
      expect(validateCustomRename('a/b'), isNotNull);
      expect(validateCustomRename('a\nb'), isNotNull);
      expect(validateCustomRename('a%e'), isNotNull);
      expect(validateCustomRename('a%-c'), isNotNull);
      expect(validateCustomRename('a%f'), isNotNull);
    });

    test('the custom example uses the first free copy number', () {
      final photo = p.join(temp.path, 'photo.jpg');
      expect(customRenameExampleName('旅行_', photo), '旅行_.jpg');
      File(p.join(temp.path, '旅行_.jpg')).writeAsStringSync('');
      expect(customRenameExampleName('旅行_', photo), '旅行_-1.jpg');
      final target = Directory(p.join(temp.path, 'sorted'))..createSync();
      expect(customRenameExampleName('旅行_', photo, destination: target.path), '旅行_.jpg');
    });

    test('the example in the menu is the new name of the marked file', () {
      final date = DateTime(2024, 1, 15, 10, 30);
      final photo = p.join(temp.path, 'photo.jpg');
      expect(renameExampleName(renamePresets[0].$2, date, photo), 'IMG_20240115_103000.jpg');
      expect(renameExampleName(renamePresets[1].$2, date, photo), 'IMG_2024-01-15_103000.jpg');
      expect(renameExampleName(renamePresets[2].$2, date, photo), 'IMG_2024-01-15 10.30.00.jpg');
      expect(renameExampleName(renamePresets[3].$2, date, photo), 'IMG_20240115.jpg');
      // A video gets the matching prefix, and keeps its own extension.
      expect(
        renameExampleName(renamePresets[0].$2, date, p.join(temp.path, 'clip.mp4')),
        'VID_20240115_103000.mp4',
      );
      // The other codes are the ones ExifTool adds too.
      expect(renameExampleName('%%f-%Y%%E', date, photo), 'photo-2024.jpg');
      // Nothing to fill in without a date.
      expect(renameExampleName(renamePresets[0].$2, null, photo), isNull);
    });

    test('the example adds the copy number the folder already asks for', () {
      final date = DateTime(2024, 1, 15, 10, 30);
      final photo = File(p.join(temp.path, 'photo.jpg'))..writeAsStringSync('');
      expect(renameExampleName(renamePresets[0].$2, date, photo.path), 'IMG_20240115_103000.jpg');
      File(p.join(temp.path, 'IMG_20240115_103000.jpg')).writeAsStringSync('');
      expect(renameExampleName(renamePresets[0].$2, date, photo.path), 'IMG_20240115_103000-1.jpg');
      // A file that is already the target of its own name is not a clash.
      expect(renameExampleName(renamePresets[0].$2, date, p.join(temp.path, 'IMG_20240115_103000.jpg')),
          'IMG_20240115_103000.jpg');
      // A target folder is looked in instead of the file's own folder.
      final target = Directory(p.join(temp.path, 'sorted'))..createSync();
      File(p.join(target.path, 'IMG_20240115_103000.jpg')).writeAsStringSync('');
      expect(
        renameExampleName(renamePresets[0].$2, date, photo.path, destination: target.path),
        'IMG_20240115_103000-1.jpg',
      );
    });
  });

  group('setTags', () {
    test('writes plain values', () async {
      final plan = await setTags(
        ['a.jpg'],
        const [TagEdit(tag: 'Artist', value: '张三'), TagEdit(tag: 'XMP-dc:Title', value: '旅行')],
        keep,
        tempDirectory: temp,
      );
      expect(argsOf(plan), ['-Artist=张三', '-XMP-dc:Title=旅行', 'a.jpg']);
      expect(plan.expected['a.jpg'], {'Artist': '张三', 'Title': '旅行'});
    });

    test('deletes with an empty value', () async {
      final plan = await setTags(['a.jpg'], const [TagEdit(tag: 'Artist', delete: true)], keep, tempDirectory: temp);
      expect(argsOf(plan), ['-Artist=', 'a.jpg']);
      expect(plan.expected['a.jpg'], {'Artist': null});
      expect(plan.changes.single.after, '删除');
    });

    test('writes a list as one assignment per item', () async {
      final plan = await setTags(
        ['a.jpg'],
        const [TagEdit(tag: 'Keywords', value: 'a, b；c\nd', list: true)],
        keep,
        tempDirectory: temp,
      );
      expect(argsOf(plan), ['-Keywords=a', '-Keywords=b', '-Keywords=c', '-Keywords=d', 'a.jpg']);
      expect(plan.expected['a.jpg'], {'Keywords': 'a, b, c, d'});
      expect(plan.note, isNull);
    });

    test('marks the IPTC block as UTF-8 when text outside ASCII goes into it', () async {
      // Without the marker ExifTool stores `??` instead of the characters.
      final plan = await setTags(
        ['a.jpg'],
        const [TagEdit(tag: 'Keywords', value: '旅行, 海边', list: true), TagEdit(tag: 'Subject', value: '旅行')],
        keep,
        tempDirectory: temp,
      );
      expect(argsOf(plan), [
        '-IPTC:CodedCharacterSet=UTF8',
        '-Keywords=旅行',
        '-Keywords=海边',
        '-Subject=旅行',
        'a.jpg',
      ]);
      expect(plan.note, contains('UTF-8'));
      expect(plan.commands.single.display.map((part) => '$part'), [
        '-IPTC:CodedCharacterSet=UTF8',
        '-Keywords=旅行',
        '-Keywords=海边',
        '-Subject=旅行',
        'a.jpg',
      ]);
    });

    test('leaves the marker out for ASCII text and for tags outside IPTC', () async {
      final plan = await setTags(
        ['a.jpg'],
        const [TagEdit(tag: 'Artist', value: '张三'), TagEdit(tag: 'XMP-dc:Title', value: '旅行'), TagEdit(tag: 'ObjectName', value: 'plain')],
        keep,
        tempDirectory: temp,
      );
      expect(argsOf(plan), ['-Artist=张三', '-XMP-dc:Title=旅行', '-ObjectName=plain', 'a.jpg']);
    });

    test('a value with line breaks goes through a file, and the file is removed', () async {
      final plan = await setTags(
        ['a.jpg'],
        const [TagEdit(tag: 'ImageDescription', value: '第一行\n第二行')],
        keep,
        tempDirectory: temp,
      );
      final assignment = argsOf(plan).first;
      expect(assignment, startsWith('-ImageDescription<='));
      final valueFile = File(assignment.substring('-ImageDescription<='.length));
      expect(valueFile.readAsStringSync(), '第一行\n第二行');
      plan.cleanup!();
      expect(valueFile.existsSync(), isFalse);
      expect(plan.expected['a.jpg'], {'ImageDescription': '第一行\n第二行'});
    });

    test('shows the current value when it is known', () async {
      final plan = await setTags(
        ['a.jpg'],
        const [TagEdit(tag: 'Artist', value: 'new')],
        keep,
        tempDirectory: temp,
        current: {pathKey('a.jpg'): {'IFD0:Artist': 'old'}},
      );
      expect(plan.changes.single.before, 'old');
    });

    test('refuses a tag name ExifTool could not take', () async {
      await expectLater(
        setTags(['a.jpg'], const [TagEdit(tag: 'Artist; rm -rf', value: 'x')], keep, tempDirectory: temp),
        throwsA(isA<ArgumentError>()),
      );
    });

    group('the form', () {
      test('fills in the fields that have text', () {
        final edits = editsFromForm({'artist': '张三', 'keywords': 'a, b', 'title': ''}, rating: '4');
        expect(edits.map((edit) => edit.tag), ['Artist', 'Keywords', 'Subject', 'Rating']);
        expect(edits[1].list, isTrue);
        expect(edits.last.value, '4');
      });

      test('deletes the fields marked for it', () {
        final edits = editsFromForm({}, deleteFields: {'description'}, deleteRating: true);
        expect(edits.map((edit) => edit.tag), ['ImageDescription', 'Description', 'Rating']);
        expect(edits.every((edit) => edit.delete), isTrue);
      });

      test('refuses a rating that is not 0 to 5', () {
        expect(() => editsFromForm({}, rating: '6'), throwsA(isA<ArgumentError>()));
        expect(() => editsFromForm({}, rating: '3.5'), throwsA(isA<ArgumentError>()));
        expect(editsFromForm({}, rating: '0').single.value, '0');
      });

      test('reads the custom lines', () {
        final edits = editsFromCustomLines('# comment\nXPComment=hello\n\nObjectName=\n');
        expect(edits, hasLength(2));
        expect(edits.first.tag, 'XPComment');
        expect(edits.first.value, 'hello');
        expect(edits.last.delete, isTrue);
        expect(() => editsFromCustomLines('Artist'), throwsA(isA<ArgumentError>()));
        expect(() => editsFromCustomLines('bad tag=x'), throwsA(isA<ArgumentError>()));
      });
    });
  });

  group('stripMetadata', () {
    const files = ['a.jpg'];
    // Keyed the way readCheckTags returns them.
    final Map<String, Map<String, dynamic>> before = {
      pathKey('a.jpg'): {
        'EXIF:IFD0:Orientation': 6,
        'EXIF:IFD0:Make': 'TestMake',
        'EXIF:ExifIFD:DateTimeOriginal': '2024:01:15 10:30:00',
        'EXIF:GPS:GPSLatitude': 10.0,
        'XMP:XMP-dc:Title': 'tt',
        'IPTC:IPTC:Keywords': ['kw'],
      },
    };

    List<String> argsFor(StripOptions options) => argsOf(stripMetadata(files, options, keep, before: before)).toList();

    test('removes everything but keeps the rotation and the colour profile', () {
      expect(argsFor(const StripOptions()), ['-All=', '--icc_profile:all', '-TagsFromFile', '@', '-Orientation', 'a.jpg']);
      final expected = stripMetadata(files, const StripOptions(), keep, before: before).expected['a.jpg']!;
      expect(expected, {
        'Orientation': 6,
        'Make': null,
        'DateTimeOriginal': null,
        'GPSLatitude': null,
        'Title': null,
        'Keywords': null,
      });
    });

    test('keeps whole groups with an exclusion', () {
      expect(
        argsFor(const StripOptions(keepOrientation: false, keepExif: true, keepColorProfile: false, keepXmp: true, keepIptc: true)),
        ['-All=', '--exif:all', '--xmp:all', '--iptc:all', 'a.jpg'],
      );
    });

    test('keeps the shooting information but drops the position', () {
      expect(
        argsFor(const StripOptions(keepExif: true, dropGps: true, keepColorProfile: false)),
        ['-All=', '-TagsFromFile', '@', '-Orientation', '-exif:all', '--gps:all', 'a.jpg'],
      );
      final expected = stripMetadata(files, const StripOptions(keepExif: true, dropGps: true), keep, before: before).expected['a.jpg']!;
      expect(expected['Make'], 'TestMake');
      expect(expected['GPSLatitude'], isNull);
      expect(expected['Orientation'], 6);
    });

    test('the note says what stays', () {
      final plan = stripMetadata(files, const StripOptions(), keep, before: before);
      expect(plan.note, contains('照片方向'));
      expect(plan.note, contains('色彩配置'));
    });

    test('keeps only what is stored out of what ExifTool returned', () {
      final stored = storedTags({
        'SourceFile': 'C:/photos/a.jpg',
        'EXIF:GPS:GPSLatitude': 10,
        'Composite:GPSLatitude': 10,
        'XMP:XMP-dc:Title': 'tt',
      });
      expect(stored, {'EXIF:GPS:GPSLatitude': 10, 'XMP:XMP-dc:Title': 'tt'});
    });
  });

  group('copyMetadata', () {
    const reference = 'ref.jpg';
    final Map<String, Map<String, dynamic>> referenceTags = {
      pathKey('ref.jpg'): {
        'EXIF:IFD0:Make': 'RefMake',
        'EXIF:GPS:GPSLatitude': 10.0,
        'XMP:XMP-dc:Title': 'ref title',
      },
    };
    final Map<String, Map<String, dynamic>> targetTags = {
      pathKey('a.jpg'): {'EXIF:IFD0:Make': 'OldMake', 'EXIF:GPS:GPSLatitude': 1.0},
      pathKey('ref.jpg'): referenceTags[pathKey('ref.jpg')]!,
    };

    List<String> argsFor(CopyMode mode) => argsOf(
      copyMetadata(['a.jpg', reference], reference, mode, keep, referenceTags: referenceTags, targetTags: targetTags),
    ).toList();

    test('copies everything', () {
      expect(argsFor(CopyMode.everything), ['-TagsFromFile', 'ref.jpg', '-All:All', 'a.jpg']);
    });

    test('leaves the position out by deleting it after the copy', () {
      final plan = copyMetadata(['a.jpg'], reference, CopyMode.allButGps, keep, referenceTags: referenceTags, targetTags: targetTags);
      expect(argsOf(plan), ['-TagsFromFile', 'ref.jpg', '-All:All', '-GPS:all=', 'a.jpg']);
      expect(plan.expected['a.jpg'], {'Make': 'RefMake', 'GPSLatitude': null, 'Title': 'ref title'});
    });

    test('copies only the position', () {
      final plan = copyMetadata(['a.jpg'], reference, CopyMode.gpsOnly, keep, referenceTags: referenceTags, targetTags: targetTags);
      expect(argsOf(plan), ['-TagsFromFile', 'ref.jpg', '-GPS:all', 'a.jpg']);
      expect(plan.expected['a.jpg'], {'GPSLatitude': 10.0});
    });

    test('never copies a file onto itself', () {
      final plan = copyMetadata(['ref.jpg'], reference, CopyMode.everything, keep, referenceTags: referenceTags, targetTags: targetTags);
      expect(plan.targets, isEmpty);
      expect(plan.files, isEmpty);
      expect(plan.hasWork, isFalse);
    });

    test('the reference is not among the files that are reported', () {
      final plan = copyMetadata(['a.jpg', reference], reference, CopyMode.everything, keep, referenceTags: referenceTags, targetTags: targetTags);
      expect(plan.files, ['a.jpg']);
      expect(plan.reportedFiles, {'a.jpg'});
    });
  });

  group('GPS', () {
    test('writes positive coordinates with their references', () {
      final plan = setGps(['a.jpg'], 39.9042, 116.4074, write: keep);
      expect(argsOf(plan), [
        '-GPSLatitude=39.9042', '-GPSLatitudeRef=N', '-GPSLongitude=116.4074', '-GPSLongitudeRef=E', 'a.jpg',
      ]);
      expect(plan.expected['a.jpg'], {'GPSLatitude': 39.9042, 'GPSLongitude': 116.4074});
    });

    test('turns negative coordinates into south and west', () {
      final plan = setGps(['a.jpg'], -33.8688, -151.2093, altitude: -50, write: keep);
      expect(argsOf(plan), [
        '-GPSLatitude=33.8688', '-GPSLatitudeRef=S',
        '-GPSLongitude=151.2093', '-GPSLongitudeRef=W',
        '-GPSAltitude=50', '-GPSAltitudeRef=below sea level',
        'a.jpg',
      ]);
    });

    test('refuses coordinates that are not on Earth', () {
      expect(() => setGps(['a.jpg'], 99, 0, write: keep), throwsA(isA<ArgumentError>()));
      expect(() => setGps(['a.jpg'], 0, -181, write: keep), throwsA(isA<ArgumentError>()));
    });

    test('clears the position', () {
      final plan = clearGps(['a.jpg'], keep);
      expect(argsOf(plan), ['-GPS:all=', 'a.jpg']);
      expect(plan.expected['a.jpg'], {'GPSLatitude': null, 'GPSLongitude': null});
    });
  });

  group('extractImages', () {
    test('gives the images a name that can never be the source file', () {
      final out = p.join(temp.path, 'out');
      final plan = extractImages([p.join(temp.path, 'a.jpg')], out, thumbnail: true, largePreview: false);
      final source = p.join(temp.path, 'a.jpg');
      expect(argsOf(plan), ['-b', '-ThumbnailImage', '-w!', '$out${p.separator}%f%-c_thumb.jpg', source]);
      expect(plan.extracted?.suffix, '_thumb');
      final previews = extractImages([source], out, thumbnail: false, largePreview: true);
      expect(argsOf(previews), ['-b', '-JpgFromRaw', '-PreviewImage', '-OtherImage', '-w!', '$out${p.separator}%f%-c_preview.jpg', source]);
    });
  });

  group('backups', () {
    test('restores only the files that have a backup', () {
      final plan = restoreBackups([FileEntry(path: 'a.jpg', hasBackup: true), FileEntry(path: 'b.jpg')]);
      expect(argsOf(plan), ['-restore_original', 'a.jpg']);
      expect(plan.targets, ['a.jpg']);
      expect(plan.changes.last.problem, isTrue);
      expect(plan.expectBackupsGone, isTrue);
      expect(plan.note, contains('丢失'));
    });

    test('deletes without asking on a console nobody sees', () {
      final plan = deleteBackups([FileEntry(path: 'a.jpg', hasBackup: true)]);
      expect(argsOf(plan), ['-delete_original!', 'a.jpg']);
    });

    test('has nothing to do when no file has a backup', () {
      expect(restoreBackups([FileEntry(path: 'a.jpg')]).hasWork, isFalse);
    });
  });

  group('export', () {
    test('asks for the format ExifTool prints natively', () {
      expect(exportCommand(ExportFormat.csv, ['a.jpg']).args, ['-csv', '-G1', 'a.jpg']);
      expect(exportCommand(ExportFormat.json, ['a.jpg']).args, ['-json', '-G1', 'a.jpg']);
      expect(exportCommand(ExportFormat.text, ['a.jpg']).args, ['-g1', '-a', 'a.jpg']);
      expect(ExportFormat.csv.extension, 'csv');
    });
  });
}
