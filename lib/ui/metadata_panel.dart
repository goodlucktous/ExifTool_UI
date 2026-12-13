import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/model/file_entry.dart';
import '../i18n/i18n.dart';
import '../i18n/tag_names.dart';
import '../state/app_model.dart';
import 'common.dart';

/// Every tag of the selected file with its value, as ExifTool reads them.
class MetadataPanel extends StatelessWidget {
  const MetadataPanel({super.key, required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final theme = Theme.of(context);
          final entry = model.current;
          if (entry == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.list_alt_outlined, size: 52, color: theme.colorScheme.outline),
                  const SizedBox(height: 10),
                  Text(
                    tr('在列表里点一个文件，这里显示它的全部元数据。'),
                    style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            );
          }
          // A new state per file: the tags are read once for it.
          return _TagsView(key: ValueKey('tags:${entry.path}'), model: model, entry: entry);
        },
      );
}

class _TagsView extends StatefulWidget {
  const _TagsView({super.key, required this.model, required this.entry});

  final AppModel model;
  final FileEntry entry;

  @override
  State<_TagsView> createState() => _TagsViewState();
}

class _TagsViewState extends State<_TagsView> {
  final _search = TextEditingController();
  late final Future<Map<String, dynamic>?> _tags;

  @override
  void initState() {
    super.initState();
    final service = widget.model.service;
    _tags = service == null ? Future.value(null) : service.readAllTags(widget.entry.path);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The tags that match the search, each behind the header of its group
  /// (a row without a tag). The groups come in the order a person reads
  /// them; within a group it is ExifTool's order.
  List<(String group, String tag, String value)> _shown(Map<String, dynamic> tags, String query) {
    final needle = query.trim().toLowerCase();
    final groups = <String, List<(String, String)>>{};
    for (final entry in tags.entries) {
      final value = entry.value is List ? (entry.value as List).join(', ') : entry.value.toString();
      final key = entry.key;
      // Keys look like `ExifIFD:DateTimeOriginal`; a few have no group.
      final separator = key.indexOf(':');
      final group = separator < 0 ? '' : key.substring(0, separator);
      final tag = separator < 0 ? key : key.substring(separator + 1);
      final description = isEnglish ? null : tagDescription(tag);
      if (needle.isNotEmpty &&
          !key.toLowerCase().contains(needle) &&
          !value.toLowerCase().contains(needle) &&
          !(description?.toLowerCase().contains(needle) ?? false)) {
        continue;
      }
      (groups[group] ??= []).add((tag, value));
    }
    final names = groups.keys.toList();
    final order = [for (var index = 0; index < names.length; index++) (index, names[index])]
      ..sort((a, b) {
        final rank = _groupRank(a.$2).compareTo(_groupRank(b.$2));
        return rank != 0 ? rank : a.$1.compareTo(b.$1);
      });
    return [
      for (final (_, group) in order) ...[
        (group, '', ''),
        for (final (tag, value) in groups[group]!) (group, tag, value),
      ],
    ];
  }

  /// Smaller comes first: what the camera wrote, then a maker's own notes,
  /// then what editing software adds, then ExifTool's bookkeeping.
  static int _groupRank(String group) {
    const camera = ['IFD0', 'ExifIFD', 'GPS'];
    const editing = ['XMP', 'IPTC', 'Photoshop', 'ICC-header', 'ICC-view', 'ICC-meas', 'Adobe', 'APP14', 'Flashpix', 'InteropIFD', 'IFD1'];
    const bookkeeping = ['ExifTool', 'System', 'File', 'Composite'];
    if (camera.contains(group)) return 0;
    if (editing.contains(group)) return 2;
    if (bookkeeping.contains(group)) return 3;
    // Tags without a group, such as SourceFile, go last of all.
    return group.isEmpty ? 4 : 1;
  }

  Future<void> _copyAll(Map<String, dynamic> tags) async {
    final text = [
      for (final entry in tags.entries)
        '${entry.key} = ${entry.value is List ? (entry.value as List).join(', ') : entry.value}',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: '${widget.entry.path}\n$text'));
    if (mounted) showCopied(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: Row(
            children: [
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: _search,
                  builder: (context, value, _) => TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: tr('搜索标签名、说明或值'),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      isDense: true,
                      suffixIcon: value.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: tr('清除'),
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: _search.clear,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              FutureBuilder(
                future: _tags,
                builder: (context, snapshot) => IconButton(
                  tooltip: tr('复制全部标签'),
                  onPressed: snapshot.data == null ? null : () => _copyAll(snapshot.data!),
                  icon: const Icon(Icons.copy_all_outlined, size: 20),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder(
            future: _tags,
            builder: (context, snapshot) {
              final tags = snapshot.data;
              if (snapshot.hasError) {
                return Center(child: Text(tr('读取失败：{error}', {'error': snapshot.error})));
              }
              if (tags == null) {
                return const Center(child: CircularProgressIndicator(strokeWidth: 2));
              }
              return ValueListenableBuilder(
                valueListenable: _search,
                builder: (context, value, _) {
                  final rows = _shown(tags, value.text);
                  if (rows.isEmpty) return Center(child: Text(tr('没有匹配的标签')));
                  return SelectionArea(
                    // One controller for the scrollbar and the list, so
                    // the thumb can be dragged.
                    child: ScrollArea(
                      builder: (context, scroll) => Scrollbar(
                        controller: scroll,
                        child: ListView.builder(
                          controller: scroll,
                          itemCount: rows.length + 1,
                          itemBuilder: (context, index) {
                            if (index == 0) return _fileLine(theme);
                            final (group, tag, value) = rows[index - 1];
                            if (tag.isEmpty) return _GroupHeader(group: group);
                            return _TagRow(tag: tag, value: value);                          },
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _fileLine(ThemeData theme) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        child: Tooltip(
          message: widget.entry.path,
          child: Text(
            widget.entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
        ),
      );
}

void showCopied(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('已复制到剪贴板')), width: 260, duration: const Duration(seconds: 1)),
    );

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final String group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Text(
        _groupLabel(group),
        style: theme.textTheme.labelLarge?.apply(color: theme.colorScheme.primary),
      ),
    );
  }
}

/// The name of a group of tags, saying where the values come from: the
/// camera's EXIF block, the file system, or what ExifTool computes.
String _groupLabel(String group) => switch (group) {
      '' => tr('其他'),
      'IFD0' => 'EXIF (IFD0)',
      'ExifIFD' => 'EXIF (ExifIFD)',
      'GPS' => 'EXIF (GPS)',
      'System' => tr('文件系统（System）'),
      'File' => tr('文件属性（File）'),
      'Composite' => tr('计算值（Composite）'),
      'XMP' => 'XMP',
      'IPTC' => 'IPTC',
      _ => group,
    };

class _TagRow extends StatelessWidget {
  const _TagRow({required this.tag, required this.value});

  final String tag;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The English tag name stays first-class: it is what the command line
    // and the ExifTool documentation use. In Chinese a short description
    // sits above it.
    final description = isEnglish ? null : tagDescription(tag);
    final tagStyle = theme.textTheme.bodySmall?.apply(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 3, 12, 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 190,
            child: description == null
                ? Text(tag, style: tagStyle)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(description, style: theme.textTheme.bodySmall),
                      Text(
                        tag,
                        style: tagStyle?.copyWith(fontSize: 11, height: 1.25),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
          ),
          Expanded(
            child: SelectableText(value, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
