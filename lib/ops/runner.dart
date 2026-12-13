import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/command.dart';
import '../core/exiftool.dart';
import '../core/file_service.dart';
import '../core/model/file_entry.dart';
import '../core/model/log_entry.dart';
import '../core/output_parser.dart';
import '../core/paths.dart';
import '../i18n/i18n.dart';
import 'plan.dart';
import 'verify.dart';

/// How an operation ended for one file.
///
/// The order is the order of importance: when a file ends up with more than
/// one status, the one further down the list is the one reported.
enum OutcomeStatus {
  ok,
  warning,
  unchanged,
  failed,
  noImage,
  renamed,
  skipped;

  String get label => switch (this) {
        OutcomeStatus.ok => tr('完成'),
        OutcomeStatus.warning => tr('完成，有警告'),
        OutcomeStatus.unchanged => tr('未生效'),
        OutcomeStatus.failed => tr('失败'),
        OutcomeStatus.noImage => tr('没有可提取的图片'),
        OutcomeStatus.renamed => tr('已重命名'),
        OutcomeStatus.skipped => tr('已跳过'),
      };
}

class FileOutcome {
  const FileOutcome(this.path, this.status, [this.detail]);

  final String path;
  final OutcomeStatus status;

  /// For anything but a plain success: what ExifTool said about the file,
  /// or why it was skipped.
  final String? detail;

  /// Whether the operation did not do for this file what the preview
  /// showed: it failed, or the outcome is different.
  bool get isProblem => status == OutcomeStatus.failed || status == OutcomeStatus.unchanged;

  /// Whether the user should look at this file: something went wrong, it
  /// did not end up as the preview showed, or ExifTool warned about it.
  /// A skipped file is not among them; [OpOutcome.skipped] lists those.
  bool get needsAttention =>
      isProblem ||
      status == OutcomeStatus.warning ||
      (status == OutcomeStatus.renamed && (detail?.isNotEmpty ?? false));
}

/// The result of running an [OpPlan].
class OpOutcome {
  const OpOutcome({
    required this.plan,
    required this.outputs,
    required this.outcomes,
    required this.renamedTo,
    this.error,
  });

  final OpPlan plan;
  final List<ExifOutput> outputs;
  final List<FileOutcome> outcomes;

  /// Old path → new path of the renamed files, as ExifTool reported them
  /// after the rename (and as planned when it did not).
  final Map<String, String> renamedTo;

  /// Set when the operation could not be carried out at all.
  final String? error;

  int count(OutcomeStatus status) => outcomes.where((outcome) => outcome.status == status).length;

  /// Every file that needs a look, in list order.
  List<FileOutcome> get problems => [
        for (final outcome in outcomes)
          if (outcome.needsAttention) outcome,
      ];

  /// The files that were left alone, in list order.
  List<FileOutcome> get skipped => [
        for (final outcome in outcomes)
          if (outcome.status == OutcomeStatus.skipped) outcome,
      ];

  String get summary {
    if (error != null) return error!;
    final buffer = StringBuffer();
    for (final status in OutcomeStatus.values) {
      final amount = count(status);
      if (amount > 0) {
        buffer.write('${buffer.isEmpty ? '' : tr('，')}'
            '${tr('{n} 个{status}', {'n': amount, 'status': status.label})}');
      }
    }
    return buffer.isEmpty ? tr('没有处理任何文件') : buffer.toString();
  }
}

/// One ExifTool run for the log: the command, and what ExifTool said.
LogEntry logEntryFor(ExifTool exiftool, ExifCommand command, ExifOutput output) => LogEntry(
      time: DateTime.now(),
      title: command.title,
      commandLine: command.commandLine(exiftool.location.command.join(' ')),
      summary: output.summary,
      messages: [
        for (final message in output.messages)
          tr('{label}：{text}', {'label': message.label, 'text': message.text}) +
              (message.path == null ? '' : ' - ${p.basename(message.path!)}'),
        ...output.general,
      ],
      exitCode: output.exitCode,
      elapsed: output.elapsed,
    );

/// Runs plans and works out, file by file, how they ended.
///
/// ExifTool only says "12 image files updated" and prints an error line per
/// file it could not handle. So an outcome is built from three sources:
/// those error lines, a check of the tags that were supposed to change
/// (read back after the operation), and for renames and backups a look at
/// the file system.
class OperationRunner {
  OperationRunner(this.exiftool, this.service);

  final ExifTool exiftool;
  final FileService service;

  /// What ExifTool says when the thumbnail stored in the EXIF block cannot be
  /// read. Such a file cannot be written at all until the thumbnail is gone.
  static const _thumbnailError = 'Error reading ThumbnailImage data in IFD1';

