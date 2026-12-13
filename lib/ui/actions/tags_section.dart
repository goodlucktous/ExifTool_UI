import 'package:material_ui/material_ui.dart';

import '../../i18n/i18n.dart';
import '../../ops/plan.dart';
import '../../ops/tag_ops.dart';
import '../../state/app_model.dart';
import '../common.dart';
import '../dialogs.dart';
import '../run_flow.dart';

/// Writing and removing tags: the usual ones as a form, anything else as
/// `TAG=value` lines.
class TagsSection extends StatefulWidget {
  const TagsSection({super.key, required this.model});

  final AppModel model;

  @override
  State<TagsSection> createState() => _TagsSectionState();
}

class _TagsSectionState extends State<TagsSection> {
  final _values = {for (final field in commonTagFields()) field.id: TextEditingController()};

  /// The fields whose tag is to be deleted rather than written.
  final _delete = <String>{};
  String? _rating;
  var _deleteRating = false;
  final _custom = TextEditingController();

  @override
  void dispose() {
    for (final controller in _values.values) {
      controller.dispose();
    }
    _custom.dispose();
    super.dispose();
  }

  Future<OpPlan?> _plan() async {
    final model = widget.model;
    final files = model.selectedEntries.map((entry) => entry.path).toList();
    if (files.isEmpty) throw ArgumentError(tr('请先在列表里选择文件'));
    final edits = [
      ...editsFromForm(
        {for (final entry in _values.entries) entry.key: entry.value.text},
        deleteFields: _delete,
        rating: _rating,
        deleteRating: _deleteRating,
      ),
      ...editsFromCustomLines(_custom.text),
    ];
    if (edits.isEmpty) throw ArgumentError(tr('没有要写入或删除的标签'));
    // What the files have now, for the "before" column of the preview.
    final current = await model.service!.readTags(files, tags: {for (final edit in edits) tagNameOf(edit.tag)}.toList());
    return setTags(
      files,
      edits,
      model.writeOptions(),
      tempDirectory: await model.tempDirectory(),
      current: current,
    );
  }

  Widget _deleteToggle(String id, String label, {bool rating = false}) {
    final on = rating ? _deleteRating : _delete.contains(id);
    final theme = Theme.of(context);
    return IconButton(
      tooltip: on ? tr('不再删除，恢复为填写内容') : tr('删除这个标签（不写入内容）'),
      isSelected: on,
      selectedIcon: Icon(Icons.delete, size: 19, color: theme.colorScheme.error),
      icon: const Icon(Icons.delete_outline, size: 19),
      onPressed: () => setState(() {
        if (rating) {
          _deleteRating = !_deleteRating;
        } else if (on) {
          _delete.remove(id);
        } else {
          _delete.add(id);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final model = widget.model;
    return ActionPage(children: [
      SectionCard(
        title: tr('常用标签'),
        subtitle: tr('填了的会写进所选的每个文件；留空的不动。右侧按钮可以改成删除这个标签。'),
        icon: Icons.tag,
        child: Column(
          children: [
            for (final field in commonTagFields())
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _values[field.id],
                        enabled: !_delete.contains(field.id),
                        minLines: 1,
                        maxLines: field.id == 'description' ? 3 : 1,
                        decoration: InputDecoration(
                          labelText: field.label,
                          hintText: switch (field.id) {
                            'keywords' => tr('多个用逗号或分号分隔'),
                            'artist' => tr('作者 / 拍摄者'),
                            'copyright' => tr('版权'),
                            'title' => tr('标题'),
                            _ => tr('说明文字'),
                          },
                        ),
                      ),
                    ),
                    _deleteToggle(field.id, field.label),
                  ],
                ),
              ),
            Row(
              children: [
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _rating,
                    // The longest entry is wider than the field: it has to be
                    // cut off there, not stick out.
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('评分'), isDense: true),
                    items: [
                      DropdownMenuItem(value: null, child: Text(tr('不改动'))),
                      for (var stars = 0; stars <= 5; stars++)
                        DropdownMenuItem(
                          value: '$stars',
                          child: Text(tr('{n} 星  {stars}', {'n': stars, 'stars': '★' * stars}), overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _rating = value;
                      _deleteRating = false;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                _deleteToggle('rating', tr('评分'), rating: true),
                if (_deleteRating) ...[
                  const SizedBox(width: 4),
                  Text(tr('删除评分'), style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.error)),
                ],
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SectionCard(
        title: tr('其他标签'),
        subtitle: tr('一行一个“标签名=值”；值留空表示删除该标签。以 # 开头的行不算。'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _custom,
              minLines: 3,
              maxLines: 8,
              style: commandStyle,
              decoration: InputDecoration(
                hintText: tr('XPComment=假期旅行\nIPTC:City=青岛\nObjectName='),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 6),
            Hint(tr('标签名和 ExifTool 通用：Artist、Copyright、Keywords、Title、ImageDescription、XPComment…\n可以带组名，如 XMP-dc:Title、IPTC:Keywords。具体有哪些标签可以查 ExifTool 的文档。')),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ListenableBuilder(
        listenable: model,
        builder: (context, _) => FilledButton.icon(
          onPressed: model.selectedCount == 0 || model.busy ? null : () => launchPlan(context, model, _plan),
          icon: const Icon(Icons.preview_outlined, size: 19),
          label: Text(tr('预览变更…')),
        ),
      ),
    ]);
  }
}
