import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/command.dart';
import '../core/exiftool.dart';
import '../core/output_parser.dart';
import '../core/paths.dart';
import '../core/scanning.dart';
import '../i18n/i18n.dart';
import 'plan.dart';

/// The copy-number code of a date format, as it is typed into the field:
/// `%%-c`, `%%.c`, `%%5c`, `%%-.4nc` and the like.
final _copyCode = RegExp(r'%%([-+]?)(\d*)([.:]?)(\d*)([lun]?)c');

/// The same code as `-FileName=` reads it: `%-c`, `%5c`, `%c` and so on.
final _fileCopyCode = RegExp(r'%([-+]?)(\d*)([.:]?)(\d*)([lun]?)c');

/// A `%` that starts a file name code of `-FileName=`: those parts of a
/// custom text would not stay as typed.
final _fileCode = RegExp(r'%[-+]?\d*[.:]?\d*[lu]?[dDfFeEtgso]|%[-+]?\d*[.:]?\d*[lun]?[cC]');

/// The fixed tail of a custom name: the copy number and the extension.
const customRenameSuffix = '%%-c.%%e';

/// The same tail spelled the way `-FileName=` reads it: one `%` for the
/// copy number code, and the extension without its dot.
const customFileSuffix = '%-c.%e';

/// How a new name is made: from a date format, or from custom characters
/// followed by the fixed [customRenameSuffix].
enum RenameMode { date, custom }

/// Stands in for the copy number while ExifTool works out the bare name.
const _copyMarker = '__EXIFTOOL_UI_COPY__';

/// A name as it clashes with another: Windows does not tell letter case apart.
String _nameKey(String name) => Platform.isWindows ? name.toLowerCase() : name;

/// The copy number [copy] the way the code of the format spells it.
String _copySuffix(RegExpMatch code, int copy) {
  final sign = code.group(1)!;
  final width = int.tryParse(code.group(2)!) ?? 0;
  final decimal = code.group(3)!;
  final width2 = int.tryParse(code.group(4)!) ?? 0;
  final modifier = code.group(5)!;
  // Without the decimal point the number is left out for the first name.
  if (decimal.isEmpty && copy == 0) return '';
  final padding = width < width2 ? width2 : width;
  final separator = switch (sign) {
    '-' => '-',
    '+' => '_',
    _ => '',
  };
  if (modifier.isNotEmpty && modifier != 'n') {
    var letters = _alphaNumber(copy);
    if (padding > letters.length) letters = 'a' * (padding - letters.length) + letters;
    return '$separator${modifier == 'u' ? letters.toUpperCase() : letters}';
  }
  final number = copy + (modifier.isEmpty ? 0 : 1);
  return '$separator${padding == 0 ? '$number' : number.toString().padLeft(padding, '0')}';
}

/// 0 → a, 25 → z, 26 → aa, like ExifTool's `%lc`.
String _alphaNumber(int value) {
  var number = value;
  var letters = '';
  while (true) {
    letters = String.fromCharCode(97 + number % 26) + letters;
    number = number ~/ 26 - 1;
    if (number < 0) return letters;
  }
}

/// New-name patterns offered in the menu.
const renamePresets = [
  ('IMG_20240115_103000.jpg', 'IMG_%Y%m%d_%H%M%S%%-c.%%e'),
  ('IMG_2024-01-15_103000.jpg', 'IMG_%Y-%m-%d_%H%M%S%%-c.%%e'),
  ('IMG_2024-01-15 10.30.00.jpg', 'IMG_%Y-%m-%d %H.%M.%S%%-c.%%e'),
  ('IMG_20240115.jpg', 'IMG_%Y%m%d%%-c.%%e'),
];

