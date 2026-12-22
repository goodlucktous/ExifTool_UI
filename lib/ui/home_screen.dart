import 'package:flutter/services.dart';
import 'dart:io' show exit;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../i18n/i18n.dart';
import '../state/app_model.dart';
import 'dialogs.dart';
import 'file_table.dart';
import 'log_panel.dart';
import 'pickers.dart';
import 'run_flow.dart';
import 'settings_dialog.dart';
import 'side_panel.dart';
import 'status_bar.dart';
import 'toolbar.dart';

/// The whole window: menu, toolbar, the list on the left, the panels on the
/// right, the log at the bottom and the status line.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.model});

  final AppModel model;

  /// The window a panel is shown in, for opening the log after an operation.
  static HomeScreenState? of(BuildContext context) =>
      context.findAncestorStateOfType<HomeScreenState>();

  @override
  HomeScreenState createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  /// The share of the width that the file list gets.
  double _listShare = 0.58;

  /// Which of the right-hand panels is in front.
  final _tab = ValueNotifier(0);

  /// Whether the log at the bottom is opened.
  final _logOpen = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    widget.model.addListener(_showNotices);
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model) {
      oldWidget.model.removeListener(_showNotices);
      widget.model.addListener(_showNotices);
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_showNotices);
    _tab.dispose();
    _logOpen.dispose();
    super.dispose();
  }

  AppModel get _model => widget.model;

  void _showNotices() {
    for (final text in _model.takeNotices()) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), width: 560));
    }
  }

  void showLog() => _setLog(true);

  /// The menu shows whether the log is open, so the window is redrawn.
  void _setLog(bool value) => setState(() => _logOpen.value = value);

  void _showTab(int index) => setState(() => _tab.value = index);

  Future<void> _openFolder([String? folder]) async {
    folder ??= await pickFolder();
    if (folder == null || !mounted) return;
    await _model.openFolder(folder);
  }

  Future<void> _addFiles() async {
    final paths = await pickFiles();
    if (paths.isNotEmpty && mounted) await _model.addPaths(paths);
  }

  Future<void> _undoRename() => undoRename(context, _model);

  @override
  Widget build(BuildContext context) {
    final model = _model;
    // A log that takes a small window's whole height leaves nothing to
    // work on, so it takes a share of the height instead of a fixed amount.
    final logHeight = (MediaQuery.sizeOf(context).height * 0.27).clamp(120.0, 230.0);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openFolder,
        const SingleActivator(LogicalKeyboardKey.f5): model.files.isEmpty || model.busy ? () {} : model.refresh,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): () => _setLog(!_logOpen.value),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () => showSettingsDialog(context, model),
      },
      child: Scaffold(
        body: Column(
          children: [
            _menu(context, model),
            ToolBar(model: model, onOpenFolder: _openFolder, onAddFiles: _addFiles),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: FileTable(
                      model: model,
                      onOpenFolder: _openFolder,
                      onAddFiles: _addFiles,
                      onActivate: (_) => _showTab(0),
                    ),
                  ),
                  _splitter(context),
                  SizedBox(
                    width: _sidePanelWidth(context),
                    child: SidePanel(model: model, tab: _tab),
                  ),
                ],
              ),
            ),
            LogPanel(model: model, open: _logOpen, height: logHeight),
            StatusBar(model: model, onSettings: () => showSettingsDialog(context, model)),
          ],
        ),
      ),
    );
  }

  /// The room on the right: what is left of the window, but never so narrow
  /// that the forms stop fitting.
  double _sidePanelWidth(BuildContext context) {
    final total = MediaQuery.sizeOf(context).width;
    return (total - total * _listShare).clamp(400.0, total * 0.75);
  }

  Widget _splitter(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => setState(() {
          _listShare = (_listShare + details.delta.dx / MediaQuery.sizeOf(context).width).clamp(0.2, 0.8);
        }),
        child: SizedBox(
          width: 7,
          child: Center(child: VerticalDivider(width: 1, color: scheme.outlineVariant)),
        ),
      ),
    );
  }

  Widget _menuLabel(String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      );

  Widget _menu(BuildContext context, AppModel model) {
    final theme = Theme.of(context);
    final idle = !model.busy;
    final hasFiles = model.files.isNotEmpty;
    final hasSelection = model.selectedCount > 0;
    final opened = model.folder;

    Widget item(String label, VoidCallback? onPressed, {String? hint, bool checked = false}) => MenuItemButton(
          onPressed: onPressed,
          leadingIcon: SizedBox(
            width: 17,
            child: checked ? const Icon(Icons.check, size: 17) : null,
          ),
          child: SizedBox(
            width: 268,
            child: Row(
              children: [
                Expanded(child: Text(label, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium)),
                if (hint != null)
                  Text(hint, style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        );
    Widget submenu(String label, List<Widget> children) => SubmenuButton(
          menuChildren: children,
          child: SizedBox(
            width: 285,
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
        );
    const divider = Divider(height: 9);

    return Material(
      color: theme.colorScheme.surface,
      child: Align(
        alignment: Alignment.centerLeft,
        child: MenuBar(
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(theme.colorScheme.surface),
            elevation: const WidgetStatePropertyAll(0),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
          ),
          children: [
            SubmenuButton(
              menuChildren: [
                item(tr('打开文件夹…'), idle ? () => _openFolder() : null, hint: 'Ctrl+O'),
                item(tr('添加文件…'), idle ? _addFiles : null),
                if (model.settings.recentFolders.isNotEmpty)
                  submenu(tr('最近打开'), [
                    for (final folder in model.settings.recentFolders)
                      item(
                        folder,
                        idle ? () => _openFolder(folder) : null,
                        checked: opened != null && p.equals(folder, opened),
                      ),
                  ]),
                divider,
                item(tr('重新读取列表'), idle && (hasFiles || opened != null) ? model.refresh : null, hint: 'F5'),
                item(tr('把所选文件移出列表'), idle && hasSelection ? model.removeSelected : null),
                divider,
                item(tr('退出'), () => exit(0)),
              ],
              child: _menuLabel(tr('文件')),
            ),
            SubmenuButton(
              menuChildren: [
                item(tr('全选'), hasFiles ? model.selectAll : null, hint: 'Ctrl+A'),
                item(tr('取消选择'), hasSelection ? model.selectNone : null, hint: 'Esc'),
                item(tr('反选'), hasFiles ? model.invertSelection : null, hint: 'Ctrl+Ins'),
              ],
              child: _menuLabel(tr('选择')),
            ),
            SubmenuButton(
              menuChildren: [
                item(tr('预览'), () => _showTab(0), checked: _tab.value == 0),
                item(tr('元数据'), () => _showTab(1), checked: _tab.value == 1),
                item(tr('操作'), () => _showTab(2), checked: _tab.value == 2),
                divider,
                item(tr('日志面板'), () => _setLog(!_logOpen.value), checked: _logOpen.value, hint: 'Ctrl+L'),
                divider,
                submenu(tr('主题'), [
                  for (final (mode, label) in [
                    ('system', tr('跟随系统')),
                    ('light', tr('浅色')),
                    ('dark', tr('深色')),
                  ])
                    item(
                      label,
                      () => model.updateSettings((settings) => settings.themeMode = mode),
                      checked: model.settings.themeMode == mode,
                    ),
                ]),
              ],
              child: _menuLabel(tr('视图')),
            ),
            SubmenuButton(
              menuChildren: [
                item(
                  model.canUndoRename
                      ? tr('撤销上次重命名（{n} 个文件）', {'n': model.undoFileCount})
                      : tr('撤销上次重命名'),
                  model.canUndoRename && idle ? _undoRename : null,
                ),
                divider,
                item(tr('设置…'), () => showSettingsDialog(context, model), hint: 'Ctrl+,'),
              ],
              child: _menuLabel(tr('工具')),
            ),
            SubmenuButton(
              menuChildren: [
                item(tr('怎么用…'), () => showHelp(context)),
                item(tr('关于…'), () => showAboutDialogFor(context, exiftool: model.exiftoolDescription)),
              ],
              child: _menuLabel(tr('帮助')),
            ),
          ],
        ),
      ),
    );
  }
}
