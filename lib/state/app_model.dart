import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/errors.dart';
import '../core/exiftool.dart';
import '../core/exiftool_locator.dart';
import '../core/file_service.dart';
import '../core/model/file_entry.dart';
import '../core/model/log_entry.dart';
import '../core/natural_order.dart';
import '../core/paths.dart';
import '../core/scanning.dart';
import '../core/settings_store.dart';
import '../core/wildcards.dart';
import '../i18n/i18n.dart';
import '../ops/plan.dart';
import '../ops/rename_op.dart';
import '../ops/runner.dart';
import '../ops/write_options.dart';

/// The columns of the file table, and how each one orders the list.
enum SortColumn {
  name,
  folder,
  shooting,
  exifCreated,
  exifModified,
  fileCreated,
  fileModified,
  dimensions,
  model,
  size,
  backup;

  String get label => switch (this) {
        SortColumn.name => tr('文件名'),
        SortColumn.folder => tr('文件夹'),
        SortColumn.shooting => tr('拍摄时间'),
        SortColumn.exifCreated => tr('EXIF 创建时间'),
        SortColumn.exifModified => tr('EXIF 修改时间'),
        SortColumn.fileCreated => tr('文件创建时间'),
        SortColumn.fileModified => tr('文件修改时间'),
        SortColumn.dimensions => tr('尺寸'),
        SortColumn.model => tr('相机'),
        SortColumn.size => tr('大小'),
        SortColumn.backup => tr('备份'),
      };

  /// Orders two files by this column. Files without a value come last,
  /// whichever way the list is sorted; ties go by file name.
  int compare(FileEntry a, FileEntry b, {required bool descending}) {
    switch (this) {
      case name:
        return _ordered(compareFileNames(a.name, b.name), descending);
      case folder:
        final folder = compareNamesNatural(a.folder, b.folder);
        return _ordered(
          folder != 0 ? folder : compareFileNames(a.name, b.name),
          descending,
        );
      case shooting:
        // Only the real shooting date: the table shows nothing in this
        // column when a file has none, so it must not be sorted by another.
        return _by(a.dateOriginal, b.dateOriginal, descending, a, b);
      case exifCreated:
        return _by(a.createDate, b.createDate, descending, a, b);
      case exifModified:
        return _by(a.modifyDate, b.modifyDate, descending, a, b);
      case fileCreated:
        return _by(a.fileCreateDate, b.fileCreateDate, descending, a, b);
      case fileModified:
        return _by(a.fileModifyDate, b.fileModifyDate, descending, a, b);
      case dimensions:
        return _by(_pixels(a), _pixels(b), descending, a, b);
      case model:
        return _by(a.model?.toLowerCase(), b.model?.toLowerCase(), descending, a, b);
      case size:
        return _by(a.size, b.size, descending, a, b);
      case backup:
        return _by(a.hasBackup ? 1 : 0, b.hasBackup ? 1 : 0, descending, a, b);
    }
  }

  static int _ordered(int order, bool descending) => descending ? -order : order;

  static int? _pixels(FileEntry entry) =>
      entry.width != null && entry.height != null ? entry.width! * entry.height! : null;
}

int _by<T extends Comparable<T>>(
  T? left,
  T? right,
  bool descending,
  FileEntry a,
  FileEntry b,
) {
  if (left == null || right == null) {
    if (left == null && right == null) return compareFileNames(a.name, b.name);
    return left == null ? 1 : -1;
  }
  final order = left.compareTo(right);
  if (order != 0) return descending ? -order : order;
  return compareFileNames(a.name, b.name);
}

/// What the window shows and what has been done to the files.
///
/// Everything the table and the panels do goes through here: loading files,
/// the selection, the sort order and the filter, and running operations.
/// Nothing in here knows about widgets, so it is tested without any.
class AppModel extends ChangeNotifier {
  AppModel({
    Settings? settings,
    SettingsStore? store,
    ExifToolLocator? locator,
    List<String>? searchRoots,
  }) : settings = settings ?? Settings(),
       _store = store ?? SettingsStore(),
       _locator = locator ?? ExifToolLocator(),
       _searchRoots = searchRoots ?? defaultSearchRoots();

