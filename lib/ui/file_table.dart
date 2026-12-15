import 'dart:async';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';
import '../core/model/file_entry.dart';
import '../i18n/i18n.dart';
import '../state/app_model.dart';
import 'app_theme.dart';
import 'common.dart';

/// The list of files: one row each, sorted and filtered, with the selection
/// of a file manager.
///
/// The rows are built only for the part of the list that is on screen, so a
/// folder with thousands of files stays fast.
class FileTable extends StatefulWidget {
  const FileTable({
    super.key,
    required this.model,
    this.onOpenFolder,
    this.onAddFiles,
    this.onActivate,
  });

  final AppModel model;

  /// The buttons of the empty list.
  final VoidCallback? onOpenFolder;
  final VoidCallback? onAddFiles;

  /// A file was double-clicked.
  final ValueChanged<FileEntry>? onActivate;

  @override
  State<FileTable> createState() => _FileTableState();
}

class _Column {
  const _Column(this.title, this.width, this.value, {this.sort, this.tooltip, this.detail});

  final String title;

  /// 0 for the columns that take the room that is left.
  final double width;
  final String? Function(FileEntry entry) value;
  final SortColumn? sort;
  final String? Function(FileEntry entry)? tooltip;

  /// Where the value comes from, for the tooltip of the header.
  final String? detail;
}

String? _date(DateTime? value) => value == null ? null : formatDisplayDate(value);

/// The cell a right-click landed on: without a dragged selection, "复制"
/// copies its whole text, so a name that is cut short by the column still
/// arrives complete.
class _Field {
  const _Field(this.text, this.pointer);

  final String? text;

  /// The pointer of the right-click that picked this cell: a right-click
  /// somewhere else carries another pointer, so it can be told apart.
  final int pointer;
}

// The columns that take the room that is left have the width 0.
List<_Column> _columns() => [
  _Column(tr('文件名'), 0, (entry) => entry.name, sort: SortColumn.name, tooltip: (entry) => entry.path),
  _Column(tr('文件夹'), 0, (entry) => folderLabel(entry.folder), sort: SortColumn.folder, tooltip: (entry) => entry.folder),
  _Column(
    tr('拍摄时间'),
    150,
    (entry) => _date(entry.dateOriginal),
    sort: SortColumn.shooting,
    detail: tr('EXIF 里的拍摄时间（DateTimeOriginal）'),
  ),
  _Column(
    tr('EXIF 创建时间'),
    150,
    (entry) => _date(entry.createDate),
    sort: SortColumn.exifCreated,
    detail: tr('EXIF 里的创建时间（CreateDate），由相机或软件写入'),
  ),
  _Column(
    tr('EXIF 修改时间'),
    150,
    (entry) => _date(entry.modifyDate),
    sort: SortColumn.exifModified,
    detail: tr('EXIF 里的修改时间（ModifyDate）'),
  ),
  _Column(
    tr('文件创建时间'),
    150,
    (entry) => _date(entry.fileCreateDate),
    sort: SortColumn.fileCreated,
    detail: tr('文件系统里的创建时间（FileCreateDate）'),
  ),
  _Column(
    tr('文件修改时间'),
    150,
    (entry) => _date(entry.fileModifyDate),
    sort: SortColumn.fileModified,
    detail: tr('文件系统里的修改时间（FileModifyDate）'),
  ),
  _Column(tr('尺寸'), 88, (entry) => entry.dimensions, sort: SortColumn.dimensions),
  _Column(tr('相机'), 130, (entry) => entry.model, sort: SortColumn.model),
  _Column(tr('大小'), 84, (entry) => entry.sizeLabel, sort: SortColumn.size),
  _Column(tr('备份'), 56, (entry) => entry.hasBackup ? tr('有') : null, sort: SortColumn.backup,
      tooltip: (entry) => entry.hasBackup ? tr('旁边有 <文件名>_original 备份，可以恢复') : null),
];