/// What [format] makes of [file] when [date] is the value of the picked date
/// source, for the examples under the menu of patterns.
///
/// This follows the two parsers a `-FileName<...` pattern goes through:
/// the date codes first (`%Y`, `%m`...), then the file name codes that were
/// escaped with an extra `%` (`%%e` is the extension). A copy number gets the
/// first free number in the folder the file would land in, so the example
/// shows the same `-1` the rename itself would add.
///
/// Returns null when there is no date to fill in.
String? renameExampleName(
  String format,
  DateTime? date,
  String file, {
  String? destination,
}) {
  if (date == null) return null;
  final prefix = RenameRequest._prefixPattern.firstMatch(format);
  final withPrefix = prefix == null
      ? format
      : '${isVideoFile(file) ? 'VID_' : 'IMG_'}${format.substring(prefix.end)}';
  final code = _copyCode.firstMatch(withPrefix);
  final marked = code == null
      ? withPrefix
      : withPrefix.replaceRange(code.start, code.end, _copyMarker);
  final rendered = _renderRenameFormat(marked, date, file);
  final marker = rendered.indexOf(_copyMarker);
  if (marker < 0) return rendered;
  final bare = rendered.replaceRange(marker, marker + _copyMarker.length, '');
  final folder = destination == null || destination.trim().isEmpty
      ? p.dirname(file)
      : p.normalize(p.absolute(destination.trim()));
  for (var copy = 0; copy < 10000; copy++) {
    final name = '${bare.substring(0, marker)}${_copySuffix(code!, copy)}${bare.substring(marker)}';
    final candidate = p.normalize(p.join(folder, name));
    if (samePath(candidate, file) || !File(candidate).existsSync()) return name;
  }
  return bare;
}

/// The example of a custom name: [text] plus the copy number, which gets
/// the first free number in the folder the file would land in.
String customRenameExampleName(String text, String file, {String? destination}) {
  final folder = destination == null || destination.trim().isEmpty
      ? p.dirname(file)
      : p.normalize(p.absolute(destination.trim()));
  final extension = p.extension(file);
  final code = _copyCode.firstMatch(customRenameSuffix)!;
  for (var copy = 0; copy < 10000; copy++) {
    final name = '$text${_copySuffix(code, copy)}$extension';
    final candidate = p.normalize(p.join(folder, name));
    if (samePath(candidate, file) || !File(candidate).existsSync()) return name;
  }
  return '$text$extension';
}

/// The date codes and escaped file name codes of [format], filled in.
String _renderRenameFormat(String format, DateTime date, String file) {
  final name = p.basename(file);
  final extension = p.extension(name);
  final out = StringBuffer();
  var index = 0;
  while (index < format.length) {
    final char = format[index];
    if (char != '%' || index + 1 >= format.length) {
      out.write(char);
      index++;
      continue;
    }
    if (format[index + 1] == '%') {
      // The date parser gives `%%` as `%`; the file name parser then reads
      // the code behind it, such as `e` for the extension without its dot.
      final fileCode = index + 2 < format.length ? format[index + 2] : '';
      final value = switch (fileCode) {
        'e' => extension.startsWith('.') ? extension.substring(1) : extension,
        'E' => extension,
        'f' => p.basenameWithoutExtension(name),
        'F' => name,
        'd' => p.dirname(file),
        _ => null,
      };
      if (value == null) {
        out.write(fileCode.isEmpty ? '%' : '%$fileCode');
        index += 2 + (fileCode.isEmpty ? 0 : 1);
      } else {
        out.write(value);
        index += 3;
      }
      continue;
    }
    var next = index + 1;
    var pad = '';
    if ('-_0'.contains(format[next])) {
      pad = format[next];
      next++;
    }
    var width = '';
    while (next < format.length && int.tryParse(format[next]) != null) {
      width += format[next];
      next++;
    }
    if (next >= format.length) {
      out.write(format.substring(index));
      break;
    }
    final value = _dateValue(format[next], date, pad, int.tryParse(width));
    out.write(value ?? format.substring(index, next + 1));
    index = next + 1;
  }
  return out.toString();
}

const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _weekdayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// One date code of ExifTool's `-d`, the way Perl's `strftime` writes it.
String? _dateValue(String code, DateTime date, String pad, int? width) {
  String number(int value, int digits, {String spacing = ''}) {
    final text = value.toString();
    final size = width ?? digits;
    final mode = pad.isEmpty ? spacing : pad;
    if (mode == '-' || text.length >= size) return text;
    return '${(mode == '_' ? ' ' : '0') * (size - text.length)}$text';
  }

  return switch (code) {
    'Y' => number(date.year, 4),
    'y' => number(date.year % 100, 2),
    'm' => number(date.month, 2),
    'd' => number(date.day, 2),
    'e' => number(date.day, 2, spacing: '_'),
    'H' => number(date.hour, 2),
    'I' => number(date.hour % 12 == 0 ? 12 : date.hour % 12, 2),
    'M' => number(date.minute, 2),
    'S' => number(date.second, 2),
    'j' => number(
      DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(date.year)).inDays + 1,
      3,
    ),
    'w' => number(date.weekday % 7, 1),
    'u' => number(date.weekday, 1),
    'a' => _weekdays[date.weekday % 7],
    'A' => _weekdayNames[date.weekday % 7],
    'b' || 'h' => _months[date.month - 1],
    'B' => _monthNames[date.month - 1],
    'p' => date.hour < 12 ? 'AM' : 'PM',
    _ => null,
  };
}

