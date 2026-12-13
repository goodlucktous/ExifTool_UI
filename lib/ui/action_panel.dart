import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../state/app_model.dart';
import 'actions/date_section.dart';
import 'actions/export_section.dart';
import 'actions/media_section.dart';
import 'actions/rename_section.dart';
import 'actions/strip_copy_section.dart';
import 'actions/tags_section.dart';

/// The operations, one page each: everything acts on the selected files.
class ActionPanel extends StatefulWidget {
  const ActionPanel({super.key, required this.model});

  final AppModel model;

  @override
  State<ActionPanel> createState() => _ActionPanelState();
}

class _ActionPanelState extends State<ActionPanel> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    // The page in front follows the tab bar, so every change of it has to
    // build the panel again.
    _tabs = TabController(length: 6, vsync: this)..addListener(_refresh);
    // An IndexedStack again: what was typed into a form is still there
    // after looking at another page.
    _pages = [
      DateSection(model: widget.model),
      RenameSection(model: widget.model),
      TagsSection(model: widget.model),
      StripCopySection(model: widget.model),
      ExportSection(model: widget.model),
      MediaSection(model: widget.model),
    ];
  }

  @override
  void dispose() {
    _tabs.removeListener(_refresh);
    _tabs.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        _SelectionLine(model: widget.model),
        Material(
          color: theme.colorScheme.surface,
          child: Align(
            alignment: Alignment.centerLeft,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: theme.colorScheme.primary,
              unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
              indicatorColor: theme.colorScheme.primary,
              dividerColor: theme.colorScheme.outlineVariant,
              overlayColor: WidgetStatePropertyAll(theme.colorScheme.onSurface.withValues(alpha: 0.06)),
              // Short, so that all six fit into a panel as narrow as it gets:
              // a tab cut off at the edge cannot be reached with the mouse.
              labelPadding: const EdgeInsets.symmetric(horizontal: 10),
              tabs: [
                Tab(text: tr('日期'), height: 34),
                Tab(text: tr('重命名'), height: 34),
                Tab(text: tr('标签'), height: 34),
                Tab(text: tr('清除/复制'), height: 34),
                Tab(text: tr('导出'), height: 34),
                Tab(text: tr('位置/缩略图'), height: 34),
              ],
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(index: _tabs.index, children: _pages),
        ),
      ],
    );
  }
}

/// Says how many files the operations would act on.
class _SelectionLine extends StatelessWidget {
  const _SelectionLine({required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final count = model.selectedCount;
          final hidden = model.hiddenSelectedCount;
          final style = theme.textTheme.bodySmall;
          return Container(
            width: double.infinity,
            color: count == 0 ? scheme.errorContainer : scheme.surface,
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(
              children: [
                Icon(
                  count == 0 ? Icons.info_outline : Icons.check_circle_outline,
                  size: 16,
                  color: count == 0 ? scheme.onErrorContainer : scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    count == 0
                        ? tr('还没有选中文件。先在左边列表里选择，这里的操作只作用于选中的文件。')
                        : tr('下面的操作作用于已选的 {n} 个文件{hidden}', {
                            'n': count,
                            'hidden': hidden > 0
                                ? tr('（另有 {n} 个已选文件被筛选隐藏，不参与）', {'n': hidden})
                                : '',
                          }),
                    style: style?.apply(color: count == 0 ? scheme.onErrorContainer : scheme.onSurfaceVariant),
                  ),
                ),
                if (count == 0 && model.visible.isNotEmpty)
                  TextButton(
                    onPressed: model.visible.length > 60 ? () => _confirmAll(context, model.visible.length) : model.selectAll,
                    child: Text(tr('全选')),
                  ),
              ],
            ),
          );
        },
      );

  /// Selecting a great many files at once gets a second look.
  Future<void> _confirmAll(BuildContext context, int amount) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('选中全部 {n} 个文件？', {'n': amount})),
        content: Text(tr('接下来的操作会作用于每一个文件。写入前仍会显示变更预览，可以再检查一遍。')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('取消'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(tr('全选'))),
        ],
      ),
    );
    if (ok == true) model.selectAll();
  }
}
