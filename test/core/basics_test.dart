import 'dart:convert';
import 'dart:io';

import 'package:exiftool_ui/core/command.dart';
import 'package:exiftool_ui/core/exiftool_locator.dart';
import 'package:exiftool_ui/core/model/file_entry.dart';
import 'package:exiftool_ui/core/scanning.dart';
import 'package:exiftool_ui/core/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/helpers.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('exiftool_ui_unit_'));
  tearDown(() => deleteTemp(temp));

  group('ArgFile', () {
    test('is UTF-8 without BOM, one argument per line', () async {
      final file = await ArgFile.create(['-Artist=张三', r'C:\照片 a.jpg'], directory: temp);
      final bytes = await file.file.readAsBytes();
      expect(bytes.take(3), isNot([0xEF, 0xBB, 0xBF]));
      expect(utf8.decode(bytes), '-Artist=张三\nC:\\照片 a.jpg\n');
      file.dispose();
      expect(file.file.existsSync(), isFalse);
    });
  });

  group('FileEntry', () {
    test('takes its columns from an ExifTool JSON object', () {
      final entry = FileEntry.fromTags(r'C:\p\a.jpg', {
        'SourceFile': 'C:/p/a.jpg',
        'System:FileSize': 1758,
        'ExifIFD:DateTimeOriginal': '2024:01:15 10:30:00',
        'System:FileModifyDate': '2026:12:12 18:05:02+08:00',
        'File:ImageWidth': 64,
        'File:ImageHeight': 48,
        'IFD0:Model': 'TestModel',
        'File:FileType': 'JPEG',
        'IFD0:Orientation': 6,
      });
      expect(entry.name, 'a.jpg');
      expect(entry.dateOriginal, DateTime(2024, 1, 15, 10, 30));
      expect(entry.shootingDate, entry.dateOriginal);
      expect(entry.fileModifyDate, DateTime(2026, 12, 12, 18, 5, 2));
      expect(entry.dimensions, '64×48');
      expect(entry.sizeLabel, '1.7 KB');
      expect(entry.orientation, 6);
      expect(entry.model, 'TestModel');
    });

    test('falls back to other dates when there is no shooting date', () {
      final entry = FileEntry(path: 'x.jpg')
        ..fileModifyDate = DateTime(2020);
      expect(entry.shootingDate, DateTime(2020));
      expect(entry.dateOf('filemodifydate'), DateTime(2020));
    });

    test('finds a tag by name whatever its group', () {
      expect(tagValue({'XMP-xmp:CreateDate': '2001:01:01 00:00:00'}, 'CreateDate'), '2001:01:01 00:00:00');
      expect(tagValue({'IFD0:Make': 'X'}, 'model'), isNull);
    });

    test('a stored tag wins over the value ExifTool computes from it', () {
      // Asking for -GPSLatitude gives both.
      final tags = {'EXIF:GPS:GPSLatitude': 10, 'Composite:GPSLatitude': 10};
      expect(tagValue(tags, 'GPSLatitude'), 10);
      expect(tagValue({'Composite:GPSLatitude': 10}, 'GPSLatitude'), 10);
      expect(tagValue({'Composite:GPSLatitude': 10}, 'GPSLongitude'), isNull);
    });
  });

  group('indexByPath', () {
    test('matches the path ExifTool reports with the path the app opened', () {
      final windowsStyle = Platform.isWindows ? r'C:\P\A.jpg' : '/p/A.jpg';
      final indexed = indexByPath([
        {'SourceFile': Platform.isWindows ? 'C:/p/a.jpg' : '/p/A.jpg'},
      ]);
      expect(indexed, contains(windowsStyle.toLowerCase().replaceAll('\\', '/')));
    });
  });

  group('scanFolderSync', () {
    test('lists media files, skips backups and hidden files', () {
      for (final name in [
        'a.jpg', 'b.JPG', 'a.jpg_original', '.hidden.jpg', 'notes.txt', 'c.png', 'd.mp4',
        'sub/e.heic', 'sub/Thumbs.db', 'noext',
      ]) {
        File(p.join(temp.path, name)).createSync(recursive: true);
      }

      final shallow = scanFolderSync(temp.path, const ScanOptions(recursive: false, allTypes: false));
      expect(shallow.map(p.basename).toList()..sort(), ['a.jpg', 'b.JPG', 'c.png', 'd.mp4']);

      final deep = scanFolderSync(temp.path, const ScanOptions(recursive: true, allTypes: false));
      expect(deep.map(p.basename).toList()..sort(), ['a.jpg', 'b.JPG', 'c.png', 'd.mp4', 'e.heic']);

      final everything = scanFolderSync(temp.path, const ScanOptions(recursive: true, allTypes: true));
      expect(everything.map(p.basename).toList()..sort(), [
        'Thumbs.db', 'a.jpg', 'b.JPG', 'c.png', 'd.mp4', 'e.heic', 'noext', 'notes.txt',
      ]);
    });

    test('an unreadable folder is skipped, not fatal', () {
      File(p.join(temp.path, 'a.jpg')).createSync();
      expect(scanFolderSync(p.join(temp.path, 'does-not-exist'), const ScanOptions(recursive: true, allTypes: true)), isEmpty);
    });
  });

  group('Settings', () {
    test('survives a round trip', () {
      final settings = Settings(
        exiftoolPath: r'D:\tools\exiftool.exe',
        overwriteOriginal: true,
        preserveModifyTime: true,
        renameFormat: '%Y-%m-%d%%-c.%%e',
        recentFolders: [r'C:\photos', r'D:\more'],
        recentDateTimes: ['2024-01-15 10:30:00', '2023-12-31 23:59:59'],
        themeMode: 'dark',
        includeAllTypes: true,
        recursiveScan: true,
        fileView: FileView.smallIcons,
      );
      expect(Settings.fromJson(jsonDecode(jsonEncode(settings.toJson()))).toJson(), settings.toJson());
    });

    test('falls back to defaults for anything missing or damaged', () {
      expect(Settings.fromJson(null).overwriteOriginal, isFalse);
      expect(Settings.fromJson({'overwriteOriginal': 'yes'}).overwriteOriginal, isFalse);
      expect(Settings.fromJson({'themeMode': 'neon'}).themeMode, 'system');
      expect(Settings.fromJson({'renameFormat': '  '}).renameFormat, Settings.defaultRenameFormat);
      // An old file with the former default moves to the new one.
      expect(
        Settings.fromJson({'renameFormat': '%Y%m%d_%H%M%S%%-c.%%e'}).renameFormat,
        Settings.defaultRenameFormat,
      );
      expect(Settings.fromJson({'recentFolders': 'not-a-list'}).recentFolders, isEmpty);
      expect(Settings.fromJson({'recentDateTimes': 'not-a-list'}).recentDateTimes, isEmpty);
      expect(Settings.fromJson({'fileView': 'list'}).fileView, FileView.list);
      expect(Settings.fromJson({'fileView': 'unknown'}).fileView, FileView.details);
      expect(
        Settings.fromJson({
          'recentDateTimes': [for (var day = 1; day <= 7; day++) '2024-01-0$day 10:00:00'],
        }).recentDateTimes,
        hasLength(5),
      );
    });

    test('remembers the newest folder first, without repeats, at most ten', () {
      final settings = Settings();
      for (var index = 0; index < 12; index++) {
        settings.rememberFolder('folder$index');
      }
      settings.rememberFolder('folder11');
      expect(settings.recentFolders.first, 'folder11');
      expect(settings.recentFolders, hasLength(10));
      expect(settings.recentFolders.where((item) => item == 'folder11'), hasLength(1));
    });
  });

  group('SettingsStore', () {
    test('saves and loads a file', () async {
      final file = p.join(temp.path, 'config', 'settings.json');
      final store = SettingsStore(givenPath: file);
      expect((await store.load()).overwriteOriginal, isFalse);
      await store.save(Settings(overwriteOriginal: true)..rememberFolder(r'C:\photos'));
      final loaded = await SettingsStore(givenPath: file).load();
      expect(loaded.overwriteOriginal, isTrue);
      expect(loaded.recentFolders, [r'C:\photos']);
    });

    test('a damaged file means defaults instead of a crash', () async {
      final file = p.join(temp.path, 'settings.json');
      File(file).writeAsString('{not json');
      expect((await SettingsStore(givenPath: file).load()).themeMode, 'system');
    });

    test('can be pointed at a file with an environment variable', () async {
      final file = p.join(temp.path, 'elsewhere.json');
      final store = SettingsStore(environment: {'EXIFTOOL_UI_SETTINGS': file});
      await store.save(Settings(themeMode: 'dark'));
      expect(File(file).existsSync(), isTrue);
    });
  });

  group('ExifToolLocator', () {
    // Normalised, because the locator builds the paths it compares with.
    String exe(String name) => p.normalize(p.join(temp.path, name));

    File touch(String path) => File(path)..createSync(recursive: true);

    test('prefers the configured path over everything else', () async {
      final asked = <List<String>>[];
      final configured = touch(exe('chosen/exiftool.exe')).path;
      final location = await ExifToolLocator(
        isWindows: true,
        environment: {},
        probe: (command) async {
          asked.add(command);
          return command.last == configured ? '13.68' : null;
        },
      ).locate(configuredPath: configured, searchRoots: [temp.path]);
      expect(location?.version, '13.68');
      expect(asked.single, [configured]);
      expect(location?.description, contains('设置'));
    });

    test('finds the copy next to the app, also in a parent folder', () async {
      final bundled = touch(exe('deep/build/exiftool/exiftool.exe')).path;
      final location = await ExifToolLocator(
        isWindows: true,
        environment: {},
        probe: (command) async => command.last == bundled ? '13.68' : null,
      ).locate(searchRoots: [p.join(temp.path, 'deep', 'build', 'runner', 'Debug')]);
      expect(location?.command, [bundled]);
      expect(location?.description, contains('程序目录随附'));
    });

    test('finds the bundled source tree and runs it through perl', () async {
      final script = touch(exe('exiftool-src/exiftool-master/exiftool')).path;
      final perl = touch(exe('bin/perl.exe')).path;
      final location = await ExifToolLocator(
        isWindows: true,
        environment: {'PATH': p.join(temp.path, 'bin')},
        probe: (command) async => command.last == script ? '13.68' : null,
      ).locate(searchRoots: [temp.path]);
      expect(location?.command, [perl, script]);
      expect(location?.kind, ExifToolKind.perlScript);
    });

    test('rejects a program that does not answer -ver with a version', () async {
      touch(exe('exiftool/exiftool.exe'));
      final location = await ExifToolLocator(
        isWindows: true,
        environment: {},
        probe: (_) async => 'ExifTool is a platform-independent Perl library...',
      ).locate(searchRoots: [temp.path]);
      expect(location, isNull);
    });

    test('gives up without saying where ExifTool is', () async {
      final location = await ExifToolLocator(
        isWindows: true,
        environment: {},
        probe: (_) async => null,
      ).locate(configuredPath: p.join(temp.path, 'missing.exe'));
      expect(location, isNull);
    });

    test('looks at the PATH last', () async {
      final onPath = touch(exe('tools/exiftool.exe')).path;
      final asked = <List<String>>[];
      final location = await ExifToolLocator(
        isWindows: true,
        environment: {'PATH': p.join(temp.path, 'tools')},
        probe: (command) async {
          asked.add(command);
          return command.last == onPath ? '13.68' : null;
        },
      ).locate(searchRoots: [p.join(temp.path, 'app')]);
      expect(location?.command, [onPath]);
      expect(asked.single, [onPath]);
    });
  });
}