/// The dates a new file name can be built from.
///
/// The EXIF dates and the file system dates are told apart by their labels:
/// they are different values and need not be the same.
List<(String, String)> renameSources() => [
  ('DateTimeOriginal', tr('拍摄时间')),
  ('CreateDate', tr('EXIF 创建时间')),
  ('ModifyDate', tr('EXIF 修改时间')),
  ('FileCreateDate', tr('文件创建时间')),
  ('FileModifyDate', tr('文件修改时间')),
];

/// A rename the user asked for.
///
/// `format` is an ExifTool date format; `%%-c` adds `-1`, `-2`... when two
/// files would get the same name and `%%e` keeps the extension.
///
/// A leading `IMG_`/`VID_` follows the kind of file: the same pattern gives
/// photos `IMG_` and videos `VID_`. A pattern without that prefix is used
/// exactly as typed.
///
/// [RenameMode.custom] renames to the custom characters of [format] plus
/// the fixed [customRenameSuffix].
class RenameRequest {
  RenameRequest({
    required this.files,
    required this.sourceTag,
    required this.format,
    this.destinationDirectory,
    this.mode = RenameMode.date,
  });

  /// A custom rename: [format] is the custom text followed by the fixed
  /// [customRenameSuffix]. There is no date source.
  RenameRequest.custom({
    required this.files,
    required String text,
    this.destinationDirectory,
  })  : sourceTag = 'FileModifyDate',
        format = '$text$customRenameSuffix',
        mode = RenameMode.custom;

  final List<String> files;
  final String sourceTag;
  final String format;

  /// `date` or `custom`.
  final RenameMode mode;

  /// A different folder to move the files to; null keeps them where they are.
  final String? destinationDirectory;

  /// The title of the operation, for the plan.
  String get title => mode == RenameMode.custom ? tr('自定义重命名') : tr('按日期重命名');

  static final _prefixPattern = RegExp(r'^(?:IMG_|VID_)');

  /// [format] with the prefix that fits [file]: photos keep `IMG_`, videos
  /// get `VID_`.
  String formatFor(String file) {
    if (mode == RenameMode.custom) return format;
    final match = _prefixPattern.firstMatch(format);
    if (match == null) return format;
    return '${isVideoFile(file) ? 'VID_' : 'IMG_'}${format.substring(match.end)}';
  }

  /// [format] the way `-FileName=`/`-TestName=` reads it: a custom text is
  /// literal, so only the fixed tail keeps codes, spelled with one `%`.
  String _fileFormat(String format) {
    if (mode != RenameMode.custom) return format;
    final tail = format.endsWith(customRenameSuffix)
        ? format.substring(0, format.length - customRenameSuffix.length)
        : format;
    return '$tail$customFileSuffix';
  }

  /// The copy-number code of [file]'s format, as the way the command reads
  /// it needs it.
  RegExpMatch? _copyCodeOf(String file) {
    if (mode == RenameMode.custom) return _fileCopyCode.firstMatch(_fileFormat(formatFor(file)));
    return _copyCode.firstMatch(formatFor(file));
  }

  /// `-d` value: a format alone, or the target folder followed by it.
  String _targetOf(String format) {
    final directory = destinationDirectory?.trim() ?? '';
    if (directory.isEmpty) return format;
    return '${p.normalize(p.absolute(directory))}${p.separator}$format';
  }

  /// Groups [files] by the format they will get. One ExifTool call carries
  /// one `-d`, so photos and videos need a call each.
  List<(String, List<String>)> _groups(Iterable<String> files) {
    final groups = <String, List<String>>{};
    for (final file in files) {
      (groups[formatFor(file)] ??= []).add(file);
    }
    return [for (final group in groups.entries) (group.key, group.value)];
  }

  List<Object> _display(String assignment, String format, List<String> files, {List<String> extraOptions = const []}) => [
        ...extraOptions,
        assignment,
        '-d',
        _targetOf(format),
        summarizeFiles(files),
      ];