  Future<OpOutcome> run(
    OpPlan plan, {
    void Function(String stage)? onStage,
    void Function(LogEntry entry)? onLog,
  }) async {
    final known = {for (final path in plan.files) path, ...plan.renamedTo.values};
    final outputs = <ExifOutput>[];
    final repaired = <String>{};
    final startedBefore = DateTime.now().subtract(const Duration(seconds: 1));
    try {
      for (final command in plan.commands) {
        onStage?.call(command.title);
        final output = await exiftool.run(command, knownPaths: known);
        outputs.add(output);
        onLog?.call(logEntryFor(exiftool, command, output));
        // When ExifTool could not be started at all there is no point in
        // going on with the next command.
        if (output.startFailed || output.timedOut) break;
      }
      await _repairBrokenThumbnails(
        plan,
        outputs,
        known: known,
        repaired: repaired,
        onStage: onStage,
        onLog: onLog,
      );
    } finally {
      plan.cleanup?.call();
    }
    return _assess(plan, outputs, startedBefore, repaired: repaired);
  }

  /// Writes the files again without the embedded thumbnail when ExifTool
  /// refused to write them because that thumbnail cannot be read.
  ///
  /// The thumbnail is unusable in such a file anyway, so removing it is what
  /// makes the operation possible. Only the files that really failed are
  /// written again; the files ExifTool handled fine keep their thumbnails.
  Future<void> _repairBrokenThumbnails(
    OpPlan plan,
    List<ExifOutput> outputs, {
    required Set<String> known,
    required Set<String> repaired,
    void Function(String stage)? onStage,
    void Function(LogEntry entry)? onLog,
  }) async {
    final repair = plan.repair;
    if (repair == null) return;
    final broken = <String>{};
    for (final output in outputs) {
      for (final message in output.messages) {
        final path = message.path;
        if (message.isError && path != null && message.text.contains(_thumbnailError)) {
          broken.add(pathKey(path));
        }
      }
    }
    if (broken.isEmpty) return;
    final paths = [for (final path in plan.targets) if (broken.contains(pathKey(path))) path];
    if (paths.isEmpty) return;
    // The first try did not fail because of the operation: the errors about
    // the thumbnail are replaced by the outcome of the second try.
    for (final output in outputs) {
      output.messages.removeWhere((message) {
        final path = message.path;
        return message.isError &&
            path != null &&
            broken.contains(pathKey(path)) &&
            message.text.contains(_thumbnailError);
      });
      output.byPath.removeWhere((key, messages) {
        if (!broken.contains(key)) return false;
        messages.removeWhere((message) => message.text.contains(_thumbnailError));
        return messages.isEmpty;
      });
    }
    for (final command in repair(paths)) {
      onStage?.call(command.title);
      final output = await exiftool.run(command, knownPaths: known);
      outputs.add(output);
      onLog?.call(logEntryFor(exiftool, command, output));
      if (output.startFailed || output.timedOut) break;
    }
    repaired.addAll(paths.map(pathKey));
  }

