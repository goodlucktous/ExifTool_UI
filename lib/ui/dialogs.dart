import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../i18n/i18n.dart';
import '../ops/plan.dart';
import '../ops/runner.dart';
import 'common.dart';

/// The version shown in "About". Keep it in step with pubspec.yaml.
const appVersion = '0.18.0';

/// How ExifTool command lines are shown.
const commandStyle = TextStyle(
  fontFamily: 'Consolas',
  fontFamilyFallback: ['Cascadia Mono', 'Microsoft YaHei', 'DejaVu Sans Mono', 'Noto Sans Mono CJK SC', 'monospace'],
  fontSize: 12,
);

/// What an operation is about to do, file by file and value by value,
/// before anything is written.
class PreviewDialog extends StatefulWidget {
  const PreviewDialog({super.key, required this.plan, required this.executable});

  final OpPlan plan;

  /// How the ExifTool command starts, for the command line that is shown.
  final String executable;

  @override
  State<PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<PreviewDialog> {
  var _onlySkipped = false;

  static const _file = 250.0;
  static const _field = 126.0;
  static const _before = 214.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = widget.plan;
    final changes = plan.changes;
    final skipped = changes.where((row) => row.problem).toList();
    final shown = _onlySkipped ? skipped : changes;
    final label = theme.textTheme.labelLarge;
    return AlertDialog(
      title: Text(plan.hasWork ? tr('确认变更：{title}', {'title': plan.title}) : tr('没有需要更改的文件')),
      contentPadding: const EdgeInsets.fromLTRB(22, 16, 22, 4),
      content: SizedBox(
        // A fixed width, and no more than this height: a table of two rows
        // leaves it at that. (The width has to be fixed: the dialog measures
        // it, and a table cannot be measured.)
        width: 920,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 540),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (plan.note != null) ...[
                _Note(plan.note!),
                const SizedBox(height: 10),
              ],
              Text(
                plan.hasWork
                    ? tr('{n} 个文件会被更改{skipped}。', {
                        'n': plan.targets.length,
                        'skipped': skipped.isEmpty
                            ? ''
                            : tr('，另外 {n} 项被跳过，这些文件不会被动', {'n': skipped.length}),
                      })
                    : tr('所选文件都不需要处理：'),
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              for (final command in plan.commands)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: SelectableText(command.commandLine(widget.executable), style: commandStyle),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(tr('变更'), style: label),
                  const Spacer(),
                  if (skipped.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tr('只看被跳过的')),
                        Checkbox(
                          value: _onlySkipped,
                          onChanged: (value) => setState(() => _onlySkipped = value ?? false),
                        ),
                      ],
                    ),
                ],
              ),
              const Divider(height: 1),
              SizedBox(
                height: 28,
                child: Row(
                  children: [
                    _head(tr('文件'), _file, label),
                    _head(tr('项目'), _field, label),
                    _head(tr('之前'), _before, label),
                    Expanded(child: Text(tr('之后'), style: label)),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SizedBox(
                  // As tall as the rows are, up to a limit: a table of two
                  // rows should not leave a page of empty space. Rows with
                  // long text are taller than the estimate, so a long table
                  // scrolls a little sooner than it would otherwise.
                  height: (shown.length * 34.0).clamp(64.0, 400.0),
                  // The scrollbar and the table share a controller, so the
                  // thumb can be dragged.
                  child: ScrollArea(
                    builder: (context, scroll) => Scrollbar(
                      controller: scroll,
                      child: ListView.builder(
                        controller: scroll,
                        itemCount: shown.length,
                        itemBuilder: (context, index) => _ChangeRowView(
                          row: shown[index],
                          file: _file,
                          field: _field,
                          before: _before,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (plan.hasWork)
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('取消'))),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(plan.hasWork),
          child: Text(plan.hasWork ? tr('执行') : tr('关闭')),
        ),
      ],
    );
  }

  static Widget _head(String text, double width, TextStyle? style) =>
      SizedBox(width: width, child: Text(text, style: style));
}

class _ChangeRowView extends StatelessWidget {
  const _ChangeRowView({required this.row, required this.file, required this.field, required this.before});

  final ChangeRow row;
  final double file;
  final double field;
  final double before;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme.bodySmall;
    return Tooltip(
      message: row.file,
      waitDuration: const Duration(seconds: 1),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant, width: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: file, child: Text(p.basename(row.file), maxLines: 1, overflow: TextOverflow.ellipsis, style: text)),
            SizedBox(width: field, child: Text(row.field, maxLines: 1, overflow: TextOverflow.ellipsis, style: text)),
            SizedBox(
              width: before,
              child: Text(
                row.before,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text?.apply(color: scheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (row.problem)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(Icons.skip_next, size: 15, color: scheme.error),
                    ),
                  Expanded(
                    child: Text(
                      row.after,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text?.apply(color: row.problem ? scheme.error : null),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A remark above the table, e.g. what a strip keeps or what a rename
/// cannot promise.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(8)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 17, color: scheme.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(text, style: TextStyle(fontSize: 12.5, color: scheme.onSecondaryContainer)),
          ),
        ],
      ),
    );
  }
}

/// How an operation went: the files that need a look, and those skipped.
///
/// Pops with true when the user wants to see the log.
class ResultDialog extends StatelessWidget {
  const ResultDialog({super.key, required this.outcome});

