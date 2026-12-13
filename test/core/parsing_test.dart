import 'package:exiftool_ui/core/command.dart';
import 'package:exiftool_ui/core/output_parser.dart';
import 'package:exiftool_ui/core/process_runner.dart';
import 'package:exiftool_ui/core/wildcards.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NameFilter', () {
    final names = [
      'IMG_0001.jpg',
      'IMG_0002.jpg',
      'IMG_12345.jpg',
      'DSC_001.jpg',
      'DSC_101.jpg',
      'photo 001.jpg',
      'img_0001.JPG',
    ];

    List<String> hit(String pattern) =>
        [for (final name in names) if (NameFilter.parse(pattern).matches(name)) name];

    test('the four wildcard patterns from the command notes', () {
      expect(hit('IMG_*.jpg'), ['IMG_0001.jpg', 'IMG_0002.jpg', 'IMG_12345.jpg', 'img_0001.JPG']);
      expect(hit('DSC_*.jpg'), ['DSC_001.jpg', 'DSC_101.jpg']);
      // Exactly four characters after IMG_: 0001 and 0002, not 12345.
      expect(hit('IMG_????.jpg'), ['IMG_0001.jpg', 'IMG_0002.jpg', 'img_0001.JPG']);
      // Anything that ends in 001.jpg, which IMG_0001.jpg does too.
      expect(hit('*001.jpg'), ['IMG_0001.jpg', 'DSC_001.jpg', 'photo 001.jpg', 'img_0001.JPG']);
    });

    test('several patterns at once, in the order of the list', () {
      expect(hit('IMG_????.jpg; DSC_*.jpg'), [
        'IMG_0001.jpg', 'IMG_0002.jpg', 'DSC_001.jpg', 'DSC_101.jpg', 'img_0001.JPG',
      ]);
      // Text without wildcards is searched for, letter case aside.
      expect(hit('IMG_0001.jpg，DSC_101.jpg'), ['IMG_0001.jpg', 'DSC_101.jpg', 'img_0001.JPG']);
      expect(hit('photo 001.jpg，DSC_101.jpg'), ['DSC_101.jpg', 'photo 001.jpg']);
    });

    test('a name with a space can be typed as it is', () {
      expect(hit('photo 001.jpg'), ['photo 001.jpg']);
      expect(hit('photo 001*.jpg'), ['photo 001.jpg']);
      expect(hit('photo 00?.jpg'), ['photo 001.jpg']);
      // A space between two wildcard patterns separates them.
      expect(hit('IMG_????.jpg DSC_*.jpg'), [
        'IMG_0001.jpg', 'IMG_0002.jpg', 'DSC_001.jpg', 'DSC_101.jpg', 'img_0001.JPG',
      ]);
    });

    test('text without wildcards is searched for', () {
      expect(hit('dsc'), ['DSC_001.jpg', 'DSC_101.jpg']);
      expect(hit('001'), ['IMG_0001.jpg', 'DSC_001.jpg', 'photo 001.jpg', 'img_0001.JPG']);
    });

    test('a dot in the pattern is a dot', () {
      expect(NameFilter.parse('IMG_0001.jpg').matches('IMG_0001xjpg'), isFalse);
      expect(NameFilter.parse('a+b').matches('aab'), isFalse);
      expect(NameFilter.parse('a+b').matches('a+b'), isTrue);
      expect(NameFilter.parse('(1).jpg').matches('x1x.jpg'), isFalse);
    });

    test('an empty filter shows everything', () {
      expect(NameFilter.parse('  ').isEmpty, isTrue);
      expect(NameFilter.parse('').matches('anything'), isTrue);
    });

    test('works with Chinese names', () {
      expect(NameFilter.parse('照片_*.jpg').matches('照片_001.jpg'), isTrue);
      expect(NameFilter.parse('照片_*.jpg').matches('图片_001.jpg'), isFalse);
    });
  });

  group('ExifOutput', () {
    ExifOutput parse(String stdout, String stderr, {Set<String> known = const {}}) =>
        ExifOutput.fromRunResult(
          RunResult(exitCode: 1, stdout: stdout, stderr: stderr, elapsed: Duration.zero),
          knownPaths: known,
        );

    test('collects the summary counts', () {
      final output = parse('    3 image files updated\n    1 image files unchanged\n', '');
      expect(output.count('image files updated'), 3);
      expect(output.count('image files unchanged'), 1);
    });

    test('tells errors and warnings apart and names their file', () {
      final output = parse(
        '    1 image files updated\n    2 files weren\'t updated due to errors\n',
        'Error: File not found - C:/photos/missing.jpg\n'
            'Warning: No writable tags set from C:/photos/plain.jpg\n',
        known: {r'C:\photos\missing.jpg', r'C:\photos\plain.jpg', r'C:\photos\ok.jpg'},
      );
      expect(output.messages, hasLength(2));
      expect(output.hasErrorFor(r'C:\photos\missing.jpg'), isTrue);
      expect(output.hasErrorFor(r'C:\photos\plain.jpg'), isFalse);
      expect(output.hasMessageFor(r'C:\photos\plain.jpg'), isTrue);
      expect(output.messagesFor(r'C:\photos\plain.jpg').single.text, 'No writable tags set');
      expect(output.hasMessageFor(r'C:\photos\ok.jpg'), isFalse);
      expect(output.general, isEmpty);
      expect(output.failed, isTrue);
    });

    test('finds the file inside a sentence', () {
      final output = parse(
        '',
        'Warning: No writable tags set from C:/photos/plain.jpg\n'
            'Error: Error opening file C:/photos/locked.jpg\n'
            'Error: Output file C:/photos/sorted/out.jpg already exists for C:/photos/source.jpg\n',
        known: {r'C:\photos\plain.jpg', r'C:\photos\locked.jpg', r'C:\photos\source.jpg'},
      );
      expect(output.messagesFor(r'C:\photos\plain.jpg').single.text, 'No writable tags set');
      expect(output.messagesFor(r'C:\photos\locked.jpg').single.text, 'Error opening file');
      expect(output.messagesFor(r'C:\photos\locked.jpg').single.isError, isTrue);
      // The new name is not a file the operation knows; the one that is
      // getting the name is the one the message is about.
      expect(output.messagesFor(r'C:\photos\source.jpg').single.text, 'Output file C:/photos/sorted/out.jpg already exists');
      expect(output.general, isEmpty);
    });

    test('does not match a file name that is part of a longer one', () {
      final output = parse(
        '',
        'Error: File not found - C:/photos/a.jpg_original\n',
        known: {r'C:\photos\a.jpg'},
      );
      expect(output.byPath, isEmpty);
      expect(output.messages.single.path, isNull);
    });

    test('keeps messages that are about no known file', () {
      final output = parse('', "Warning: Tag 'NoSuchTag' is not defined\nNothing to do.\n");
      expect(output.byPath, isEmpty);
      // The warning is listed once, as a message; the other line is what
      // is left for the log.
      expect(output.messages.single.path, isNull);
      expect(output.general, ['Nothing to do.']);
      expect(output.messages, hasLength(1));
    });

    test('does not mistake a dash inside a message for a file name', () {
      final output = parse('', "Warning: [minor] Tag 'x' is not defined - y\n", known: {});
      expect(output.messages.single.text, "[minor] Tag 'x' is not defined - y");
    });

    test('counts the same summary line twice', () {
      final output = parse('    1 image files updated\n    2 image files updated\n', '');
      expect(output.count('image files updated'), 3);
      expect(output.count('image files restored from original'), 0);
    });

    test('reads the lines of a rename dry run', () {
      final output = parse(
        "'C:/photos/a.jpg' --> 'C:/photos/20240115_103000.jpg'\n"
        "'C:/photos/b.jpg' --> 'C:/photos/20240115_103000-1.jpg'\n"
        '    0 image files updated\n',
        '',
      );
      expect(output.renames.map((line) => line.to), [
        'C:/photos/20240115_103000.jpg',
        'C:/photos/20240115_103000-1.jpg',
      ]);
    });

    test('a run that could not start counts as failed', () {
      final output = ExifOutput.fromRunResult(
        const RunResult(
          exitCode: -1, stdout: '', stderr: 'no such file', elapsed: Duration.zero, startFailed: true,
        ),
      );
      expect(output.failed, isTrue);
      expect(output.startFailed, isTrue);
    });
  });

  group('ExifCommand', () {
    test('accepts spaces and any Unicode in an argument', () {
      final command = ExifCommand(
        title: 't',
        args: ['-Artist=张 三', r'C:\照片\a & b.jpg'],
        display: const [],
      );
      expect(command.args, hasLength(2));
    });

    test('refuses a line break, which an argfile cannot hold', () {
      expect(
        () => ExifCommand(title: 't', args: ['-ImageDescription=第一行\n第二行'], display: const []),
        throwsA(isA<ArgFormatException>()),
      );
      expect(
        () => ExifCommand(title: 't', args: ['a\r'], display: const []),
        throwsA(isA<ArgFormatException>()),
      );
    });

    test('quotes only what a shell would need quoted', () {
      expect(quoteForShell('-overwrite_original'), '-overwrite_original');
      expect(quoteForShell('-AllDates=2024:01:15 10:30:00'), '"-AllDates=2024:01:15 10:30:00"');
      expect(quoteForShell(r'C:\照片 照片.jpg'), r'"C:\照片 照片.jpg"');
    });

    test('summarises a long file list', () {
      final files = [for (var index = 0; index < 5; index++) 'C:/p/file$index.jpg'];
      expect(summarizeFiles(files).text, 'file0.jpg file1.jpg file2.jpg …（共 5 个文件）');
      expect(summarizeFiles(files.take(2).toList()).text, 'file0.jpg file1.jpg');
      expect(summarizeFiles(const []).text, '');
    });

    test('shows the files of a command line as separate arguments', () {
      // Each name is quoted on its own, as it would have to be typed: a
      // quoted list would read as one file name with spaces in it.
      final command = ExifCommand(
        title: 't',
        args: const ['-AllDates=2024:01:15 10:30:00', 'C:/p/a b.jpg', 'C:/p/c.jpg'],
        display: ['-AllDates=2024:01:15 10:30:00', summarizeFiles(['C:/p/a b.jpg', 'C:/p/c.jpg'])],
      );
      expect(command.commandLine('exiftool'), 'exiftool "-AllDates=2024:01:15 10:30:00" "a b.jpg" c.jpg');
      // No files: nothing, not an empty pair of quotes.
      expect(
        ExifCommand(title: 't', args: const ['-ver'], display: ['-ver', summarizeFiles(const [])]).toString(),
        'exiftool -ver',
      );
    });
  });
}
