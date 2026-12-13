// Probes the ExifTool command-line behaviour that this app depends on.
//
// Usage (from the project root):
//   dart run tool/probe_exiftool.dart [--exiftool <exe>] [--perl <script>]
//
// Everything happens inside a freshly created temporary directory. The report
// is written there as UTF-8 and its path is printed. Running the same script on
// Linux (--perl <path to the exiftool script>) confirms that ExifTool behaves
// the same way there.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class RunResult {
  RunResult({
    required this.exitCode,
    required this.stdoutBytes,
    required this.stderrBytes,
    required this.millis,
  });

  final int exitCode;
  final List<int> stdoutBytes;
  final List<int> stderrBytes;
  final int millis;

  bool get stdoutIsUtf8 => _isUtf8(stdoutBytes);

  String get stdoutText => utf8.decode(stdoutBytes, allowMalformed: true);
  String get stderrText => utf8.decode(stderrBytes, allowMalformed: true);
}

bool _isUtf8(List<int> bytes) {
  try {
    utf8.decode(bytes);
    return true;
  } on FormatException {
    return false;
  }
}

String _indent(String text) {
  final out = StringBuffer();
  for (final line in text.split('\n')) {
    out.writeln('  | ${line.replaceAll('\r', '')}');
  }
  return out.toString();
}

String _short(Object? value) {
  final text = jsonEncode(value);
  return text.length > 90 ? '${text.substring(0, 87)}...' : text;
}

class Probe {
  Probe(this.command, this.sample);

  /// The executable plus any fixed leading arguments (e.g. perl + script).
  final List<String> command;
  final List<int> sample;
  final report = StringBuffer();
  late final Directory root = Directory.systemTemp.createTempSync('exiftool_probe_');
  int _argFileCount = 0;

  String get sep => p.separator;

  RunResult run(List<String> args) {
    final watch = Stopwatch()..start();
    final result = Process.runSync(
      command.first,
      [...command.skip(1), ...args],
      stdoutEncoding: null,
      stderrEncoding: null,
    );
    return RunResult(
      exitCode: result.exitCode,
      stdoutBytes: result.stdout as List<int>,
      stderrBytes: result.stderr as List<int>,
      millis: watch.elapsedMilliseconds,
    );
  }

  String writeArgFile(List<String> lines) {
    final file = File(p.join(root.path, '_probe_args_${_argFileCount++}.txt'));
    file.writeAsBytesSync(utf8.encode('${lines.join('\n')}\n'));
    return file.path;
  }

  /// Runs ExifTool with [lines] in a UTF-8 argfile. Anything in [tail] goes on
  /// the real command line after the argfile (for -common_args).
  RunResult runArgFile(List<String> lines, {List<String> tail = const []}) =>
      run(['-@', writeArgFile(lines), ...tail]);

  void heading(String text) => report.writeln('\n\n======== $text ========');

  void note(String text) => report.writeln('  NOTE: $text');

  void record(String title, List<String> command, RunResult result) {
    report.writeln();
    report.writeln('### $title');
    report.writeln('  > ${command.join(' ')}');
    report.writeln('  exit=${result.exitCode} ms=${result.millis} stdoutUtf8=${result.stdoutIsUtf8}');
    if (result.stdoutBytes.isNotEmpty) {
      report.writeln('  --- stdout');
      report.write(_indent(result.stdoutText));
    }
    _recordStderr(result);
  }

  void _recordStderr(RunResult result) {
    if (result.stderrBytes.isNotEmpty) {
      report.writeln('  --- stderr');
      report.write(_indent(result.stderrText));
    }
  }

  /// Records a JSON read: command, compact per-file output, stderr.
  void recordRead(
    String title,
    List<String> paths, {
    List<String> tags = const [],
    List<String> extra = const [],
  }) {
    final result = runArgFile(['-json', '-G1', ...extra, ...tags, ...paths]);
    report.writeln();
    report.writeln('### $title');
    report.writeln('  > -json -G1 ${[...extra, ...tags].join(' ')} <${paths.length} files>');
    report.writeln('  exit=${result.exitCode} ms=${result.millis} stdoutUtf8=${result.stdoutIsUtf8}');
    Object? data;
    try {
      data = jsonDecode(result.stdoutText);
    } on FormatException {
      report.writeln('  (stdout is not JSON) ${result.stdoutText.trim()}');
    }
    if (data is! List) {
      report.writeln('  (JSON is not a list) $data');
    } else {
      final names = {for (final path in paths) _norm(path): p.basename(path)};
      final seen = <String>{};
      for (final item in data) {
        if (item is! Map) continue;
        final source = item['SourceFile']?.toString() ?? '';
        final key = _norm(source);
        seen.add(key);
        final buffer = StringBuffer();
        item.forEach((tag, value) {
          buffer.write('${buffer.isEmpty ? '' : ' | '}$tag=${_short(value)}');
        });
        report.writeln('  ${names[key] ?? source}: $buffer');
      }
      for (final key in names.keys) {
        if (!seen.contains(key)) report.writeln('  MISSING FROM OUTPUT: ${names[key]}');
      }
    }
    _recordStderr(result);
  }