  /// Where a copy of ExifTool that ships with the app is looked for: next to
  /// the program, and in the working folder, which is where `flutter run`
  /// starts the app.
  static List<String> defaultSearchRoots() => [
        p.dirname(Platform.resolvedExecutable),
        Directory.current.path,
      ];

  final SettingsStore _store;
  final ExifToolLocator _locator;
  final List<String> _searchRoots;

  Settings settings;
  ExifTool? exiftool;
  FileService? service;
  OperationRunner? runner;

  /// Why there is no ExifTool, when there is none.
  String? exiftoolProblem;

  final List<FileEntry> _files = [];

  /// Files the user took out of the list. [refresh] must not add them again.
  final Set<String> _removedKeys = {};

  /// Every file that was opened, in the order it was added. The table shows
  /// [visible], which is this list sorted and filtered.
  List<FileEntry> get files => _files;
  List<FileEntry> _visible = const [];
  List<FileEntry> get visible => _visible;

  /// The folder that was opened last, if any.
  String? folder;

  final Set<String> _selectedKeys = {};
  Set<String> _rangeKeys = {};
  String? _anchorKey;
  String? _currentKey;

  SortColumn sortColumn = SortColumn.name;
  bool descending = false;
  bool _manualOrder = false;
  String filterText = '';
  NameFilter _filter = NameFilter.empty();

  /// Whether the list is shown in the order the user dragged it into.
  bool get manualOrder => _manualOrder;

  bool busy = false;
  String? busyLabel;

  /// What ExifTool was asked to do, oldest first.
  final List<LogEntry> log = [];

  /// Finished renames, oldest first. Each is old path → new path.
  final List<Map<String, String>> _renames = [];

  final List<String> _notices = [];
  Directory? _tempDirectory;

  /// Loads the settings and looks for ExifTool.
  ///
  /// [systemLocale] stands in for the platform's own language, which the
  /// tests pin so that they always see the same words.
  Future<void> load({String? systemLocale}) async {
    settings = await _store.load();
    applyLanguage(AppLanguage.fromCode(settings.languageMode), systemLocale: systemLocale);
    await locateExifTool();
  }

  /// Looks for ExifTool again, e.g. after the path in the settings changed.
  Future<void> locateExifTool() async {
    final previous = exiftool;
    exiftool = null;
    service = null;
    runner = null;
    exiftoolProblem = null;
    final configured = settings.exiftoolPath;
    final location = await _locator.locate(
      configuredPath: configured,
      searchRoots: _searchRoots,
    );
    await previous?.dispose();
    if (location == null) {
      exiftoolProblem = configured == null
          ? tr('没有找到 ExifTool。可以把 exiftool.exe 和 exiftool_files 文件夹放到程序旁边，'
              '或在“设置”里指定 exiftool.exe 的位置。')
          : tr('设置里指定的 ExifTool 无法运行：{path}', {'path': configured});
    } else {
      final tool = ExifTool(location);
      exiftool = tool;
      service = FileService(tool);
      runner = OperationRunner(tool, service!);
    }
    notifyListeners();
  }

  /// Where ExifTool was found, for the status bar.
  String? get exiftoolDescription {
    final tool = exiftool;
    return tool == null
        ? null
        : tr('{where}（版本 {version}）', {'where': tool.location.description, 'version': tool.version});
  }

  /// The options every write gets: whether a backup is kept, and whether the
  /// modification time is restored afterwards. An operation that sets the
  /// file times on purpose must not have them restored.
  WriteOptions writeOptions({bool touchesFileTimes = false}) => WriteOptions(
        backupMode: settings.overwriteOriginal ? BackupMode.overwrite : BackupMode.keep,
        preserveModifyTime: settings.preserveModifyTime && !touchesFileTimes,
      );

  /// Changes settings, saves them and tells the window.
  void updateSettings(void Function(Settings settings) change) {
    final previousLanguage = settings.languageMode;
    change(settings);
    notifyListeners();
    unawaited(_store.save(settings));
    if (settings.languageMode != previousLanguage) {
      applyLanguage(AppLanguage.fromCode(settings.languageMode));
      // The place ExifTool was found in is a sentence in the language that
      // was in effect: look for it again so the status bar speaks the new one.
      unawaited(locateExifTool());
    }
  }

  /// A folder for helper files, removed again when the app closes.
  Future<Directory> tempDirectory() async =>
      _tempDirectory ??= await Directory.systemTemp.createTemp('exiftool_ui_values_');

