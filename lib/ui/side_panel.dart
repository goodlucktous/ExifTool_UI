import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../state/app_model.dart';
import 'action_panel.dart';
import 'metadata_panel.dart';
import 'preview_panel.dart';

/// The right-hand side: the selected file, its metadata, and the operations.
///
/// The pages stay alive while another one is in front (an [IndexedStack],
/// not a tab view), so that a half-filled form is still there after looking
/// at the preview.
class SidePanel extends StatefulWidget {
  const SidePanel({super.key, required this.model, required this.tab});

  final AppModel model;

  /// Which page is in front; the window can set it too.
  final ValueNotifier<int> tab;

  @override
  State<SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends State<SidePanel> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    // The page in front follows the tab bar; the bar only moves the
    // controller, so every change of it builds the panel again.
    _tabs = TabController(length: 3, vsync: this)..addListener(_refresh);
    widget.tab.addListener(_follow);
    _pages = [
      PreviewPanel(model: widget.model),
      MetadataPanel(model: widget.model),
      ActionPanel(model: widget.model),
    ];
  }

  @override
  void didUpdateWidget(SidePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      oldWidget.tab.removeListener(_follow);
      widget.tab.addListener(_follow);
    }
  }

  @override
  void dispose() {
    widget.tab.removeListener(_follow);
    _tabs.removeListener(_refresh);
    _tabs.dispose();
    super.dispose();
  }

  void _follow() {
    if (_tabs.index != widget.tab.value) _tabs.animateTo(widget.tab.value);
  }

  void _refresh() {
    if (widget.tab.value != _tabs.index) widget.tab.value = _tabs.index;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Material(
          color: theme.colorScheme.surface,
          child: TabBar(
            controller: _tabs,
            labelColor: theme.colorScheme.primary,
            unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
            indicatorColor: theme.colorScheme.primary,
            dividerColor: theme.colorScheme.outlineVariant,
            overlayColor: WidgetStatePropertyAll(theme.colorScheme.onSurface.withValues(alpha: 0.06)),
            tabs: [
              Tab(height: 36, child: Text(tr('预览'), style: const TextStyle(fontWeight: FontWeight.bold))),
              Tab(height: 36, child: Text(tr('元数据'), style: const TextStyle(fontWeight: FontWeight.bold))),
              Tab(height: 36, child: Text(tr('操作'), style: const TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
        ),
        Expanded(
          child: IndexedStack(index: _tabs.index, children: _pages),
        ),
      ],
    );
  }
}
