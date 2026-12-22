import 'package:material_ui/material_ui.dart';

import '../core/settings_store.dart';
import '../i18n/i18n.dart';
import '../state/app_model.dart';

/// The buttons above the list: opening, filtering, selecting, and how
/// writes are made.
class ToolBar extends StatefulWidget {
  const ToolBar({
    super.key,
    required this.model,
    required this.onOpenFolder,
    required this.onAddFiles,
  });

  final AppModel model;
  final VoidCallback onOpenFolder;
  final VoidCallback onAddFiles;

  @override
  State<ToolBar> createState() => _ToolBarState();
}

class _ToolBarState extends State<ToolBar> {
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filter.text = widget.model.filterText;
    widget.model.addListener(_followModel);
  }

  @override
  void didUpdateWidget(ToolBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model) {
      oldWidget.model.removeListener(_followModel);
      widget.model.addListener(_followModel);
      _filter.text = widget.model.filterText;
    }
  }

  /// Keeps the field on the model's filter text, which the menu can change
  /// too. What the user types arrives at the model first and is already the
  /// same when this runs.
  void _followModel() {
    final text = widget.model.filterText;
    if (_filter.text != text) {
      _filter.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_followModel);
    _filter.dispose();
    super.dispose();
  }

  Widget _viewButton(BuildContext context, FileView view, IconData icon, String tooltip) {
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.model.settings.fileView == view;
    return IconButton(
      tooltip: tooltip,
      onPressed: () => widget.model.updateSettings((it) => it.fileView = view),
      isSelected: selected,
      icon: Icon(icon, size: 18),
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: selected ? scheme.secondaryContainer : null,
        foregroundColor: selected ? scheme.onSecondaryContainer : null,
      ),
    );
  }

  /// A setting that changes what a folder scan returns takes effect at once.
  void _withRescan(VoidCallback change) {
    change();
    final folder = widget.model.folder;
    if (folder != null && !widget.model.busy) widget.model.openFolder(folder);
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final idle = !model.busy;
    final settings = model.settings;
    final divider = const Padding(
      padding: EdgeInsets.symmetric(horizontal: 6),
      child: SizedBox(height: 24, child: VerticalDivider(width: 1)),
    );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      // As wide as the window, so that a second line starts at the left
      // edge like the first; otherwise the toolbar shrinks to its content.
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          child: ListenableBuilder(
            listenable: model,
            builder: (context, _) => Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: idle ? widget.onOpenFolder : null,
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text(tr('打开文件夹')),
              ),
              OutlinedButton.icon(
                onPressed: idle ? widget.onAddFiles : null,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(tr('添加文件')),
              ),
              IconButton(
                tooltip: tr('重新读取列表里的文件（F5）'),
                onPressed: idle && (model.files.isNotEmpty || model.folder != null) ? model.refresh : null,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: tr('把所选文件从列表里移除（不会删除文件）'),
                onPressed: idle && model.selectedCount > 0 ? model.removeSelected : null,
                icon: const Icon(Icons.playlist_remove),
              ),
              divider,
              SizedBox(
                width: 250,
                child: TextField(
                  controller: _filter,
                  onChanged: model.setFilter,
                  decoration: InputDecoration(
                    hintText: tr('筛选：IMG_*.jpg; *001.jpg'),
                    prefixIcon: const Icon(Icons.filter_list, size: 18),
                    suffixIcon: ValueListenableBuilder(
                      valueListenable: _filter,
                      builder: (context, value, _) => value.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: tr('清除筛选'),
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                _filter.clear();
                                model.setFilter('');
                              },
                            ),
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: tr('打开文件夹时也列出子文件夹里的文件'),
                child: FilterChip(
                  label: Text(tr('含子文件夹')),
                  selected: settings.recursiveScan,
                  onSelected: idle ? (value) => _withRescan(() => model.updateSettings((it) => it.recursiveScan = value)) : null,
                ),
              ),
              Tooltip(
                message: tr('默认只列出照片、视频等媒体文件；\n打开后列出所有文件'),
                child: FilterChip(
                  label: Text(tr('所有文件类型')),
                  selected: settings.includeAllTypes,
                  onSelected: idle ? (value) => _withRescan(() => model.updateSettings((it) => it.includeAllTypes = value)) : null,
                ),
              ),
              divider,
              _viewButton(context, FileView.largeIcons, Icons.grid_view_outlined, tr('大图标')),
              _viewButton(context, FileView.smallIcons, Icons.view_module_outlined, tr('小图标')),
              _viewButton(context, FileView.details, Icons.view_headline, tr('详细信息')),
              divider,
              Tooltip(
                message: tr('全选（Ctrl+A）'),
                child: OutlinedButton(
                  onPressed: model.visible.isEmpty ? null : model.selectAll,
                  child: Text(tr('全选')),
                ),
              ),
              Tooltip(
                message: tr('反选（Ctrl+Ins）'),
                child: OutlinedButton(
                  onPressed: model.visible.isEmpty ? null : model.invertSelection,
                  child: Text(tr('反选')),
                ),
              ),
              Tooltip(
                message: tr('取消选择（Esc）'),
                child: IconButton(
                  onPressed: model.selectedCount == 0 ? null : model.selectNone,
                  icon: const Icon(Icons.deselect),
                ),
              ),
              divider,
              // A row of its own, so that the label travels with its control
              // when the line wraps.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: tr('保留备份：每次写入前留一份 <文件名>_original，可恢复。\n'
                        '直接覆盖：不留备份（相当于 -overwrite_original）。'),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(tr('写入方式')),
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: false, label: Text(tr('保留备份'))),
                      ButtonSegment(value: true, label: Text(tr('直接覆盖'))),
                    ],
                    selected: {settings.overwriteOriginal},
                    onSelectionChanged: (selection) => model.updateSettings((it) => it.overwriteOriginal = selection.first),
                  ),
                ],
              ),
              Tooltip(
                message: tr('写入后把文件的修改时间改回原值。\n'
                    '专门设置文件时间的操作不受它影响。'),
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => model.updateSettings((it) => it.preserveModifyTime = !it.preserveModifyTime),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: settings.preserveModifyTime,
                          onChanged: (value) => model.updateSettings((it) => it.preserveModifyTime = value ?? false),
                        ),
                        Text(tr('保留文件修改时间')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