  void listDir(String sub) {
    final dir = Directory(p.join(root.path, sub));
    final entries = dir.existsSync()
        ? (dir.listSync()..sort((a, b) => a.path.compareTo(b.path)))
        : <FileSystemEntity>[];
    report.writeln('  --- dir "$sub": ${entries.map((e) => p.basename(e.path)).join(', ')}');
  }

  /// Creates sample files in [sub] (relative to the temp root) and returns
  /// their absolute paths.
  List<String> make(String sub, List<String> names) {
    final dir = Directory(p.join(root.path, sub))..createSync(recursive: true);
    return [
      for (final name in names)
        (File(p.join(dir.path, name))..writeAsBytesSync(sample)).path,
    ];
  }

  static String _norm(String path) =>
      p.normalize(path).replaceAll('\\', '/').toLowerCase();

  DateTime mtime(String path) => File(path).lastModifiedSync();

  // ------------------------------------------------------------------

  Future<void> runAll() async {
    report
      ..writeln('ExifTool probe')
      ..writeln('started=${DateTime.now().toIso8601String()}')
      ..writeln('platform=${Platform.operatingSystem} locale=${Platform.localeName}')
      ..writeln('dart=${Platform.version}')
      ..writeln('command=${command.join(' ')}')
      ..writeln('temp=${root.path}');

    // ------------------------------------------------------------ P0
    heading('P0 version and start-up cost');
    record('P0 -ver', ['-ver'], run(['-ver']));
    final verTimes = [for (var i = 0; i < 5; i++) run(['-ver']).millis];
    note('-ver x5 ms: $verTimes');

    // ------------------------------------------------------------ P1
    heading('P1 UTF-8 argfile with awkward file names (read)');
    final names = <String>[
      'IMG_0001.jpg',
      'IMG_0002.jpg',
      '测试 照片 3.jpg',
      "DSC_0004 & it's.jpg",
      '-dash 5.jpg',
      '#hash 6.jpg',
      '(paren) 7.jpg',
      'a=b, c;d!g.jpg',
      '中文，全角。jpg',
      'emoji 😀.jpg',
      '+plus.jpg',
      '@at.jpg',
      '%percent%.jpg',
    ];
    final paths = make('p1', names);
    final noteTxt = (File(p.join(root.path, 'note.txt'))..writeAsStringSync('x\n')).path;
    recordRead('P1a argfile', paths, tags: ['-FileName']);
    record(
      'P1b direct command-line arguments',
      ['-json', '-G1', '-FileName', ...names],
      run(['-json', '-G1', '-FileName', ...paths]),
    );

    // ------------------------------------------------------------ P2
    heading('P2 encoding of non-JSON output (file given through an argfile)');
    final chinese = paths[2];
    final r2a = runArgFile(['-T', '-FileName', chinese]);
    report.writeln('P2a -T via argfile: exit=${r2a.exitCode} utf8=${r2a.stdoutIsUtf8} text=${r2a.stdoutText.trim()}');
    final r2b = runArgFile(['-csv', '-FileName', chinese]);
    report.writeln('P2b -csv via argfile: exit=${r2b.exitCode} utf8=${r2b.stdoutIsUtf8} text=${r2b.stdoutText.trim()}');
    final r2c = runArgFile(['-FileName', chinese]);
    report.writeln('P2c text via argfile: exit=${r2c.exitCode} utf8=${r2c.stdoutIsUtf8} text=${r2c.stdoutText.trim()}');

    // ------------------------------------------------------------ P3
    heading('P3 a different value per file in one invocation');
    final f1 = paths[0];
    final f2 = paths[1];
    final f3 = chinese;
    const dateTags = ['-DateTimeOriginal', '-CreateDate', '-ModifyDate'];
    record('P3a -execute segments, flags repeated in each segment', [
      '-overwrite_original', '-AllDates=2024:01:15 10:00:00', names[0], '-execute',
      '-overwrite_original', '-AllDates=2024:01:15 10:00:10', names[1], '-execute',
      '-P', '-AllDates=2024:01:15 10:00:20', names[2], '-execute',
    ], runArgFile([
      '-overwrite_original', '-AllDates=2024:01:15 10:00:00', f1, '-execute',
      '-overwrite_original', '-AllDates=2024:01:15 10:00:10', f2, '-execute',
      '-P', '-AllDates=2024:01:15 10:00:20', f3, '-execute',
    ]));
    recordRead('P3a read back', [f1, f2, f3], tags: dateTags);
    listDir('p1');

    final seq = make('seq', ['seq_a.jpg', 'seq_b.jpg']);
    record('P3b sequential assignments without -execute', [
      '-overwrite_original', '-AllDates=2024:02:01 08:00:00', 'seq_a.jpg',
      '-AllDates=2024:02:01 08:00:30', 'seq_b.jpg',
    ], runArgFile([
      '-overwrite_original',
      '-AllDates=2024:02:01 08:00:00', seq[0],
      '-AllDates=2024:02:01 08:00:30', seq[1],
    ]));
    recordRead('P3b read back', seq, tags: dateTags);

    // ------------------------------------------------------------ P16
    heading('P16 failures: a missing file and a non-image');
    final missing = p.join(root.path, 'does_not_exist.jpg');
    record('P16a JSON read of a missing file', ['-json', '-n', '-FileName', '<missing>'], runArgFile([
      '-json', '-n', '-FileName', missing,
    ]));
    recordRead('P16a-b JSON read mixing a missing file and good files', [f1, missing, f2], tags: ['-FileName']);
    record('P16b write, one segment per file', [
      '-overwrite_original', '-AllDates=2024:03:01 09:00:00', names[0], '-execute',
      '-overwrite_original', '-AllDates=2024:03:01 09:00:00', 'does_not_exist.jpg', '-execute',
      '-overwrite_original', '-AllDates=2024:03:01 09:00:00', 'note.txt', '-execute',
    ], runArgFile([
      '-overwrite_original', '-AllDates=2024:03:01 09:00:00', f1, '-execute',
      '-overwrite_original', '-AllDates=2024:03:01 09:00:00', missing, '-execute',
      '-overwrite_original', '-AllDates=2024:03:01 09:00:00', noteTxt, '-execute',
    ]));
    record('P16c write, one segment for all files', [
      '-overwrite_original', '-AllDates=2024:03:02 09:00:00', names[0], 'does_not_exist.jpg', 'note.txt',
    ], runArgFile([
      '-overwrite_original', '-AllDates=2024:03:02 09:00:00', f1, missing, noteTxt,
    ]));
    record('P16d -common_args on the real command line after the argfile', [
      '-@ <argfile>', '-common_args', '-overwrite_original',
    ], runArgFile([
      '-AllDates=2024:03:03 09:00:00', f1, '-execute',
      '-AllDates=2024:03:03 09:00:05', f2, '-execute',
    ], tail: ['-common_args', '-overwrite_original']));
    listDir('p1');

    // ------------------------------------------------------------ P6
    heading('P6 interval shift');
    final shifts = make('shift', ['shift_1.jpg', 'shift_2.jpg', 'shift_3.jpg', 'shift_4.jpg']);
    record('P6 base date for the shift tests', [
      '-overwrite_original', '-AllDates=2024:01:15 10:00:00', '<4 files>',
    ], runArgFile(['-overwrite_original', '-AllDates=2024:01:15 10:00:00', ...shifts]));
    record('P6a set then shift in ONE command (expected NOT to work)', [
      '-overwrite_original', '-AllDates=2024:01:15 10:00:00',
      r'-AllDates+<0:0:${filesequence;$_*=10}', '<4 files>',
    ], runArgFile([
      '-overwrite_original',
      '-AllDates=2024:01:15 10:00:00',
      r'-AllDates+<0:0:${filesequence;$_*=10}',
      ...shifts,
    ]));
    record('P6b interval shift +1 day, -1:2:3 4:5:6, +0:0:0 0:0:10', [
      '-overwrite_original', '-AllDates+=0:0:1 0:0:0', '<4 files>', '-execute',
      '-overwrite_original', '-AllDates-=1:2:3 4:5:6', 'shift_1.jpg', '-execute',
      '-overwrite_original', '-AllDates+=0:0:0 0:0:10', 'shift_2.jpg', '-execute',
    ], runArgFile([
      '-overwrite_original', '-AllDates+=0:0:1 0:0:0', ...shifts, '-execute',
      '-overwrite_original', '-AllDates-=1:2:3 4:5:6', shifts[0], '-execute',
      '-overwrite_original', '-AllDates+=0:0:0 0:0:10', shifts[1], '-execute',
    ]));
    recordRead('P6b read back', shifts, tags: dateTags);

    // ------------------------------------------------------------ P5
    heading('P5 file system dates');
    final nodates = make('fs', ['nodates.jpg'])[0];
    record('P5a -FileCreateDate<DateTimeOriginal -FileModifyDate<DateTimeOriginal', [
      '-overwrite_original', '-FileCreateDate<DateTimeOriginal', '-FileModifyDate<DateTimeOriginal',
      '<4 files with dates>', 'nodates.jpg',
    ], runArgFile([
      '-overwrite_original',
      '-FileCreateDate<DateTimeOriginal',
      '-FileModifyDate<DateTimeOriginal',
      ...shifts,
      nodates,
    ]));
    recordRead(
      'P5a read back',
      [...shifts, nodates],
      tags: ['-DateTimeOriginal', '-FileModifyDate', '-FileCreateDate'],
      extra: ['-n'],
    );
    record('P5b -AllDates<FileModifyDate', [
      '-overwrite_original', '-AllDates<FileModifyDate', 'nodates.jpg',
    ], runArgFile(['-overwrite_original', '-AllDates<FileModifyDate', nodates]));
    recordRead('P5b read back', [nodates], tags: ['-DateTimeOriginal', '-OffsetTimeOriginal', '-FileModifyDate']);

    // ------------------------------------------------------------ P27
    heading('P27 -P keeps the modify time');
    file(nodates).setLastModifiedSync(DateTime(2020, 6, 1, 12));
    final before = mtime(nodates);
    record('P27a -P -overwrite_original', [
      '-P', '-overwrite_original', '-Artist=with P', 'nodates.jpg',
    ], runArgFile(['-P', '-overwrite_original', '-Artist=with P', nodates]));
    note('mtime before=$before after=${mtime(nodates)}');
    record('P27b -P without -overwrite_original', [
      '-P', '-Artist=with P and backup', 'nodates.jpg',
    ], runArgFile(['-P', '-Artist=with P and backup', nodates]));
    note('mtime before=$before after=${mtime(nodates)}');
    listDir('fs');

    // ------------------------------------------------------------ P8
    heading('P8 backups: exiftool utility options with explicit files');
    final bk = make('bk', ['bk_a.jpg', 'bk_b.jpg', 'bk_c.jpg']);
    record('P8a default write creates backups', [
      '-Artist=second write', 'bk_a.jpg bk_b.jpg bk_c.jpg',
    ], runArgFile(['-Artist=second write', ...bk]));
    listDir('bk');
    record('P8b -restore_original with file arguments', [
      '-restore_original', 'bk_a.jpg bk_b.jpg',
    ], runArgFile(['-restore_original', bk[0], bk[1]]));
    recordRead('P8b read back', bk, tags: ['-Artist']);
    listDir('bk');
    record('P8c -delete_original! with file arguments', [
      '-delete_original!', 'bk_a.jpg bk_b.jpg bk_c.jpg',
    ], runArgFile(['-delete_original!', ...bk]));
    listDir('bk');

    // ------------------------------------------------------------ P34
    heading('P34 rename: dry run with -TestName< and the real rename');
    const fmt = '%Y%m%d_%H%M%S%%-c.%%e';
    List<String> prepared(String sub) {
      final files = make(sub, ['a.jpg', 'b.jpg', 'c.jpg', '中文 d.jpg']);
      runArgFile([
        '-overwrite_original', '-AllDates=2024:05:01 12:00:00', files[0], '-execute',
        '-overwrite_original', '-AllDates=2024:05:01 12:00:00', files[1], '-execute',
        '-overwrite_original', '-AllDates=2024:05:01 12:00:05', files[2], '-execute',
      ]);
      return files;
    }

    final dry = prepared('rn_dry');
    record('P34a dry run: -TestName<DateTimeOriginal', [
      '-TestName<DateTimeOriginal', '-d', fmt, 'a.jpg b.jpg c.jpg 中文 d.jpg',
    ], runArgFile(['-TestName<DateTimeOriginal', '-d', fmt, ...dry]));
    listDir('rn_dry');
    final dest = Directory(p.join(root.path, 'rn_dest'))..createSync();
    record('P34b dry run moving to another directory', [
      '-TestName<DateTimeOriginal', '-d', '<dest>/%Y-%m-%d-%%f%%-c.%%e', '<4 files>',
    ], runArgFile(['-TestName<DateTimeOriginal', '-d', '${dest.path}$sep%Y-%m-%d-%%f%%-c.%%e', ...dry]));
    listDir('rn_dry');
    listDir('rn_dest');
    record('P34b2 dry run with Chinese text in the format', [
      '-TestName<DateTimeOriginal', '-d', '照片_%Y%m%d%%-c.%%e', '<4 files>',
    ], runArgFile(['-TestName<DateTimeOriginal', '-d', '照片_%Y%m%d%%-c.%%e', ...dry]));
    record('P34b3 dry run with the file-modify date as source', [
      '-TestName<FileModifyDate', '-d', '%Y%m%d_%H%M%S%%-c.%%e', '中文 d.jpg',
    ], runArgFile(['-TestName<FileModifyDate', '-d', '%Y%m%d_%H%M%S%%-c.%%e', dry[3]]));

    final real = prepared('rn_real');
    record('P34c real rename WITHOUT -overwrite_original', [
      '-FileName<DateTimeOriginal', '-d', fmt, 'a.jpg b.jpg c.jpg 中文 d.jpg',
    ], runArgFile(['-FileName<DateTimeOriginal', '-d', fmt, ...real]));
    listDir('rn_real');

    final real2 = prepared('rn_real2');
    record('P34d real rename WITH -overwrite_original', [
      '-overwrite_original', '-FileName<DateTimeOriginal', '-d', fmt, '<4 files>',
    ], runArgFile(['-overwrite_original', '-FileName<DateTimeOriginal', '-d', fmt, ...real2]));
    listDir('rn_real2');
    final renamed = Directory(p.join(root.path, 'rn_real2')).listSync().whereType<File>().map((f) => f.path).toList();
    record('P34e dry run when the new name is the same as the old name', [
      '-TestName<DateTimeOriginal', '-d', fmt, '<renamed files>',
    ], runArgFile(['-TestName<DateTimeOriginal', '-d', fmt, ...renamed]));

    // ------------------------------------------------------------ P9
    heading('P9 thumbnail and preview extraction');
    final th = make('thumb', ['with_thumb.jpg', 'no_thumb.jpg', '中文 缩略图.jpg']);
    record('P9a write a thumbnail', [
      '-ThumbnailImage<=<sample>', 'with_thumb.jpg 中文 缩略图.jpg',
    ], runArgFile(['-ThumbnailImage<=${th[0]}', th[0], th[2]]));
    final thumbs = Directory(p.join(root.path, 'thumbs'))..createSync();
    record('P9b extract thumbnail and previews in one command', [
      '-b', '-JpgFromRaw', '-PreviewImage', '-OtherImage', '-ThumbnailImage',
      '-w!', '<thumbs>/%f%-c.jpg', '<3 files>',
    ], runArgFile([
      '-b', '-JpgFromRaw', '-PreviewImage', '-OtherImage', '-ThumbnailImage',
      '-w!', '${thumbs.path}$sep%f%-c.jpg', ...th,
    ]));
    listDir('thumbs');
    final thumbs2 = Directory(p.join(root.path, 'thumbs2'))..createSync();
    record('P9c extract for a file without any embedded image', [
      '-b', '-JpgFromRaw', '-PreviewImage', '-OtherImage', '-ThumbnailImage',
      '-w!', '<thumbs2>/%f%-c.jpg', 'no_thumb.jpg',
    ], runArgFile([
      '-b', '-JpgFromRaw', '-PreviewImage', '-OtherImage', '-ThumbnailImage',
      '-w!', '${thumbs2.path}$sep%f%-c.jpg',
      th[1],
    ]));
    listDir('thumbs2');

    // ------------------------------------------------------------ P12
    heading('P12 GPS');
    final gps = make('gps', ['g1.jpg', 'g2.jpg', 'g3.jpg']);
    const gpsTags = ['-GPSLatitude', '-GPSLatitudeRef', '-GPSLongitude', '-GPSLongitudeRef'];
    record('P12a with explicit refs', [
      '-overwrite_original', '-GPSLatitude=39.9042', '-GPSLatitudeRef=N',
      '-GPSLongitude=116.4074', '-GPSLongitudeRef=E', 'g1.jpg',
    ], runArgFile([
      '-overwrite_original',
      '-GPSLatitude=39.9042', '-GPSLatitudeRef=N',
      '-GPSLongitude=116.4074', '-GPSLongitudeRef=E',
      gps[0],
    ]));
    record('P12b negative values, no refs', [
      '-overwrite_original', '-GPSLatitude=-33.8688', '-GPSLongitude=-151.2093', 'g3.jpg',
    ], runArgFile(['-overwrite_original', '-GPSLatitude=-33.8688', '-GPSLongitude=-151.2093', gps[2]]));
    recordRead('P12 read back (-n)', gps, tags: gpsTags, extra: ['-n']);
    record('P12c out-of-range value', [
      '-overwrite_original', '-GPSLatitude=99', 'g1.jpg',
    ], runArgFile(['-overwrite_original', '-GPSLatitude=99', gps[0]]));
    recordRead('P12c read back (-n)', [gps[0]], tags: gpsTags, extra: ['-n']);
    record('P12d clear GPS', ['-overwrite_original', '-GPS:all=', 'g1.jpg'], runArgFile(['-overwrite_original', '-GPS:all=', gps[0]]));
    recordRead('P12d read back (-n)', [gps[0]], tags: gpsTags, extra: ['-n']);

    // ------------------------------------------------------------ P33
    heading('P33 orientation: write, then keep it while stripping');
    final orient = make('orient', ['o1.jpg', 'o2.jpg', 'o3.jpg', 'o4.jpg']);
    record('P33a write -Orientation=6', [
      '-overwrite_original', '-Orientation=6', 'o1.jpg',
    ], runArgFile(['-overwrite_original', '-Orientation=6', orient[0]]));
    record('P33b write -exif:Orientation="Rotate 90 CW"', [
      '-overwrite_original', '-exif:Orientation=Rotate 90 CW', 'o2.jpg',
    ], runArgFile(['-overwrite_original', '-exif:Orientation=Rotate 90 CW', orient[1]]));
    recordRead('P33 read back', orient.take(2).toList(), tags: ['-Orientation']);
    recordRead('P33 read back (-n)', orient.take(2).toList(), tags: ['-Orientation'], extra: ['-n']);

    record('P33c write -n -Orientation=6 (numeric with -n)', [
      '-overwrite_original', '-n', '-Orientation=6', 'o3.jpg',
    ], runArgFile(['-overwrite_original', '-n', '-Orientation=6', orient[2]]));
    recordRead('P33 read back', orient.take(3).toList(), tags: ['-Orientation']);
    recordRead('P33 read back (-n)', orient.take(3).toList(), tags: ['-Orientation'], extra: ['-n']);

    // ------------------------------------------------------------ P10
    heading('P10 strip metadata with keep options');
    final strip = make('strip', ['s_all.jpg', 's_exif.jpg', 's_orient.jpg', 's_exif_nogps.jpg', 's_ref.jpg', 's_icc.jpg']);
    record('P10 prepare', [
      '-overwrite_original', '-Make -Model -exif:Orientation="Rotate 90 CW" -Artist -Copyright -XMP-dc:Title -Keywords -GPS*', '<6 files>',
    ], runArgFile([
      '-overwrite_original',
      '-Make=TestMake', '-Model=TestModel', '-exif:Orientation=Rotate 90 CW', '-Artist=me', '-Copyright=mine',
      '-XMP-dc:Title=tt', '-Keywords=kw', '-GPSLatitude=10', '-GPSLatitudeRef=N',
      '-GPSLongitude=20', '-GPSLongitudeRef=E',
      ...strip,
    ]));
    const icc = r'C:\Windows\System32\spool\drivers\color\sRGB Color Space Profile.icm';
    if (File(icc).existsSync()) {
      record('P10 prepare ICC profile', ['-ICC_Profile<=<sRGB icc>', 's_icc.jpg'], runArgFile(['-ICC_Profile<=$icc', strip[5]]));
    } else {
      note('no system sRGB profile found; ICC keep test skipped');
    }
    const stripTags = [
      '-Make', '-Orientation', '-Artist', '-Copyright', '-XMP-dc:Title', '-Keywords', '-GPSLatitude',
      '-ICC_Profile:ProfileDescription',
    ];
    recordRead('P10 prepare read back', [strip[1], strip[5]], tags: stripTags);
    record('P10a -All=', ['-overwrite_original', '-All=', 's_all.jpg'], runArgFile(['-overwrite_original', '-All=', strip[0]]));
    record('P10b -All= --exif:all', ['-overwrite_original', '-All=', '--exif:all', 's_exif.jpg'], runArgFile(['-overwrite_original', '-All=', '--exif:all', strip[1]]));
    record('P10c -All= --Orientation', ['-overwrite_original', '-All=', '--Orientation', 's_orient.jpg'], runArgFile(['-overwrite_original', '-All=', '--Orientation', strip[2]]));
    record('P10d -All= --exif:all -gps:all=', ['-overwrite_original', '-All=', '--exif:all', '-gps:all=', 's_exif_nogps.jpg'], runArgFile(['-overwrite_original', '-All=', '--exif:all', '-gps:all=', strip[3]]));
    record('P10e -All= --exif:all --icc_profile:all', [
      '-overwrite_original', '-All=', '--exif:all', '--icc_profile:all', 's_icc.jpg',
    ], runArgFile(['-overwrite_original', '-All=', '--exif:all', '--icc_profile:all', strip[5]]));
    recordRead('P10 read back', [strip[0], strip[1], strip[2], strip[3], strip[5]], tags: stripTags);

    // ------------------------------------------------------------ P11
    heading('P11 copy tags from a reference file');
    final ref = strip[4];
    final copies = make('copy', ['c_all.jpg', 'c_nogps_a.jpg', 'c_nogps_b.jpg', 'c_nogps_c.jpg', 'c_gps.jpg']);
    record('P11a -TagsFromFile ref -All:All', [
      '-overwrite_original', '-TagsFromFile', 's_ref.jpg', '-All:All', 'c_all.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-All:All', copies[0]]));
    record('P11b copy all, exclusion AFTER -All:All', [
      '-TagsFromFile', 'ref', '-All:All', '--gps:all', 'c_nogps_a.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-All:All', '--gps:all', copies[1]]));
    record('P11c copy all, exclusion BEFORE -All:All', [
      '-TagsFromFile', 'ref', '--gps:all', '-All:All', 'c_nogps_b.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '--gps:all', '-All:All', copies[2]]));
    record('P11d copy all, exclusion before -TagsFromFile', [
      '--gps:all', '-TagsFromFile', 'ref', '-All:All', 'c_nogps_c.jpg',
    ], runArgFile(['-overwrite_original', '--gps:all', '-TagsFromFile', ref, '-All:All', copies[3]]));
    record('P11e copy only GPS', [
      '-overwrite_original', '-TagsFromFile', 'ref', '-GPS:all', 'c_gps.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-GPS:all', copies[4]]));
    recordRead('P11 read back', [ref, ...copies], tags: stripTags);

    // ------------------------------------------------------------ P35
    heading('P35 documented ways to keep single tags and to exclude GPS from a copy');
    final keep = make('keep', ['k_orient.jpg', 'k_exif_nogps.jpg', 'k_orient_icc.jpg', 'k_xmp.jpg', 'k_iptc.jpg']);
    runArgFile([
      '-overwrite_original',
      '-Make=TestMake', '-Model=TestModel', '-exif:Orientation=Rotate 90 CW', '-Artist=me', '-Copyright=mine',
      '-XMP-dc:Title=tt', '-Keywords=kw', '-GPSLatitude=10', '-GPSLatitudeRef=N',
      '-GPSLongitude=20', '-GPSLongitudeRef=E',
      ...keep,
    ]);
    if (File(icc).existsSync()) runArgFile(['-overwrite_original', '-ICC_Profile<=$icc', keep[2]]);
    record('P35a -All= -TagsFromFile @ -Orientation', [
      '-overwrite_original', '-All=', '-TagsFromFile', '@', '-Orientation', 'k_orient.jpg',
    ], runArgFile(['-overwrite_original', '-All=', '-TagsFromFile', '@', '-Orientation', keep[0]]));
    record('P35b -All= -TagsFromFile @ -exif:all --gps:all', [
      '-overwrite_original', '-All=', '-TagsFromFile', '@', '-exif:all', '--gps:all', 'k_exif_nogps.jpg',
    ], runArgFile(['-overwrite_original', '-All=', '-TagsFromFile', '@', '-exif:all', '--gps:all', keep[1]]));
    record('P35c -All= -TagsFromFile @ -Orientation -ICC_Profile', [
      '-overwrite_original', '-All=', '-TagsFromFile', '@', '-Orientation', '-ICC_Profile', 'k_orient_icc.jpg',
    ], runArgFile(['-overwrite_original', '-All=', '-TagsFromFile', '@', '-Orientation', '-ICC_Profile', keep[2]]));
    record('P35d -All= --xmp:all', ['-overwrite_original', '-All=', '--xmp:all', 'k_xmp.jpg'], runArgFile(['-overwrite_original', '-All=', '--xmp:all', keep[3]]));
    record('P35e -All= --iptc:all', ['-overwrite_original', '-All=', '--iptc:all', 'k_iptc.jpg'], runArgFile(['-overwrite_original', '-All=', '--iptc:all', keep[4]]));
    recordRead('P35 strip read back', keep, tags: stripTags);

    final copy2 = make('copy2', ['d_a.jpg', 'd_b.jpg', 'd_c.jpg', 'd_d.jpg', 'd_e.jpg']);
    record('P35f copy -TagsFromFile ref -All --gps:all', [
      '-overwrite_original', '-TagsFromFile', 'ref', '-All', '--gps:all', 'd_a.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-All', '--gps:all', copy2[0]]));
    record('P35g copy -TagsFromFile ref -exif:all --gps:all, then -xmp:all -iptc:all', [
      '-overwrite_original', '-TagsFromFile', 'ref', '-exif:all', '--gps:all', '-xmp:all', '-iptc:all', 'd_b.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-exif:all', '--gps:all', '-xmp:all', '-iptc:all', copy2[1]]));
    record('P35h copy -TagsFromFile ref -All:All, then -GPS:all=', [
      '-overwrite_original', '-TagsFromFile', 'ref', '-All:All', '-GPS:all=', 'd_c.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-All:All', '-GPS:all=', copy2[2]]));
    record('P35i copy -TagsFromFile ref -All:all --gps:all', [
      '-overwrite_original', '-TagsFromFile', 'ref', '-All:all', '--gps:all', 'd_d.jpg',
    ], runArgFile(['-overwrite_original', '-TagsFromFile', ref, '-All:all', '--gps:all', copy2[3]]));
    record('P35j copy -TagsFromFile ref -exif:all --gps:all -icc_profile:all -xmp:all -iptc:all', [
      '-overwrite_original', '-TagsFromFile', 'ref', '-exif:all', '--gps:all',
      '-icc_profile:all', '-xmp:all', '-iptc:all', 'd_e.jpg',
    ], runArgFile([
      '-overwrite_original', '-TagsFromFile', ref, '-exif:all', '--gps:all',
      '-icc_profile:all', '-xmp:all', '-iptc:all', copy2[4],
    ]));
    recordRead('P35 copy read back', [ref, ...copy2], tags: stripTags);

    // ------------------------------------------------------------ P13
    heading('P13 editing common tags, with per-tag timing');
    final tagFiles = make('tags', ['t1.jpg', 't2.jpg', 't3.jpg', 't4.jpg', 't5.jpg', 't6.jpg', 't7.jpg', 't8.jpg']);
    final single = <String, List<String>>{
      'Artist': ['-Artist=me'],
      'Copyright': ['-Copyright=mine'],
      'ImageDescription': ['-ImageDescription=desc'],
      'Title (XMP)': ['-Title=tt'],
      'Rating': ['-Rating=4'],
      'Subject': ['-Subject=sub1', '-Subject=sub2'],
      'Keywords (IPTC)': ['-Keywords=one', '-Keywords=two'],
      'Orientation': ['-Orientation=6'],
    };
    var index = 0;
    for (final entry in single.entries) {
      final target = tagFiles[index++];
      final result = runArgFile(['-overwrite_original', ...entry.value, target]);
      report.writeln('P13 write ${entry.key.padRight(18)} exit=${result.exitCode} ms=${result.millis} ${result.stderrText.trim()}');
    }
    recordRead('P13 read back', tagFiles, tags: [
      '-Artist', '-Copyright', '-ImageDescription', '-Title', '-Rating', '-Subject', '-Keywords', '-Orientation',
    ]);
    final combined = runArgFile([
      '-overwrite_original',
      '-Artist=me', '-Copyright=mine', '-Title=tt', '-Rating=4',
      '-Subject=sub1', '-Subject=sub2', '-Keywords=one', '-Keywords=two',
      tagFiles[0],
    ]);
    record('P13 combined write on the same file', ['<9 assignments>', 't1.jpg'], combined);
    record('P13b unknown tag', ['-overwrite_original', '-NoSuchTag=value', 't1.jpg'], runArgFile(['-overwrite_original', '-NoSuchTag=value', tagFiles[0]]));
    record('P13c delete tags with empty values', [
      '-overwrite_original', '-Artist=', '-Keywords=', 't1.jpg',
    ], runArgFile(['-overwrite_original', '-Artist=', '-Keywords=', tagFiles[0]]));
    recordRead('P13c read back', [tagFiles[0]], tags: ['-Artist', '-Keywords', '-Subject']);
    record('P13d non-ASCII tag values', [
      '-overwrite_original', '-Artist=张三 (摄影)', '-Copyright=© 2024 我', '-ImageDescription=第一行\n第二行', 't2.jpg',
    ], runArgFile([
      '-overwrite_original',
      '-Artist=张三 (摄影)',
      '-Copyright=© 2024 我',
      '-ImageDescription=第一行\n第二行',
      tagFiles[1],
    ]));
    recordRead('P13d read back', [tagFiles[1]], tags: ['-Artist', '-Copyright', '-ImageDescription']);

    // ------------------------------------------------------------ P14
    heading('P14 JSON shapes for one file');
    recordRead('P14a -json -G1 -a', [strip[1]], extra: ['-a']);
    recordRead('P14b -json -G1 -n -a', [strip[1]], extra: ['-n', '-a']);

    // ------------------------------------------------------------ P19
    heading('P19 table columns in one read');
    const tableTags = [
      '-FileName', '-Directory', '-DateTimeOriginal', '-CreateDate', '-ModifyDate',
      '-FileModifyDate', '-FileCreateDate', '-ImageWidth', '-ImageHeight', '-Model',
      '-FileSize', '-FileType', '-Orientation',
    ];
    recordRead('P19 unqualified, -n', [strip[1], noteTxt, ...paths.take(3)], tags: tableTags, extra: ['-n']);

    // ------------------------------------------------------------ P15
    heading('P15 bulk: 500 files in one read, 300 write segments');
    final bulk = make('bulk', [for (var i = 0; i < 500; i++) 'bulk_${i.toString().padLeft(4, '0')}.jpg']);
    final bulkRead = runArgFile(['-json', '-G1', '-n', ...tableTags, ...bulk]);
    var bulkCount = 0;
    try {
      bulkCount = (jsonDecode(bulkRead.stdoutText) as List).length;
    } on FormatException {
      // reported below
    }
    report.writeln('P15a read 500 files: exit=${bulkRead.exitCode} ms=${bulkRead.millis} entries=$bulkCount stderr=${bulkRead.stderrText.trim()}');
    final seg = <String>[];
    for (var i = 0; i < 300; i++) {
      seg.addAll([
        '-overwrite_original', '-DateTimeOriginal=2024:07:01 00:${(i ~/ 60).toString().padLeft(2, '0')}:${(i % 60).toString().padLeft(2, '0')}',
        bulk[i], '-execute',
      ]);
    }
    final segWrite = runArgFile(seg);
    report.writeln(
      'P15b 300 write segments in one invocation: exit=${segWrite.exitCode} ms=${segWrite.millis} '
      'summaryLines=${segWrite.stdoutText.trim().split('\n').length} '
      'stderr=${segWrite.stderrText.trim()}',
    );
    recordRead('P15b read back 3 of them', [bulk[0], bulk[150], bulk[299]], tags: ['-DateTimeOriginal']);

    // ------------------------------------------------------------ P28
    heading('P28 -stay_open round-trip cost');
    await stayOpen(paths[0]);

    report.writeln('\n\nDONE ${DateTime.now().toIso8601String()}');
  }

  Future<void> stayOpen(String sampleFile) async {
    Process? process;
    try {
      process = await Process.start(command.first, [...command.skip(1), '-stay_open', 'True', '-@', '-']);
    } on ProcessException catch (error) {
      note('stay_open failed to start: $error');
      return;
    }
    process.stdin.encoding = utf8;
    final responses = <String>[];
    var ready = Completer<void>();
    process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      responses.add(line);
      if (line.startsWith('{ready')) {
        ready.complete();
        ready = Completer<void>();
      }
    });
    final times = <int>[];
    for (var i = 0; i < 6; i++) {
      final watch = Stopwatch()..start();
      process.stdin.writeln('-json\n-G1\n-a\n$sampleFile\n-execute');
      await process.stdin.flush();
      await ready.future.timeout(const Duration(seconds: 20));
      times.add(watch.elapsedMilliseconds);
    }
    process.stdin.writeln('-stay_open\nFalse');
    await process.stdin.flush();
    note('stay_open round trips ms: $times');
    note('first response lines (${responses.length} total): ${responses.take(4).join(' / ')} ... last: ${responses.isEmpty ? '' : responses.last}');
  }
}