  // ---- loading files -------------------------------------------------------

  /// Replaces the list with the media files of [folder].
  Future<void> openFolder(
    String folder, {
    bool? recursive,
    bool? allTypes,
  }) async {
    final entries = await _guarded(tr('读取 {name}', {'name': p.basename(folder)}), () async {
      final options = ScanOptions(
        recursive: recursive ?? settings.recursiveScan,
        allTypes: allTypes ?? settings.includeAllTypes,
      );
      return service!.load(await scanFolder(folder, options));
    });
    if (entries == null) return;
    _files
      ..clear()
      ..addAll(entries);
    _manualOrder = false;
    _removedKeys.clear();
    _selectedKeys.clear();
    _rangeKeys = {};
    _anchorKey = null;
    _currentKey = null;
    this.folder = folder;
    settings.rememberFolder(folder);
    unawaited(_store.save(settings));
    _recomputeVisible();
    _currentKey = _visible.firstOrNull?.key;
    notifyListeners();
  }

  /// Adds files, or every media file in folders, to the list. Files that
  /// are already in it are left as they are.
  Future<void> addPaths(Iterable<String> paths) async {
    final entries = await _guarded(tr('读取文件'), () async {
      final options = ScanOptions(recursive: settings.recursiveScan, allTypes: settings.includeAllTypes);
      final wanted = <String>[];
      for (final path in paths) {
        if (FileSystemEntity.isDirectorySync(path)) {
          wanted.addAll(await scanFolder(path, options));
        } else if (FileSystemEntity.isFileSync(path)) {
          wanted.add(path);
        }
      }
      _removedKeys.removeAll([for (final path in wanted) pathKey(path)]);
      final known = {for (final file in _files) file.key};
      return service!.load([for (final path in wanted) if (known.add(pathKey(path))) path]);
    });
    if (entries == null || entries.isEmpty) return;
    _files.addAll(entries);
    _recomputeVisible();
    notifyListeners();
  }

  /// Reads the table columns of every file in the list again, e.g. after
  /// another program changed the files. Files that no longer exist leave
  /// the list; files that appeared in the opened folder join it.
  Future<void> refresh() async {
    final done = await _guarded(tr('刷新'), () async {
      final opened = folder;
      if (opened != null && Directory(opened).existsSync()) {
        final options = ScanOptions(recursive: settings.recursiveScan, allTypes: settings.includeAllTypes);
        final known = {for (final entry in _files) entry.key, ..._removedKeys};
        final added = [
          for (final path in await scanFolder(opened, options))
            if (known.add(pathKey(path))) path,
        ];
        _files.removeWhere((entry) => !File(entry.path).existsSync());
        if (added.isNotEmpty) _files.addAll(await service!.load(added));
      } else {
        _files.removeWhere((entry) => !File(entry.path).existsSync());
      }
      final living = {for (final entry in _files) entry.key};
      _selectedKeys.removeWhere((key) => !living.contains(key));
      await service!.refresh(_files);
      return true;
    });
    if (done != true) return;
    _recomputeVisible();
    notifyListeners();
  }

  /// Takes the selected files out of the list. The files themselves stay.
  void removeSelected() {
    final removed = {for (final entry in selectedEntries) entry.key};
    _removedKeys.addAll(removed);
    _files.removeWhere((entry) => removed.contains(entry.key));
    _selectedKeys.removeAll(removed);
    if (removed.contains(_currentKey)) _currentKey = _visible.where((entry) => !removed.contains(entry.key)).firstOrNull?.key;
    _recomputeVisible();
    notifyListeners();
  }

  /// Reads the columns of one file again, e.g. after its metadata changed
  /// outside an operation.
  Future<void> refreshOne(FileEntry entry) async {
    final current = service;
    if (current == null || !File(entry.path).existsSync()) return;
    await current.refresh([entry]);
    notifyListeners();
  }

  // ---- order and filter ----------------------------------------------------

  /// Sorts by [column]; clicking the column that already sorts reverses the
  /// order.
  void sortBy(SortColumn column) {
    if (_manualOrder || column != sortColumn) {
      _manualOrder = false;
      sortColumn = column;
      descending = false;
    } else {
      descending = !descending;
    }
    _recomputeVisible();
    notifyListeners();
  }