  /// The arguments that come before the files of a dry run command.
  List<String> _previewHead(String format, List<String> files) {
    if (mode == RenameMode.custom) {
      return ['-TestName=${_targetOf(_fileFormat(format))}', ...files];
    }
    return ['-TestName<$sourceTag', '-d', _targetOf(format), ...files];
  }

  /// The lines the dry run command's `display` shows.
  List<Object> _previewDisplay(String format, List<String> files) {
    if (mode == RenameMode.custom) {
      return ['-TestName=${_targetOf(_fileFormat(format))}', summarizeFiles(files)];
    }
    return _display('-TestName<$sourceTag', format, files);
  }

  /// The arguments that come before the files of an apply command.
  List<String> _applyHead(String format, List<String> files) {
    if (mode == RenameMode.custom) {
      return ['-v0', '-FileName=${_targetOf(_fileFormat(format))}', ...files];
    }
    return ['-v0', '-FileName<$sourceTag', '-d', _targetOf(format), ...files];
  }

  /// The lines the apply command's `display` shows.
  List<Object> _applyDisplay(String format, List<String> files) {
    if (mode == RenameMode.custom) {
      return ['-v0', '-FileName=${_targetOf(_fileFormat(format))}', summarizeFiles(files)];
    }
    return _display('-FileName<$sourceTag>', format, files, extraOptions: const ['-v0']);
  }

  /// The arguments that come before the files of a command that previews
  /// each file separately: the copy number is not left to ExifTool.
  List<String> _acrossArgs(String markedFormat, List<String> group) {
    final args = <String>[];
    if (mode == RenameMode.custom) {
      final assignment = '-TestName=${_targetOf(markedFormat)}';
      for (final file in group) {
        args.addAll([assignment, file, '-execute']);
      }
    } else {
      for (final file in group) {
        args.addAll(['-TestName<$sourceTag', '-d', _targetOf(markedFormat), file, '-execute']);
      }
    }
    return args;
  }

  /// The lines the across-folders command's display shows.
  List<Object> _acrossDisplay(String format, List<String> group) {
    if (mode == RenameMode.custom) {
      return ['-TestName=${_targetOf(_fileFormat(format))}', summarizeFiles(group)];
    }
    return _display('-TestName<$sourceTag', format, group);
  }

  /// Whether the copy number has to be worked out here instead of by ExifTool.
  ///
  /// ExifTool starts its copy number again in every folder. When the files
  /// stay where they are and come from more than one folder, a selection that
  /// is interrupted in the list would start numbering from the beginning in
  /// each folder; here the numbers then run on over the whole selection.
  bool get numbersAcrossFolders {
    if (destinationDirectory != null) return false;
    if (!_copyCode.hasMatch(format)) return false;
    final folders = {for (final file in files) pathKey(p.dirname(p.normalize(p.absolute(file))))};
    return folders.length > 1;
  }

  /// Renames each file to the name worked out for it. Used with
  /// [numbersAcrossFolders], where the numbers are not left to ExifTool.
  List<ExifCommand> renameToCommands(Map<String, String> renamedTo) => [
        ExifCommand(
          title: title,
          args: [
            for (final entry in renamedTo.entries) ...[
              '-v0',
              '-FileName=${entry.value}',
              entry.key,
              '-execute',
            ],
          ],
          display: [
            '-v0',
            mode == RenameMode.custom ? '-FileName=<name>' : '-FileName<$sourceTag',
            summarizeFiles(renamedTo.keys.toList()),
          ],
        ),
      ];

  /// Asks ExifTool what the new names would be. Nothing is renamed: the
  /// `TestName` tag does exactly what `FileName` would, except that it only
  /// prints `'old' --> 'new'` instead of renaming. Names that are already
  /// taken in the folder are taken into account, so the real rename below
  /// gives exactly these names.
  List<ExifCommand> dryRunCommands([Iterable<String>? files]) => [
        for (final (format, group) in _groups(files ?? this.files))
          ExifCommand(
            title: tr('预览重命名'),
            args: _previewHead(format, group),
            display: _previewDisplay(format, group),
          ),
      ];

  /// Does the rename, by default for every file of the request. The plan
  /// from [previewRename] passes only the files that get a new name, so that
  /// the others do not produce a warning each.
  ///
  /// `-v0` makes ExifTool print `'old' --> 'new'` for each file it renames,
  /// and nothing else of note. Without it the real names stay unknown when
  /// they differ from the preview, which happens where new names differ
  /// only in letter case: Windows takes them for the same name and ExifTool
  /// adds a number only while renaming.
  List<ExifCommand> applyCommands([Iterable<String>? files]) => [
        for (final (format, group) in _groups(files ?? this.files))
          ExifCommand(
            title: title,
            args: _applyHead(format, group),
            display: _applyDisplay(format, group),
          ),
      ];
}

