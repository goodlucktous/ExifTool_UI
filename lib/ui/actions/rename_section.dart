import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/settings_store.dart' show Settings;
import '../../i18n/i18n.dart';
import '../../ops/plan.dart';
import '../../ops/rename_op.dart';
import '../../ops/runner.dart';
import '../../state/app_model.dart';
import '../common.dart';
import '../dialogs.dart';
import '../pickers.dart';
import '../run_flow.dart';

/// New names built from a date, or from custom characters plus the fixed
/// `%%-c.%%e` tail.
class RenameSection extends StatefulWidget {
  const RenameSection({super.key, required this.model});

  final AppModel model;

  @override
  State<RenameSection> createState() => _RenameSectionState();
}

class _RenameSectionState extends State<RenameSection> {
  RenameMode _mode = RenameMode.date;
  String _source = 'DateTimeOriginal';
  late final TextEditingController _format;
  late final TextEditingController _custom;
  final _target = TextEditingController();

  @override
  void initState() {
    super.initState();
    _format = TextEditingController(text: widget.model.settings.renameFormat);
    _custom = TextEditingController(text: widget.model.settings.customRenameText);
  }

  @override
  void dispose() {
    _format.dispose();
    _custom.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<OpPlan?> _plan() async {
    final model = widget.model;
    final tool = model.exiftool;
    final files = model.selectedEntries.map((entry) => entry.path).toList();
    if (files.isEmpty) throw ArgumentError(tr('请先在列表里选择文件'));
    final problem = switch (_mode) {
      RenameMode.date => validateRenameFormat(_format.text),
      RenameMode.custom => validateCustomRename(_custom.text),
    };
    if (problem != null) throw ArgumentError(problem);
    final target = _target.text.trim();
    // Asks ExifTool for the new names; nothing is renamed yet.
    final preview = await previewRename(
      tool!,
      switch (_mode) {
        RenameMode.date => RenameRequest(
            files: files,
            sourceTag: _source,
            format: _format.text.trim(),
            destinationDirectory: target.isEmpty ? null : target,
          ),
        RenameMode.custom => RenameRequest.custom(
            files: files,
            text: _custom.text.trim(),
            destinationDirectory: target.isEmpty ? null : target,
          ),
      },
    );
    for (final (command, output) in preview.runs) {
      model.addLog(logEntryFor(tool, command, output));
    }
    return preview.plan;
  }

  Future<void> _preview() async {
    await launchPlan(context, widget.model, _plan);
    if (mounted) {
      widget.model.updateSettings((settings) {
        if (_mode == RenameMode.custom) {
          settings.customRenameText = _custom.text.trim();
        } else {
          settings.renameFormat = _format.text.trim();
        }
      });
    }
  }

  Future<void> _pickTarget() async {
    final folder = await pickFolder();
    if (folder != null && mounted) setState(() => _target.text = folder);
  }

  /// The command the current mode, source, text and folder stand for.
  String get _command {
    final folder = _target.text.trim();
    final pattern = _mode == RenameMode.custom
        ? '${_custom.text.trim().isEmpty ? tr('自定义字符') : _custom.text.trim()}$customFileSuffix'
        : (_format.text.trim().isEmpty ? Settings.defaultRenameFormat : _format.text.trim());
    final full = folder.isEmpty ? pattern : '${p.normalize(folder)}${p.separator}$pattern';
    return _mode == RenameMode.custom
        ? 'exiftool "-FileName=$full" *.jpg -overwrite_original'
        : 'exiftool "-FileName<$_source" -d "$full" *.jpg -overwrite_original';
  }

  /// What the current input would make of the file the panels show, for the
  /// example under the custom field. Falls back to the first selected file,
  /// then to [example], when there is no file to work from.
  String _exampleName(String example, String format) {
    final entry = widget.model.current ?? widget.model.selectedEntries.firstOrNull;
    if (entry == null) return example;
    if (_mode == RenameMode.custom) {
      final text = _custom.text.trim();
      if (text.isEmpty || validateCustomRename(text) != null) return example;
      return customRenameExampleName(text, entry.path, destination: _target.text);
    }
    return renameExampleName(format, entry.dateOf(_source), entry.path, destination: _target.text) ?? example;
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final problem = switch (_mode) {
      RenameMode.date => validateRenameFormat(_format.text),
      RenameMode.custom => validateCustomRename(_custom.text),
    };
    final custom = _mode == RenameMode.custom;
    return ActionPage(children: [
      SectionCard(
        title: tr('命名方式'),
        icon: Icons.drive_file_rename_outline,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<RenameMode>(
              initialValue: _mode,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(),
              items: [
                DropdownMenuItem(value: RenameMode.date, child: Text(tr('按日期重命名'), overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: RenameMode.custom, child: Text(tr('自定义重命名'), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (value) => setState(() => _mode = value!),
            ),
            const SizedBox(height: 6),
            Text(_command, style: commandStyle),
            const SizedBox(height: 4),
            Hint(tr(custom
                ? '自己写一段文字作为新文件名的开头，后面固定加上 %%-c.%%e'
                : '用拍摄时间或文件时间算出新文件名')),
            const SizedBox(height: 10),
            if (custom) ...[
              LabeledField(
                label: tr('自定义字符'),
                labelWidth: 80,
                width: 300,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _custom,
                        style: commandStyle,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(hintText: tr('例如：旅行_'), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(customRenameSuffix, style: commandStyle),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Hint(
                problem ??
                    tr('新文件名 = 自定义字符 + %%-c.%%e：同名时按顺序加 -1、-2，%%e 保留原扩展名。\n'
                        '例如：{example}', {'example': _exampleName('${tr('自定义字符')}.jpg', customRenameSuffix)}),
                warn: problem != null,
              ),
            ] else ...[
              LabeledField(
                label: tr('日期来源'),
                labelWidth: 80,
                width: 236,
                child: DropdownButtonFormField<String>(
                  initialValue: _source,
                  isDense: true,
                  isExpanded: true,
                  items: [
                    for (final (tag, label) in renameSources()) DropdownMenuItem(value: tag, child: Text(label)),
                  ],
                  onChanged: (value) => setState(() => _source = value!),
                ),
              ),
              const SizedBox(height: 10),
              LabeledField(
                label: tr('文件名格式'),
                labelWidth: 80,
                width: 236,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _format,
                        style: commandStyle,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(hintText: 'IMG_%Y%m%d_%H%M%S%%-c.%%e', isDense: true),
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: tr('常用格式'),
                      icon: const Icon(Icons.expand_more),
                      onSelected: (format) => setState(() => _format.text = format),
                      itemBuilder: (context) => [
                        for (final (example, format) in renamePresets)
                          PopupMenuItem(
                            value: format,
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                _exampleName(example, format),
                                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                              ),
                              subtitle: Text(format, style: commandStyle),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Hint(
                problem ??
                    tr('%Y 年　%m 月　%d 日　%H 时　%M 分　%S 秒　%%-c 重名时依次加 -1、-2　%%e 保留原扩展名\n'
                        '格式以 IMG_ 开头时，视频文件会自动改用 VID_ 前缀'),
                warn: problem != null,
              ),
            ],
            const SizedBox(height: 10),
            LabeledField(
              label: tr('目标文件夹'),
              labelWidth: 80,
              width: 236,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _target,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(hintText: tr('留空：原地改名'), isDense: true),
                    ),
                  ),
                  IconButton(tooltip: tr('选择文件夹'), onPressed: _pickTarget, icon: const Icon(Icons.folder_open, size: 19)),
                  IconButton(
                    tooltip: tr('清除'),
                    onPressed: _target.text.isEmpty ? null : () => setState(_target.clear),
                    icon: const Icon(Icons.clear, size: 17),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Hint(tr('填了文件夹就把文件移过去。文件夹不存在时会在执行时创建。')),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ListenableBuilder(
        listenable: model,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: model.selectedCount == 0 || model.busy ? null : _preview,
              icon: const Icon(Icons.preview_outlined, size: 19),
              label: Text(tr('预览新文件名…')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: model.canUndoRename && !model.busy ? () => undoRename(context, model) : null,
              icon: const Icon(Icons.undo, size: 19),
              label: Text(model.canUndoRename
                  ? tr('撤销上次重命名（{n} 个文件）', {'n': model.undoFileCount})
                  : tr('撤销上次重命名')),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Hint(
        tr('先让 ExifTool 算出新名字给你看，确认后才真的改名。\n'
            '改名不会产生备份，所以提供撤销；只在本次运行期间有效，关闭程序后就不能再撤销了。'),
      ),
    ]);
  }
}