class _FileTableState extends State<FileTable> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  final _focus = FocusNode(debugLabel: 'file list');
  var _dragging = false;

  /// The last click, for telling a double-click from two single ones.
  DateTime? _lastClick;
  String? _lastClicked;

  /// The cell of the last right-click.
  _Field? _contextField;

  /// The text a drag has selected. Empty when nothing was dragged; a
  /// right-click then copies the whole cell under the mouse instead.
  String _selectedText = '';

  static const _rowHeight = 27.0;
  static const _headerHeight = 32.0;
  static const _checkWidth = 40.0;

  /// How far the left and right arrows move the columns.
  static const _sidewaysStep = 120.0;

  /// The room kept free at the left for the mark of the current file.
  static const _markWidth = 3.0;

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _extend => HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;

  /// Click: only the file the right-hand panels show changes; nothing is
  /// checked. The checks belong to the checkbox, to Ctrl+click (add or
  /// remove) and to Shift+click (everything from the last file clicked to
  /// this one). A second click on the same file in quick succession shows it
  /// in the preview.
  ///
  /// The double-click is recognised here rather than with `onDoubleTap`:
  /// that would hold every single click back until it is clear that no
  /// second one follows, which feels like the list is not responding.
  void _click(FileEntry entry) {
    _focus.requestFocus();
    final now = DateTime.now();
    final last = _lastClick;
    final twice = _lastClicked == entry.key && last != null && now.difference(last) < const Duration(milliseconds: 450);
    _lastClick = twice ? null : now;
    _lastClicked = twice ? null : entry.key;
    if (twice) {
      widget.onActivate?.call(entry);
    } else if (HardwareKeyboard.instance.isShiftPressed) {
      widget.model.selectRange(entry, add: _extend);
    } else if (_extend) {
      widget.model.toggle(entry, extend: true);
    } else {
      widget.model.show(entry);
    }
  }

  /// Up and down move the mark through the list, one file at a time, and
  /// keep it on screen. Left and right move the columns sideways: the list
  /// has more columns than fit in the window.
  void _moveCurrent(int delta) {
    final visible = widget.model.visible;
    if (visible.isEmpty) return;
    final index = visible.indexWhere((entry) => entry.key == widget.model.current?.key);
    final next = (index < 0 ? 0 : index + delta).clamp(0, visible.length - 1);
    widget.model.show(visible[next]);
    _reveal(next);
  }

  void _reveal(int index) {
    if (!_vertical.hasClients) return;
    final position = _vertical.position;
    final top = index * _rowHeight;
    final bottom = top + _rowHeight;
    final viewTop = position.pixels;
    final viewBottom = viewTop + position.viewportDimension;
    if (top < viewTop) {
      _vertical.jumpTo(math.max(position.minScrollExtent, top));
    } else if (bottom > viewBottom) {
      _vertical.jumpTo(math.min(position.maxScrollExtent, bottom - position.viewportDimension));
    }
  }

  /// Home and End put the mark on the first or last file, and show the top
  /// or the bottom of the list.
  void _moveCurrentTo(bool end) {
    final visible = widget.model.visible;
    if (visible.isEmpty) return;
    widget.model.show(visible[end ? visible.length - 1 : 0]);
    if (_vertical.hasClients) {
      final position = _vertical.position;
      _vertical.jumpTo(end ? position.maxScrollExtent : position.minScrollExtent);
    }
  }

  /// Enter, and the space bar, toggle the current file: the one the
  /// arrows moved to. It is checked when unchecked, unchecked when
  /// checked; the other files keep their state.
  void _enterCurrent() {
    final current = widget.model.current;
    if (current != null) {
      widget.model.toggle(current, extend: true);
    }
  }

  void _scrollSideways(double delta) {
    if (!_horizontal.hasClients) return;
    final position = _horizontal.position;
    _horizontal.jumpTo(
      (position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  /// Widths of the two flexible columns, and of the whole table.
  (double, double, double) _layout(double available) {
    final fixed = _markWidth +
        _checkWidth +
        _columns().fold<double>(0, (sum, column) => sum + column.width);
    final left = math.max(0.0, available - fixed);
    final folder = math.max(130.0, left * 0.36);
    final name = math.max(240.0, left - folder);
    return (name, folder, math.max(available, fixed + name + folder));
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyA, control: true): model.selectAll,
        const SingleActivator(LogicalKeyboardKey.escape): model.selectNone,
        const SingleActivator(LogicalKeyboardKey.insert, control: true): model.invertSelection,
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _moveCurrent(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _moveCurrent(1),
        const SingleActivator(LogicalKeyboardKey.home): () => _moveCurrentTo(false),
        const SingleActivator(LogicalKeyboardKey.end): () => _moveCurrentTo(true),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _scrollSideways(-_sidewaysStep),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _scrollSideways(_sidewaysStep),
        const SingleActivator(LogicalKeyboardKey.enter): _enterCurrent,
        const SingleActivator(LogicalKeyboardKey.space): _enterCurrent,
      },
      child: Listener(
        // A right-click that misses every cell must forget the cell of an
        // earlier one. The cell of this click has already written itself down
        // here, as it lies deeper in the tree.
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if ((event.buttons & kSecondaryMouseButton) != 0 && _contextField?.pointer != event.pointer) {
            _contextField = null;
          }
        },
        child: SelectionArea(
          // Dragging over the list selects its text, and the right-click menu
          // copies what was selected, or the cell under the mouse.
          onSelectionChanged: (content) => _selectedText = content?.plainText ?? '',
          contextMenuBuilder: _contextMenu,
          child: Focus(
            focusNode: _focus,
            autofocus: true,
            child: ListenableBuilder(
              listenable: model,
              builder: (context, _) => _dropZone(context, model.files.isEmpty ? _empty(context) : _table(context)),
            ),
          ),
        ),
      ),
    );
  }

  /// The menu of a right-click in the list: "复制" takes the dragged
  /// selection when there is one, and the whole text of the cell under the
  /// mouse otherwise.
  Widget _contextMenu(BuildContext context, SelectableRegionState state) {
    final dragged = _selectedText;
    final text = dragged.isNotEmpty ? dragged : (_contextField?.text ?? '');
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        ContextMenuButtonItem(
          label: tr('复制'),
          onPressed: text.isEmpty
              ? null
              : () {
                  unawaited(Clipboard.setData(ClipboardData(text: text)));
                  state.hideToolbar();
                  showCopied(this.context);
                },
        ),
        if (dragged.isNotEmpty)
          ContextMenuButtonItem(
            label: tr('全选文本'),
            onPressed: () => state.selectAll(),
          ),
      ],
    );
  }

  Widget _dropZone(BuildContext context, Widget child) {
    final scheme = Theme.of(context).colorScheme;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        widget.model.addPaths([for (final file in details.files) file.path]);
      },
      child: Stack(
        children: [
          child,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.3),
                    border: Border.all(color: scheme.primary, width: 2),
                  ),
                  child: Center(
                    child: Text(
                      tr('松开，把它们加到列表里'),
                      style: Theme.of(context).textTheme.titleMedium?.apply(color: scheme.onPrimaryContainer),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.photo_library_outlined, size: 64, color: theme.colorScheme.outline),
          const SizedBox(height: 12),
          Text(tr('列表是空的'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            tr('打开一个文件夹、添加文件，或者把它们拖到这里。\n之后可以筛选、多选，再对选中的文件批量操作。'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.apply(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: widget.onOpenFolder,
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text(tr('打开文件夹')),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: widget.onAddFiles,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(tr('添加文件')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _table(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final (nameWidth, folderWidth, total) = _layout(constraints.maxWidth);
          final columns = _columns();
          return Scrollbar(
            controller: _vertical,
            thumbVisibility: true,
            child: Scrollbar(
              controller: _horizontal,
              thumbVisibility: true,
              notificationPredicate: (notification) => notification.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: total,
                  child: Column(
                    children: [
                      _header(context, nameWidth, folderWidth, columns),
                      Expanded(
                        child: ListView.builder(
                          controller: _vertical,
                          itemCount: widget.model.visible.length,
                          itemExtent: _rowHeight,
                          itemBuilder: (context, index) => _row(
                            context,
                            widget.model.visible[index],
                            index,
                            nameWidth,
                            folderWidth,
                            columns,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );

  Widget _header(BuildContext context, double nameWidth, double folderWidth, List<_Column> columns) {
    final theme = Theme.of(context);
    final model = widget.model;
    final selected = model.selectedCount;
    return Container(
      height: _headerHeight,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.colorScheme.outline)),
      ),
      child: Row(
        children: [
          // In line with the mark column of the rows.
          const SizedBox(width: _markWidth),
          SizedBox(
            width: _checkWidth,
            child: Theme(
              data: theme.copyWith(visualDensity: VisualDensity.compact),
              child: Tooltip(
                message: tr('全选 / 取消全选'),
                child: Checkbox(
                  tristate: true,
                  value: selected == 0 ? false : selected >= model.visible.length ? true : null,
                  onChanged: (_) => selected == 0 ? model.selectAll() : model.selectNone(),
                ),
              ),
            ),
          ),
          for (final column in columns) _headerCell(context, column, column.width == 0 ? (column.sort == SortColumn.name ? nameWidth : folderWidth) : column.width),
        ],
      ),
    );
  }

  Widget _headerCell(BuildContext context, _Column column, double width) {
    final theme = Theme.of(context);
    final sort = column.sort;
    final active = sort != null && sort == widget.model.sortColumn;
    final detail = column.detail;
    final message = sort == null
        ? (detail ?? column.title)
        : detail == null
            ? tr('按{column}排序', {'column': column.title})
            : '$detail\n${tr('按{column}排序', {'column': column.title})}';
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: sort == null ? null : () => widget.model.sortBy(sort),
        child: Tooltip(
          message: message,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    column.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.apply(
                      color: active ? theme.colorScheme.primary : null,
                    ),
                  ),
                ),
                if (active)
                  Icon(
                    widget.model.descending ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, FileEntry entry, int index, double nameWidth, double folderWidth, List<_Column> columns) {
    final model = widget.model;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = model.isSelected(entry);
    final current = model.current?.key == entry.key;
    final warning = entry.warning;
    return InkWell(
      onTap: () => _click(entry),
      child: Container(
        height: _rowHeight,
        decoration: BoxDecoration(
          // The current file keeps a colour of its own as well: the arrows
          // move it without checking anything, and it must be easy to follow.
          color: selected
              ? scheme.secondaryContainer
              : current
                  ? scheme.primaryContainer.withValues(alpha: 0.55)
                  : null,
          // Only at the bottom: a border on another side would move the
          // cells of this row out of line with the other rows.
          border: Border(bottom: BorderSide(color: scheme.outlineVariant, width: 0.5)),
        ),
        foregroundDecoration: current ? BoxDecoration(border: Border.all(color: scheme.primary, width: 1)) : null,
        child: Row(
          children: [
            // The mark of the file the right-hand panels show.
            SizedBox(
              width: _markWidth,
              child: ColoredBox(color: current ? scheme.primary : const Color(0x00000000)),
            ),
            SizedBox(
              width: _checkWidth,
              child: Theme(
                data: theme.copyWith(visualDensity: const VisualDensity(horizontal: -4, vertical: -4)),
                child: Checkbox(
                  value: selected,
                  onChanged: (_) {
                    model.toggle(entry, extend: true);
                    model.show(entry);
                  },
                ),
              ),
            ),
            for (final column in columns)
              _cell(
                context,
                entry,
                column,
                column.width == 0 ? (column.sort == SortColumn.name ? nameWidth : folderWidth) : column.width,
                emphasized: selected && column.sort == SortColumn.name,
                warning: column.sort == SortColumn.name ? warning : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    FileEntry entry,
    _Column column,
    double width, {
    required bool emphasized,
    String? warning,
  }) {
    final theme = Theme.of(context);
    final value = column.value(entry);
    final tooltip = column.tooltip?.call(entry);
    final text = value == null
        ? Text('—', style: TextStyle(color: theme.disabledColor))
        : Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFeatures: tabularFigures,
              fontWeight: emphasized ? FontWeight.w600 : null,
            ),
          );
    final cell = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          if (warning != null)
            Tooltip(
              message: warning,
              child: Padding(
                padding: const EdgeInsets.only(right: 5),
                child: Icon(Icons.warning_amber_rounded, size: 15, color: theme.colorScheme.error),
              ),
            ),
          Expanded(child: text),
        ],
      ),
    );
    final content = tooltip == null ? cell : Tooltip(message: tooltip, waitDuration: const Duration(seconds: 1), child: cell);
    return Listener(
      // Remembers this cell for the right-click menu, which is built once the
      // button is released.
      onPointerDown: (event) {
        if ((event.buttons & kSecondaryMouseButton) != 0) {
          _contextField = _Field(value, event.pointer);
        }
      },
      child: SizedBox(width: width, child: content),
    );
  }
}
