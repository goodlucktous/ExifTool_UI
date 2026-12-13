import 'package:path/path.dart' as p;

import '../core/command.dart';
import '../core/exiftool.dart';
import '../core/output_parser.dart';
import '../core/paths.dart';
import '../core/scanning.dart';
import '../i18n/i18n.dart';
import 'plan.dart';

/// New-name patterns offered in the menu.
const renamePresets = [
  ('IMG_20240115_103000.jpg', 'IMG_%Y%m%d_%H%M%S%%-c.%%e'),
  ('IMG_2024-01-15_103000.jpg', 'IMG_%Y-%m-%d_%H%M%S%%-c.%%e'),
  ('IMG_2024-01-15 10.30.00.jpg', 'IMG_%Y-%m-%d %H.%M.%S%%-c.%%e'),
  ('IMG_20240115.jpg', 'IMG_%Y%m%d%%-c.%%e'),
];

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
class RenameRequest {
  RenameRequest({
    required this.files,
    required this.sourceTag,
    required this.format,
    this.destinationDirectory,
  });

  final List<String> files;
  final String sourceTag;
  final String format;

  /// A different folder to move the files to; null keeps them where they are.
  final String? destinationDirectory;

  static final _prefixPattern = RegExp(r'^(?:IMG_|VID_)');

  /// [format] with the prefix that fits [file]: photos keep `IMG_`, videos
  /// get `VID_`.
  String formatFor(String file) {
    final match = _prefixPattern.firstMatch(format);
    if (match == null) return format;
    return '${isVideoFile(file) ? 'VID_' : 'IMG_'}${format.substring(match.end)}';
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

  /// Asks ExifTool what the new names would be. Nothing is renamed: the
  /// `TestName` tag does exactly what `FileName` would, except that it only
  /// prints `'old' --> 'new'` instead of renaming. Names that are already
  /// taken in the folder are taken into account, so the real rename below
  /// gives exactly these names.
  List<ExifCommand> dryRunCommands([Iterable<String>? files]) => [
        for (final (format, group) in _groups(files ?? this.files))
          ExifCommand(
            title: tr('预览重命名'),
            args: ['-TestName<$sourceTag', '-d', _targetOf(format), ...group],
            display: _display('-TestName<$sourceTag', format, group),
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
            title: tr('按日期重命名'),
            args: ['-v0', '-FileName<$sourceTag', '-d', _targetOf(format), ...group],
            display: _display('-FileName<$sourceTag>', format, group, extraOptions: const ['-v0']),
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
) async {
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
  final changes = <ChangeRow>[];
  final renamedTo = <String, String>{};
  for (final file in request.files) {
    final target = newPaths[pathKey(file)];
    if (target == null) {
      // No "old --> new" line: the file keeps its name. ExifTool says why on
      // stderr: no usable date, or the name is what it would become anyway.
      final reasons = {
        for (final message in messagesByFile[pathKey(file)] ?? const <ExifMessage>[])
          _reasonOf(message, request.sourceTag),
      };
      changes.add(ChangeRow(
        file: file,
        field: tr('文件名'),
        before: p.basename(file),
        after: tr('跳过：{reason}', {
          'reason': reasons.isEmpty
              ? tr('没有{date}', {'date': _labelOf(request.sourceTag)})
              : reasons.join(tr('；')),
        }),
        problem: true,
      ));
      continue;
    }
    // Compared letter for letter: a rename that only changes the case of
    // the name is still a rename, and ExifTool reports it with a line.
    if (p.normalize(file) == target) {
      changes.add(ChangeRow(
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
    changes.add(ChangeRow(
      file: file,
      field: tr('文件名'),
      before: p.basename(file),
      after: sameFolder ? p.basename(target) : target,
    ));
  }
  final oldPaths = renamedTo.keys.toList();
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
  return RenamePreview(
    renamedCount: oldPaths.length,
    runs: runs,
    plan: OpPlan(
      title: tr('按日期重命名'),
      commands: oldPaths.isEmpty ? const [] : request.applyCommands(oldPaths),
      files: List.of(request.files),
      targets: oldPaths,
      changes: changes,
      renamedTo: renamedTo,
      note: caseClashes == 0
          ? null
          : tr('有 {n} 组文件的新名字只在字母大小写上不同，Windows 不区分大小写，'
              '实际改名时 ExifTool 会给它们加上序号。改名后的结果里会列出真正的文件名。', {'n': caseClashes}),
    ),
  );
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
String _reasonOf(ExifMessage message, String sourceTag) {
  if (message.text.startsWith('No writable tags set')) {
    return tr('文件里没有{date}', {'date': _labelOf(sourceTag)});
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