/// The result of a dry run, ready to be confirmed.
class RenamePreview {
  const RenamePreview({required this.plan, required this.renamedCount, required this.runs});

  final OpPlan plan;

  /// Files that will actually get a new name.
  final int renamedCount;

  /// The dry runs that produced this, and what ExifTool answered, for the
  /// log. Photos and videos are asked separately because they get a
  /// different prefix.
  final List<(ExifCommand, ExifOutput)> runs;
}

/// Runs the dry run and turns its output into a plan.
Future<RenamePreview> previewRename(
  ExifTool exiftool,
  RenameRequest request,
) async => request.numbersAcrossFolders
    ? _previewAcrossFolders(exiftool, request)
    : _previewWithinFolders(exiftool, request);

/// The usual case: ExifTool's copy number is used as it is.
Future<RenamePreview> _previewWithinFolders(ExifTool exiftool, RenameRequest request) async {
  final knownPaths = {for (final file in request.files) file};
  final runs = <(ExifCommand, ExifOutput)>[];
  final messagesByFile = <String, List<ExifMessage>>{};
  // ExifTool prints the names with forward slashes; the app uses the
  // platform's own spelling everywhere else.
  final newPaths = <String, String>{};
  for (final command in request.dryRunCommands()) {
    final output = await exiftool.run(command, knownPaths: knownPaths);
    if (output.startFailed || output.timedOut) {
      throw ExifToolOutputError(tr('无法运行 ExifTool：{error}', {'error': output.stderr.trim()}));
    }
    runs.add((command, output));
    for (final line in output.renames) {
      newPaths[pathKey(line.from)] = p.normalize(line.to);
    }
    for (final file in request.files) {
      final messages = output.messagesFor(file);
      if (messages.isNotEmpty) (messagesByFile[pathKey(file)] ??= []).addAll(messages);
    }
  }
  final renamedTo = _changesOf(request, newPaths, messagesByFile).renamedTo;
  // Windows takes `A.JPG` and `a.jpg` for the same name. The dry run only
  // numbers names that clash exactly, because the names it assigns are not
  // on disk yet, so these files get their number only while renaming. The
  // outcome reports the real names; here the user learns why.
  final caseGroups = <String, int>{};
  for (final target in renamedTo.values) {
    final key = pathKey(target);
    caseGroups[key] = (caseGroups[key] ?? 0) + 1;
  }
  final caseClashes = caseGroups.values.where((count) => count > 1).length;
  return _previewFrom(
    request,
    runs: runs,
    newPaths: newPaths,
    messagesByFile: messagesByFile,
    note: caseClashes == 0
        ? null
        : tr('有 {n} 组文件的新名字只在字母大小写上不同，Windows 不区分大小写，'
            '实际改名时 ExifTool 会给它们加上序号。改名后的结果里会列出真正的文件名。', {'n': caseClashes}),
  );
}

/// The files stay in their own folders and come from more than one folder.
///
/// ExifTool's copy number starts again in every folder, so the numbers are
/// worked out here: they run on over the whole selection, and the files are
/// renamed to the names worked out, one `-FileName` each.
Future<RenamePreview> _previewAcrossFolders(ExifTool exiftool, RenameRequest request) async {
  final knownPaths = {for (final file in request.files) file};
  final runs = <(ExifCommand, ExifOutput)>[];
  final messagesByFile = <String, List<ExifMessage>>{};
  // The bare names: ExifTool is asked one file at a time, because without
  // the copy number two files of the same date would clash and only the
  // first would get a name.
  final markedPaths = <String, String>{};
  for (final (format, group) in request._groups(request.files)) {
    final commandFormat = request._fileFormat(format);
    final marked = request.mode == RenameMode.custom
        ? commandFormat.replaceAll(_fileCopyCode, _copyMarker)
        : format.replaceAll(_copyCode, _copyMarker);
    final command = ExifCommand(
      title: tr('预览重命名'),
      args: request._acrossArgs(marked, group),
      display: request._acrossDisplay(format, group),
    );
    final output = await exiftool.run(command, knownPaths: knownPaths);
    if (output.startFailed || output.timedOut) {
      throw ExifToolOutputError(tr('无法运行 ExifTool：{error}', {'error': output.stderr.trim()}));
    }
    runs.add((command, output));
    for (final line in output.renames) {
      markedPaths[pathKey(line.from)] = p.normalize(line.to);
    }
    for (final file in group) {
      final messages = output.messagesFor(file);
      if (messages.isNotEmpty) (messagesByFile[pathKey(file)] ??= []).addAll(messages);
    }
  }
  final newPaths = _numberAcrossFolders(request, markedPaths);
  return _previewFrom(request, runs: runs, newPaths: newPaths, messagesByFile: messagesByFile);
}