  final OpOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = [...outcome.problems, ...outcome.skipped];
    final failed = outcome.error != null || rows.any((item) => item.isProblem);
    final title = outcome.error != null
        ? tr('操作没有完成')
        : failed
            ? tr('完成，有失败的文件')
            : tr('完成，有需要看一下的文件');
    return AlertDialog(
      title: Text(title),
      contentPadding: const EdgeInsets.fromLTRB(22, 16, 22, 4),
      content: SizedBox(
        width: 800,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(outcome.summary, style: theme.textTheme.titleSmall),
              const SizedBox(height: 10),
              if (rows.isEmpty)
                Text(tr('没有需要额外留意的文件。'), style: theme.textTheme.bodySmall)
              else
                Flexible(
                  child: SizedBox(
                    // As tall as the rows are, up to a limit (see the table of
                    // the preview).
                    height: (rows.length * 24.0).clamp(48.0, 360.0),
                    child: ScrollArea(
                      builder: (context, scroll) => Scrollbar(
                        controller: scroll,
                        child: ListView.builder(
                          controller: scroll,
                          itemCount: rows.length,
                          itemBuilder: (context, index) => _ResultRow(rows[index]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(tr('查看日志'))),
        FilledButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('关闭'))),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.outcome);

  final FileOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, color) = switch (outcome.status) {
      OutcomeStatus.ok => (Icons.check_circle_outline, scheme.primary),
      OutcomeStatus.warning => (Icons.warning_amber_rounded, scheme.tertiary),
      OutcomeStatus.unchanged => (Icons.error_outline, scheme.error),
      OutcomeStatus.failed => (Icons.error_outline, scheme.error),
      OutcomeStatus.noImage => (Icons.image_not_supported_outlined, scheme.onSurfaceVariant),
      OutcomeStatus.renamed => (Icons.drive_file_rename_outline, scheme.primary),
      OutcomeStatus.skipped => (Icons.do_not_disturb_on_outlined, scheme.onSurfaceVariant),
    };
    final detail = outcome.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          SizedBox(
            width: 260,
            child: Tooltip(
              message: outcome.path,
              waitDuration: const Duration(seconds: 1),
              child: Text(p.basename(outcome.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
            ),
          ),
          SizedBox(
            width: 120,
            child: Text(outcome.status.label, style: theme.textTheme.bodySmall?.apply(color: color)),
          ),
          Expanded(
            child: SelectableText(
              detail ?? '',
              style: theme.textTheme.bodySmall?.apply(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showAboutDialogFor(BuildContext context, {required String? exiftool}) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('ExifTool 批量工具')),
        content: SizedBox(
          width: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('版本 {version}', {'version': appVersion})),
              const SizedBox(height: 8),
              Text(
                tr('读写照片、视频等文件的元数据：改日期时间、按拍摄日期改名、'
                    '编辑标签、清除或复制元数据、写入位置、提取内嵌缩略图。\n'
                    '所有写入都先预览、再执行、最后回读核对。'),
              ),
              const SizedBox(height: 8),
              Text(tr('使用的 ExifTool：{where}', {'where': exiftool ?? tr('没有找到')}), style: themeBody(context)),
              const SizedBox(height: 8),
              Text(tr('本软件作者：BrightOcean。本软件是免费软件，按现状提供，使用中造成的任何损失由使用者自行承担。')),
              const SizedBox(height: 8),
              Text(tr('元数据的读写由 ExifTool 完成，ExifTool 由 Phil Harvey 开发。')),
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('关闭'))),
        ],
      ),
    );

TextStyle? themeBody(BuildContext context) => Theme.of(context).textTheme.bodySmall;

Future<void> showHelp(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('怎么用')),
      content: SizedBox(
        width: 560,
        child: ScrollArea(
          builder: (context, scroll) => Scrollbar(
            controller: scroll,
            child: SingleChildScrollView(
              controller: scroll,
              child: SelectableText(
                tr('1. 打开一个文件夹，或把文件拖进窗口。\n'
                    '2. 用筛选框缩小范围（支持 * 和 ?，例如 IMG_*.jpg），点表头排序。\n'
                    '3. 选文件：单击选中一个，Ctrl+点击加减，Shift+点击选一段，Ctrl+A 全选；'
                    '上下箭头逐个切换当前文件，Home/End 跳到第一个/最后一个文件，左右箭头滚动列；按 Enter 或空格切换当前文件的选中状态。\n'
                    '   列表里的文字可以拖选，右键“复制”复制选中的内容；没有拖选时，'
                    '复制右键所在单元格的整条信息（文件名、时间等）。\n'
                    '4. 在右侧“操作”里选一项，填好参数，点“预览变更”。\n'
                    '5. 看清楚每个文件会从什么变成什么，再点“执行”。\n\n'
                    '写入方式在工具栏上：默认每次写入都留一份 <文件名>_original 备份，'
                    '需要时可以在“清除/复制”里恢复或删除备份。\n'
                    '重命名之后，本次运行期间可以撤销。\n'
                    '下方“日志”记下了每一条 ExifTool 命令和输出，可以对照学习命令行的写法。'),
                style: themeBody(context)?.copyWith(height: 1.5),
              ),
            ),
          ),
        ),
      ),
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('关闭'))),
        ],
      ),
    );
