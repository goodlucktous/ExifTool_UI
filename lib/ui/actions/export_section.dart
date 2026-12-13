import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../i18n/i18n.dart';
import '../../ops/export_op.dart';
import '../../ops/runner.dart';
import '../../state/app_model.dart';
import '../common.dart';
import '../pickers.dart';
import '../run_flow.dart';

/// What an export contains.
enum _ExportKind {
  list(ExportFormat.csv, true),
  allCsv(ExportFormat.csv, false),
  allJson(ExportFormat.json, false),
  allText(ExportFormat.text, false);

  const _ExportKind(this.format, this.listOnly);

  final ExportFormat format;

  /// Only the columns of the list, not every tag.
  final bool listOnly;

  String get label => switch (this) {
        _ExportKind.list => tr('列表（Excel 表格）'),
        _ExportKind.allCsv => tr('全部元数据（Excel 表格）'),
        _ExportKind.allJson => tr('全部元数据（JSON）'),
        _ExportKind.allText => tr('全部元数据（分组文本）'),
      };

  /// What is in the file, in plain words.
  String get detail => switch (this) {
        _ExportKind.list => tr('文件名、文件夹、各个日期、尺寸、相机、大小：和左边列表一样，适合整理台账'),
        _ExportKind.allCsv => tr('每个标签一列，文件之间不同的标签会并排出现'),
        _ExportKind.allJson => tr('每个文件一个对象，标签按组归类，适合再导入其他程序'),
        _ExportKind.allText => tr('和人读起来一样：按组分行，一个标签一行'),
      };
}

/// Saving the metadata of files into a file.
class ExportSection extends StatefulWidget {
  const ExportSection({super.key, required this.model});

  final AppModel model;

  @override
  State<ExportSection> createState() => _ExportSectionState();
}

class _ExportSectionState extends State<ExportSection> {
  _ExportKind _kind = _ExportKind.list;

  /// Export the selected files only, or everything in the list.
  var _selectedOnly = true;

  Future<void> _export() async {
    try {
      await _exportToChosenFile();
    } on Object catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _exportToChosenFile() async {
    final model = widget.model;
    final tool = model.exiftool;
    final files = (_selectedOnly ? model.selectedEntries : model.visible).map((entry) => entry.path).toList();
    if (files.isEmpty) throw ArgumentError(_selectedOnly ? tr('请先在列表里选择文件') : tr('列表里没有文件'));
    final now = DateTime.now();
    final name = tr('元数据_{kind}_{date}.{extension}', {
      'kind': _kind.listOnly ? tr('列表') : tr('全部'),
      'date': '${now.year}${_two(now.month)}${_two(now.day)}_${_two(now.hour)}${_two(now.minute)}',
      'extension': _kind.format.extension,
    });
    final target = await pickSaveFile(name);
    if (target == null || !mounted) return;
    final command = exportCommand(_kind.format, files, tags: _kind.listOnly ? listExportTags : const []);
    final output = await tool!.run(command);
    model.addLog(logEntryFor(tool, command, output));
    if (output.startFailed || output.timedOut) {
      throw StateError(tr('无法运行 ExifTool：{error}', {'error': output.stderr.trim()}));
    }
    // Excel reads UTF-8 only when the file starts with its mark.
    final text = _kind.format == ExportFormat.csv || _kind.format == ExportFormat.text;
    await File(target).writeAsString('${text ? '\uFEFF' : ''}${output.stdout}', encoding: utf8, flush: true);
    if (mounted) {
      showSnack(context, tr('已导出 {n} 个文件的元数据：{name}', {'n': files.length, 'name': p.basename(target)}));
    }
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return ListenableBuilder(
      listenable: model,
      // Worked out here, on every change of the selection: a button that
      // stayed grey after files were selected would look broken.
      builder: (context, _) => ActionPage(children: [
        SectionCard(
          title: tr('导出元数据'),
          subtitle: tr('把文件的元数据存成一个文件。'),
          icon: Icons.ios_share,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<_ExportKind>(
                initialValue: _kind,
                isExpanded: true,
                isDense: true,
                decoration: InputDecoration(labelText: tr('导出内容')),
                items: [
                  for (final kind in _ExportKind.values)
                    DropdownMenuItem(
                      value: kind,
                      child: Text(kind.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() => _kind = value!),
              ),
              const SizedBox(height: 6),
              Hint(_kind.detail),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SectionCard(
          title: tr('导出哪些文件'),
          child: RadioGroup<bool>(
            groupValue: _selectedOnly,
            onChanged: (value) => setState(() => _selectedOnly = value!),
            child: Column(
              children: [
                _scope(true, tr('已选的文件'), model.selectedCount),
                _scope(false, tr('列表里的全部文件'), model.visible.length),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: (_selectedOnly ? model.selectedCount == 0 : model.visible.isEmpty) || model.busy ? null : _export,
          icon: const Icon(Icons.save_alt, size: 19),
          label: Text(tr('选择位置并导出…')),
        ),
        const SizedBox(height: 8),
        Hint(tr('表格和文本文件开头会带上 UTF-8 标记，这样 Excel 打开中文不会乱码。')),
      ]),
    );
  }

  Widget _scope(bool selected, String label, int count) => RadioListTile<bool>(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        value: selected,
        title: Text(tr('{label}（{n} 个）', {'label': label, 'n': count})),
      );
}