/// Puts a number on every name that would otherwise repeat, over the whole
/// selection and no matter which folder a file is in.
Map<String, String> _numberAcrossFolders(RenameRequest request, Map<String, String> markedPaths) {
  final numbered = <String, String>{};
  final usedNames = <String>{};
  // Names freed by an earlier rename of this run are free for the next file.
  final freedPaths = <String>{};
  for (final file in request.files) {
    final markedPath = markedPaths[pathKey(file)];
    if (markedPath == null) continue;
    final code = request._copyCodeOf(file);
    final marker = p.basename(markedPath).indexOf(_copyMarker);
    if (code == null || marker < 0) {
      numbered[pathKey(file)] = markedPath;
      continue;
    }
    final name = p.basename(markedPath);
    final directory = p.dirname(markedPath);
    final bare = name.replaceRange(marker, marker + _copyMarker.length, '');
    for (var copy = 0; ; copy++) {
      final candidate = p.normalize(p.join(
        directory,
        '${bare.substring(0, marker)}${_copySuffix(code, copy)}${bare.substring(marker)}',
      ));
      final key = pathKey(candidate);
      // The name a file already has is always fine, even when another folder
      // took it first: there is nothing to rename then.
      final sameName = samePath(candidate, file);
      final taken = (!sameName && usedNames.contains(_nameKey(p.basename(candidate)))) ||
          (!sameName && File(candidate).existsSync() && !freedPaths.contains(key));
      if (!taken) {
        numbered[pathKey(file)] = candidate;
        usedNames.add(_nameKey(p.basename(candidate)));
        freedPaths.add(pathKey(file));
        break;
      }
    }
  }
  return numbered;
}

/// The plan built from the names of a dry run.
RenamePreview _previewFrom(
  RenameRequest request, {
  required List<(ExifCommand, ExifOutput)> runs,
  required Map<String, String> newPaths,
  required Map<String, List<ExifMessage>> messagesByFile,
  String? note,
}) {
  final changes = _changesOf(request, newPaths, messagesByFile);
  final oldPaths = changes.renamedTo.keys.toList();
  return RenamePreview(
    renamedCount: oldPaths.length,
    runs: runs,
    plan: OpPlan(
      title: request.title,
      commands: oldPaths.isEmpty
          ? const []
          : request.numbersAcrossFolders
              ? request.renameToCommands(changes.renamedTo)
              : request.applyCommands(oldPaths),
      files: List.of(request.files),
      targets: oldPaths,
      changes: changes.rows,
      renamedTo: changes.renamedTo,
      note: note,
    ),
  );
}

/// The rows of the preview table, and the files that get a new name.
({List<ChangeRow> rows, Map<String, String> renamedTo}) _changesOf(
  RenameRequest request,
  Map<String, String> newPaths,
  Map<String, List<ExifMessage>> messagesByFile,
) {
  final rows = <ChangeRow>[];
  final renamedTo = <String, String>{};
  for (final file in request.files) {
    final target = newPaths[pathKey(file)];
    if (target == null) {
      // No "old --> new" line: the file keeps its name. ExifTool says why on
      // stderr: no usable date for a date rename, or a bad new name.
      final reasons = {
        for (final message in messagesByFile[pathKey(file)] ?? const <ExifMessage>[])
          _reasonOf(message, request),
      };
      final reason = reasons.isEmpty
          ? request.mode == RenameMode.custom
              ? tr('没有生成新的文件名')
              : tr('没有{date}', {'date': _labelOf(request.sourceTag)})
          : reasons.join(tr('；'));
      rows.add(ChangeRow(
        file: file,
        field: tr('文件名'),
        before: p.basename(file),
        after: tr('跳过：{reason}', {'reason': reason}),
        problem: true,
      ));
      continue;
    }
    // Compared letter for letter: a rename that only changes the case of
    // the name is still a rename, and ExifTool reports it with a line.
    if (p.normalize(file) == target) {
      rows.add(ChangeRow(
        file: file,
        field: tr('文件名'),
        before: p.basename(file),
        after: tr('跳过：文件名已经符合这个格式'),
        problem: true,
      ));
      continue;
    }
    renamedTo[file] = target;
    final sameFolder = p.equals(p.dirname(file), p.dirname(target));
    rows.add(ChangeRow(
      file: file,
      field: tr('文件名'),
      before: p.basename(file),
      after: sameFolder ? p.basename(target) : target,
    ));
  }
  return (rows: rows, renamedTo: renamedTo);
}