String? _option(List<String> args, String name) {
  final index = args.indexOf(name);
  if (index < 0 || index + 1 >= args.length) return null;
  return args[index + 1];
}

File file(String path) => File(path);

Future<void> main(List<String> arguments) async {
  final perl = _option(arguments, '--perl');
  final exe = _option(arguments, '--exiftool');
  final command = <String>[
    if (perl != null) ...['perl', perl] else (exe ?? p.join(Directory.current.path, 'exiftool', 'exiftool.exe')),
  ];
  final sample = _option(arguments, '--sample') ?? p.join(Directory.current.path, 'test', 'data', 'sample.jpg');
  if (perl == null && !File(command.last).existsSync()) {
    stderr.writeln('ExifTool not found at ${command.last}; pass --exiftool or --perl.');
    exit(2);
  }
  final probe = Probe(command, File(sample).readAsBytesSync());
  try {
    await probe.runAll();
  } catch (error, stack) {
    probe.report.writeln('PROBE CRASHED: $error\n$stack');
    stderr.writeln('PROBE CRASHED: $error');
  }
  final reportFile = File(p.join(probe.root.path, 'report.txt'))..writeAsStringSync(probe.report.toString(), encoding: utf8);
  stdout.writeln('REPORT=${reportFile.path}');
}