  /// Moves the visible file at [from] to [to], both indexes in [visible].
  /// The list then keeps this order as it is until a column is clicked.
  void moveVisible(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= _visible.length || to >= _visible.length) return;
    final visibleOrder = List.of(_visible);
    visibleOrder.insert(to, visibleOrder.removeAt(from));
    final shown = {for (final entry in _visible) entry.key};
    var next = 0;
    for (var index = 0; index < _files.length; index++) {
      if (shown.contains(_files[index].key)) _files[index] = visibleOrder[next++];
    }
    _manualOrder = true;
    _recomputeVisible();
    notifyListeners();
  }

  /// Keeps the names that match [text]: `*` and `?` are wildcards, `;`
  /// separates several patterns, text without wildcards is searched for.
  void setFilter(String text) {
    filterText = text;
    _filter = NameFilter.parse(text);
    _recomputeVisible();
    notifyListeners();
  }

  void _recomputeVisible() {
    final list = [for (final entry in _files) if (_filter.matches(entry.name)) entry];
    if (!_manualOrder) {
      final column = sortColumn;
      final reversed = descending;
      list.sort((a, b) => column.compare(a, b, descending: reversed));
    }
    _visible = list;
  }

  // ---- selection -----------------------------------------------------------

  /// The selected files that the table shows, in the order the table has
  /// them. Only these take part in an operation: a selected file that the
  /// filter hides at the moment is left alone on purpose.
  List<FileEntry> get selectedEntries => [
        for (final entry in _visible) if (isSelected(entry)) entry,
      ];

  int get selectedCount => _selectedKeys.length;

  /// Selected files that the filter hides at the moment; they do not take
  /// part in an operation.
  int get hiddenSelectedCount {
    final shown = {for (final entry in _visible) entry.key};
    return _selectedKeys.where((key) => !shown.contains(key)).length;
  }

  bool isSelected(FileEntry entry) => _selectedKeys.contains(entry.key);

  /// The file the panels on the right show: the one that was clicked last.
  FileEntry? get current => _byKey(_currentKey);

  /// Makes [entry] the file the right-hand panels show.
  void show(FileEntry entry) {
    _currentKey = entry.key;
    // A Shift+click counts from the file that was clicked last, even when
    // that click only moved the mark.
    _anchorKey = entry.key;
    notifyListeners();
  }

  /// Click: the only selected file. Ctrl+click: add it, or remove it when
  /// it was selected.
  void toggle(FileEntry entry, {required bool extend}) {
    if (!extend) {
      _selectedKeys.clear();
      _rangeKeys = {};
    }
    if (!extend || !_selectedKeys.remove(entry.key)) _selectedKeys.add(entry.key);
    _rangeKeys.remove(entry.key);
    _anchorKey = entry.key;
    _currentKey = entry.key;
    notifyListeners();
  }

  /// Shift+click: everything from the anchor to [entry]. Ctrl+Shift+click
  /// adds that range to what was selected before.
  void selectRange(FileEntry entry, {required bool add}) {
    final anchor = _anchorKey == null ? -1 : _visible.indexWhere((item) => item.key == _anchorKey);
    final end = _visible.indexOf(entry);
    if (anchor < 0 || end < 0) {
      toggle(entry, extend: false);
      return;
    }
    if (!add) _selectedKeys.clear();
    _selectedKeys.removeAll(_rangeKeys);
    _rangeKeys = {};
    final from = anchor < end ? anchor : end;
    final to = anchor < end ? end : anchor;
    for (final item in _visible.sublist(from, to + 1)) {
      _selectedKeys.add(item.key);
      _rangeKeys.add(item.key);
    }
    _currentKey = entry.key;
    notifyListeners();
  }

  void selectAll() {
    _selectedKeys
      ..clear()
      ..addAll([for (final entry in _visible) entry.key]);
    _rangeKeys = {};
    _anchorKey = _visible.firstOrNull?.key;
    notifyListeners();
  }

  void selectNone() {
    _selectedKeys.clear();
    _rangeKeys = {};
    notifyListeners();
  }

  void invertSelection() {
    final inverted = {for (final entry in _visible) if (!isSelected(entry)) entry.key};
    _selectedKeys
      ..clear()
      ..addAll(inverted);
    _rangeKeys = {};
    notifyListeners();
  }

  // ---- operations ----------------------------------------------------------

  /// Runs a plan and brings the list up to date afterwards. The window asks
  /// for confirmation before calling this.
  ///
  /// A rename is remembered so that it can be undone, unless it is that
  /// undo itself.
  Future<OpOutcome?> run(OpPlan plan, {bool recordRename = true}) async {
    final current = runner;
    if (current == null || !plan.hasWork) return null;
    final outcome = await _guarded(plan.title, () => current.run(
      plan,
      onStage: (stage) {
        busyLabel = stage;
        notifyListeners();
      },
      onLog: (entry) {
        log.add(entry);
        if (log.length > 300) log.removeAt(0);
        notifyListeners();
      },
    ));
    if (outcome != null) await _apply(outcome, recordRename: recordRename);
    return outcome;
  }

  /// Finished renames that can still be undone.
  bool get canUndoRename => _renames.isNotEmpty;

  /// How many files the last rename touched.
  int get undoFileCount => _renames.isEmpty ? 0 : _renames.last.length;

  /// Puts the files of the last rename back under the names they had. The
  /// rename is only forgotten when every file went back.
  Future<OpOutcome?> undoLastRename() async {
    if (_renames.isEmpty) return null;
    final outcome = await run(undoRenamePlan(_renames.last), recordRename: false);
    if (outcome != null &&
        outcome.error == null &&
        outcome.outcomes.every((item) => item.status == OutcomeStatus.renamed)) {
      _renames.removeLast();
      notifyListeners();
    }
    return outcome;
  }

  /// Brings the list up to date after an operation.
  Future<void> _apply(OpOutcome outcome, {required bool recordRename}) async {    // Looked up by the paths the operation knew, before a rename changes them.
    final touched = {for (final path in outcome.plan.reportedFiles) pathKey(path): _byKey(pathKey(path))};
    final renames = outcome.renamedTo;
    if (renames.isNotEmpty) {
      for (final entry in renames.entries) {
        final file = touched[pathKey(entry.key)];
        if (file == null) continue;
        final oldKey = file.key;
        if (_selectedKeys.remove(oldKey)) _selectedKeys.add(pathKey(entry.value));
        if (_currentKey == oldKey) _currentKey = pathKey(entry.value);
        file.path = entry.value;
      }
      // Renames have no backup: this list is the only way back.
      if (recordRename) _renames.add(Map.of(renames));
    }
    await refresh();
  }

  // ---- messages ------------------------------------------------------------

  /// Notes down an ExifTool run that was made outside an operation, such as
  /// the dry run before a rename.
  void addLog(LogEntry entry) {
    log.add(entry);
    if (log.length > 300) log.removeAt(0);
    notifyListeners();
  }

  /// Shows a message in the window.
  void notice(String text) {
    _notices.add(text);
    notifyListeners();
  }

  /// The messages that are waiting to be shown.
  List<String> takeNotices() {
    final copy = List.of(_notices);
    _notices.clear();
    return copy;
  }

  /// Runs [action] while the window shows [label], and turns an exception
  /// into a message instead of a crash. Null when it could not run.
  Future<T?> _guarded<T>(String label, Future<T> Function() action) async {
    if (busy) {
      notice(tr('上一个操作还没有结束，请稍候'));
      return null;
    }
    if (service == null) {
      notice(exiftoolProblem ?? tr('ExifTool 不可用'));
      return null;
    }
    busy = true;
    busyLabel = label;
    notifyListeners();
    try {
      return await action();
    } on Object catch (error) {
      notice(tr('{label}失败：{error}', {'label': label, 'error': describeError(error)}));
      return null;
    } finally {
      busy = false;
      busyLabel = null;
      notifyListeners();
    }
  }

  FileEntry? _byKey(String? key) =>
      key == null ? null : _files.where((entry) => entry.key == key).firstOrNull;

  @override
  void dispose() {
    unawaited(exiftool?.dispose() ?? Future<void>.value());
    final temp = _tempDirectory;
    if (temp != null) {
      try {
        if (temp.existsSync()) temp.deleteSync(recursive: true);
      } on FileSystemException {
        // a leftover temp folder is harmless
      }
    }
    super.dispose();
  }
}