/// Puts the files of a finished rename back under the names they had.
///
/// [renamedTo] is old path → new path, as the finished operation reported
/// it. A file whose old name is taken again in the meantime keeps its new
/// name and is reported as failed for that file alone.
OpPlan undoRenamePlan(Map<String, String> renamedTo) {
  final back = {for (final entry in renamedTo.entries) entry.value: entry.key};
  final args = <String>[];
  final changes = <ChangeRow>[];
  for (final entry in back.entries) {
    // The full original path: a file that was moved into another folder
    // goes back to where it came from.
    args.addAll(['-v0', '-FileName=${entry.value}', entry.key, '-execute']);
    changes.add(ChangeRow(
      file: entry.key,
      field: tr('文件名'),
      before: p.basename(entry.key),
      after: entry.value,
    ));
  }
  return OpPlan(
    title: tr('撤销重命名'),
    commands: [
      ExifCommand(
        title: tr('撤销重命名'),
        args: args,
        display: ['-v0', '-FileName=${tr('原来的名字')}', summarizeFiles(back.keys.toList())],
      ),
    ],
    files: back.keys.toList(),
    targets: back.keys.toList(),
    changes: changes,
    renamedTo: back,
    note: tr('把这次改名涉及的 {n} 个文件改回原来的名字。', {'n': back.length}),
  );
}

/// The label of a source tag, in the current language.
String _labelOf(String tag) =>
    renameSources().where((source) => source.$1 == tag).map((source) => source.$2).firstOrNull ?? tag;

/// Why ExifTool did not rename a file, in the app's words.
String _reasonOf(ExifMessage message, RenameRequest request) {
  if (request.mode == RenameMode.date && message.text.startsWith('No writable tags set')) {
    return tr('文件里没有{date}', {'date': _labelOf(request.sourceTag)});
  }
  if (request.mode == RenameMode.custom && message.text.startsWith('New file name is empty')) {
    return tr('新文件名为空');
  }
  if (message.text.startsWith('File name is unchanged')) return tr('文件名已经符合这个格式');
  if (message.text.startsWith('Error creating directory')) return tr('无法创建目标文件夹');
  return message.text;
}

/// Whether [format] can be given to ExifTool as a date format.
String? validateRenameFormat(String format) {
  if (format.trim().isEmpty) return tr('请填写文件名格式');
  if (format.contains('\n') || format.contains('\r')) return tr('文件名格式不能包含换行');
  if (format.contains(p.separator) || format.contains('/') || format.contains('\\')) {
    return tr('文件名格式里不要带路径，目标位置请填在“目标文件夹”里');
  }
  if (!format.contains('%')) return tr('文件名格式里需要有日期代码，例如 %Y%m%d');
  if (!format.contains('%%e') && !format.contains('%e')) return tr('文件名格式末尾通常要有 %%e 来保留扩展名');
  return null;
}

/// What is wrong with [text] as the custom part of a new name, or null.
///
/// The fixed `%%-c.%%e` tail is added separately; only what the user typed
/// is checked here. The characters are literal, but a `%` followed by a
/// name code would be read by ExifTool as a code instead of as text.
String? validateCustomRename(String text) {
  if (text.trim().isEmpty) return tr('请填写自定义字符');
  if (text.contains('\n') || text.contains('\r')) return tr('自定义字符不能包含换行');
  if (text.contains(p.separator) || text.contains('/') || text.contains('\\')) {
    return tr('自定义字符里不要带路径，目标位置请填在“目标文件夹”里');
  }
  if (_fileCode.hasMatch(text)) {
    return tr('自定义字符里的 % 会被当作格式代码，请不要写 %c、%d、%e、%f 这类组合');
  }
  return null;
}