  Future<OpOutcome> _assess(
    OpPlan plan,
    List<ExifOutput> outputs,
    DateTime startedBefore, {
    Set<String> repaired = const {},
  }) async {
    final status = <String, OutcomeStatus>{
      for (final path in plan.reportedFiles) pathKey(path): OutcomeStatus.ok,
    };
    final details = <String, String>{};

    void set(String path, OutcomeStatus value, String detail) {
      final key = pathKey(path);
      final current = status[key];
      // A failure outweighs a warning, a warning a clean result.
      if (current != null && current.index > value.index) return;
      status[key] = value;
      details[key] = detail;
    }

    String problemText(Iterable<ExifOutput> list) => [
          for (final output in list)
            ...[
              for (final message in output.messages)
                tr('{label}：{text}', {'label': message.label, 'text': message.text}),
              ...output.general,
            ],
        ].join(tr('；'));

    final first = outputs.firstOrNull;
    if (first != null && (first.startFailed || first.timedOut)) {
      final reason = first.timedOut ? tr('ExifTool 运行超时，已停止') : tr('无法运行 ExifTool：{error}', {'error': first.stderr.trim()});
      for (final path in plan.reportedFiles) {
        set(path, OutcomeStatus.failed, reason);
      }
      return OpOutcome(
        plan: plan,
        outputs: outputs,
        outcomes: _outcomes(plan, status, details),
        renamedTo: Map.of(plan.renamedTo),
        error: reason,
      );
    }

    for (final output in outputs) {
      for (final message in output.messages) {
        final path = message.path;
        if (path == null) continue;
        if (message.isError) {
          set(path, OutcomeStatus.failed, message.text);
        } else if (!message.text.startsWith('No writable tags set')) {
          set(path, OutcomeStatus.warning, message.text);
        }
      }
    }

    // These files were written only after the broken thumbnail was removed:
    // the operation is done, but the user should know the thumbnail is gone.
    for (final path in plan.targets) {
      if (repaired.contains(pathKey(path))) {
        set(path, OutcomeStatus.warning, tr('内嵌缩略图已损坏，无法读取，已移除后写入'));
      }
    }

    // Files the plan leaves alone on purpose were shown as skipped in the
    // preview; they are reported the same way here, with the reason.
    final reasons = {for (final row in plan.changes) if (row.problem) pathKey(row.file): row.after};
    final touched = {for (final path in plan.targets) pathKey(path)};
    for (final path in plan.files) {
      final key = pathKey(path);
      if (!touched.contains(key) && status[key] == OutcomeStatus.ok) {
        set(path, OutcomeStatus.skipped, reasons[key] ?? tr('不需要处理'));
      }
    }

    // A command that failed as a whole without naming a file, for example
    // an unknown tag name ("Nothing to do."): every file failed.
    if (outputs.isNotEmpty &&
        outputs.every((output) => output.failed) &&
        !status.values.contains(OutcomeStatus.failed) &&
        outputs.any((output) => output.general.isNotEmpty)) {
      final reason = problemText(outputs);
      for (final path in plan.targets) {
        set(path, OutcomeStatus.failed, reason);
      }
    }

    // Read back the tags that were supposed to change.
    final checkable = [
      for (final path in plan.expected.keys)
        if (status[pathKey(path)] != OutcomeStatus.failed &&
            status[pathKey(path)] != OutcomeStatus.renamed &&
            File(path).existsSync())
          path,
    ];
    if (checkable.isNotEmpty && plan.expected.isNotEmpty) {
      final tags = {
        for (final path in checkable) ...plan.expected[path]!.keys,
      }.toList();
      Map<String, Map<String, dynamic>> actual;
      try {
        actual = await service.readTags(checkable, tags: tags);
      } on Object {
        actual = {};
      }
      for (final path in checkable) {
        final object = actual[pathKey(path)];
        final mismatches = <String>[];
        for (final entry in plan.expected[path]!.entries) {
          final value = object == null ? null : tagValue(object, entry.key);
          if (!valueMatches(value, entry.value)) {
            mismatches.add(
              tr('{tag}应为 {expected}，实际为 {actual}', {
                'tag': tagLabel(entry.key),
                'expected': describeValue(entry.value),
                'actual': describeValue(value),
              }),
            );
          }
        }
        if (mismatches.isNotEmpty) {
          set(path, OutcomeStatus.unchanged, tr('与预期不一致：{details}', {'details': mismatches.join(tr('；'))}));
        }
      }
    }

    // Renames: ExifTool prints each new name. The new file must exist and
    // the old one be gone.
    final renamedTo = <String, String>{};
    final executed = <String, String>{};
    final plannedKeys = {for (final path in plan.renamedTo.keys) pathKey(path)};
    for (final output in outputs) {
      for (final line in output.renames) {
        final key = pathKey(line.from);
        if (plannedKeys.contains(key)) executed[key] = p.normalize(line.to);
      }
    }
    for (final entry in plan.renamedTo.entries) {
      final from = entry.key;
      final plannedTo = entry.value;
      final to = executed[pathKey(from)] ?? plannedTo;
      if (from == to) continue;
      renamedTo[from] = to;
      // Only the letter case of the name may have changed: both spellings
      // are the same file on Windows, so the old name still "exists".
      final done = File(to).existsSync() && (!File(from).existsSync() || samePath(from, to));
      if (done) {
        set(
          from,
          OutcomeStatus.renamed,
          samePath(to, plannedTo) ? '' : tr('文件名与预览不同，实际为 {name}', {'name': p.basename(to)}),
        );
      } else if (File(from).existsSync()) {
        set(from, OutcomeStatus.failed, tr('文件没有被重命名'));
      } else {
        set(from, OutcomeStatus.failed, tr('重命名后的文件状态不符合预期（{path}）', {'path': to}));
      }
    }

    // Backups: restored or deleted means the _original file is gone.
    if (plan.expectBackupsGone) {
      for (final path in plan.targets) {
        if (File(backupPathOf(path)).existsSync()) {
          set(path, OutcomeStatus.failed, tr('备份文件仍然存在'));
        }
      }
    }

    // Extractions: a file is fine when an image with its name was written.
    final extracted = plan.extracted;
    if (extracted != null) {
      final written = _imagesWrittenAfter(extracted, startedBefore);
      for (final path in plan.targets) {
        if (status[pathKey(path)] == OutcomeStatus.failed) continue;
        final base = p.basenameWithoutExtension(path);
        if (!written.any((name) => name == '$base${extracted.suffix}.jpg' || name.startsWith('$base-${extracted.suffix}'))) {
          set(path, OutcomeStatus.noImage, tr('文件里没有内嵌的图片'));
        }
      }
    }

    return OpOutcome(
      plan: plan,
      outputs: outputs,
      outcomes: _outcomes(plan, status, details),
      renamedTo: renamedTo,
    );
  }

  static Set<String> _imagesWrittenAfter(({String directory, String suffix}) extracted, DateTime since) {
    try {
      return {
        for (final entity in Directory(extracted.directory).listSync())
          if (entity is File && entity.lastModifiedSync().isAfter(since))
            p.basename(entity.path),
      };
    } on FileSystemException {
      return {};
    }
  }

  static List<FileOutcome> _outcomes(OpPlan plan, Map<String, OutcomeStatus> status, Map<String, String> details) => [
        for (final path in plan.files)
          if (status.containsKey(pathKey(path)))
            FileOutcome(path, status[pathKey(path)]!, details[pathKey(path)]),
      ];
}
