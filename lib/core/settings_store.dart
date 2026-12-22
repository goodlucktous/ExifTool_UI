import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'paths.dart';

/// How the file list shows its files.
enum FileView { details, list, smallIcons, largeIcons }

/// Everything the app remembers between runs.
class Settings {
  Settings({
    this.exiftoolPath,
    this.overwriteOriginal = false,
    this.preserveModifyTime = false,
    this.renameFormat = defaultRenameFormat,
    this.customRenameText = '',
    List<String>? recentFolders,
    List<String>? recentDateTimes,
    this.themeMode = 'system',
    this.languageMode = 'system',
    this.includeAllTypes = false,
    this.recursiveScan = false,
    this.fileView = FileView.details,
  }) : recentFolders = recentFolders ?? <String>[],
       recentDateTimes = recentDateTimes ?? <String>[];

  /// The name pattern suggested by the command notes:
  /// `20240115_103000.jpg`, with `-1` appended when names would clash.
  static const defaultRenameFormat = 'IMG_%Y%m%d_%H%M%S%%-c.%%e';

  /// The built-in format before it gained the IMG_ prefix. A settings file
  /// that still holds it is moved to the new one, so the default change
  /// reaches people who never typed a format of their own.
  static const _previousDefaultRenameFormat = '%Y%m%d_%H%M%S%%-c.%%e';

  /// ExifTool to use instead of the ones found automatically.
  String? exiftoolPath;

  /// Write without keeping a `<name>_original` backup.
  bool overwriteOriginal;

  /// Restore the file's modification time after writing.
  bool preserveModifyTime;

  String renameFormat;

  /// The characters typed in the custom-rename mode.
  String customRenameText;
  List<String> recentFolders;

  /// The date and time values typed on the date page, newest first.
  List<String> recentDateTimes;

  /// `system`, `light` or `dark`.
  String themeMode;

  /// `system`, `zh` or `en`.
  String languageMode;
  bool includeAllTypes;
  bool recursiveScan;
  FileView fileView;

  Settings clone() => Settings(
    exiftoolPath: exiftoolPath,
    overwriteOriginal: overwriteOriginal,
    preserveModifyTime: preserveModifyTime,
    renameFormat: renameFormat,
    customRenameText: customRenameText,
    recentFolders: List.of(recentFolders),
    recentDateTimes: List.of(recentDateTimes),
    themeMode: themeMode,
    languageMode: languageMode,
    includeAllTypes: includeAllTypes,
    recursiveScan: recursiveScan,
    fileView: fileView,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'exiftoolPath': exiftoolPath,
    'overwriteOriginal': overwriteOriginal,
    'preserveModifyTime': preserveModifyTime,
    'renameFormat': renameFormat,
    'customRenameText': customRenameText,
    'recentFolders': recentFolders,
    'recentDateTimes': recentDateTimes,
    'themeMode': themeMode,
    'languageMode': languageMode,
    'includeAllTypes': includeAllTypes,
    'recursiveScan': recursiveScan,
    'fileView': fileView.name,
  };

  static Settings fromJson(Object? json) {
    final defaults = Settings();
    if (json is! Map) return defaults;
    final map = json.cast<String, Object?>();
    String? text(String key) => map[key] is String ? map[key] as String : null;
    bool flag(String key, bool fallback) =>
        map[key] is bool ? map[key] as bool : fallback;
    final savedMode = text('themeMode');
    final savedLanguage = text('languageMode');
    final savedFolders = map['recentFolders'];
    final savedDates = map['recentDateTimes'];
    return Settings(
      exiftoolPath: _blankToNull(text('exiftoolPath')),
      overwriteOriginal: flag('overwriteOriginal', defaults.overwriteOriginal),
      preserveModifyTime: flag('preserveModifyTime', defaults.preserveModifyTime),
      renameFormat: switch (_blankToNull(text('renameFormat'))) {
        final format? when format == _previousDefaultRenameFormat => defaults.renameFormat,
        final format? => format,
        _ => defaults.renameFormat,
      },
      customRenameText: text('customRenameText') ?? defaults.customRenameText,
      recentFolders: [
        for (final folder in savedFolders is List ? savedFolders : const [])
          if (folder is String && folder.trim().isNotEmpty) folder,
      ],
      recentDateTimes: [
        for (final value in savedDates is List ? savedDates : const [])
          if (value is String && value.trim().isNotEmpty) value,
      ].take(5).toList(),
      themeMode: const ['system', 'light', 'dark'].contains(savedMode)
          ? savedMode!
          : defaults.themeMode,
      languageMode: const ['system', 'zh', 'en'].contains(savedLanguage)
          ? savedLanguage!
          : defaults.languageMode,
      includeAllTypes: flag('includeAllTypes', defaults.includeAllTypes),
      recursiveScan: flag('recursiveScan', defaults.recursiveScan),
      fileView: FileView.values.asNameMap()[text('fileView')] ?? defaults.fileView,
    );
  }

  static String? _blankToNull(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();

  /// Puts [folder] in front of the recent folders.
  void rememberFolder(String folder) {
    final key = pathKey(folder);
    recentFolders = [
      folder,
      ...recentFolders.where((item) => pathKey(item) != key),
    ];
    if (recentFolders.length > 10) recentFolders = recentFolders.sublist(0, 10);
  }
}

/// Loads and saves the settings as JSON.
///
/// Windows: `%APPDATA%\ExifToolUI\settings.json`.
/// Others: `$XDG_CONFIG_HOME/exiftool-ui/settings.json`, or the same below
/// `~/.config` when `XDG_CONFIG_HOME` is not set.
class SettingsStore {
  SettingsStore({this.givenPath, Map<String, String>? environment})
    : _environment = environment ?? Platform.environment;

  /// A fixed settings file location; null means the platform default.
  final String? givenPath;
  final Map<String, String> _environment;

  File get file => File(givenPath ?? _defaultPath());

  String _defaultPath() {
    final override = _environment['EXIFTOOL_UI_SETTINGS'];
    if (override != null && override.trim().isNotEmpty) return override;
    if (Platform.isWindows) {
      final appData = _environment['APPDATA'] ??
          p.join(_environment['USERPROFILE'] ?? '.', 'AppData', 'Roaming');
      return p.join(appData, 'ExifToolUI', 'settings.json');
    }
    final config = _environment['XDG_CONFIG_HOME'] ??
        p.join(_environment['HOME'] ?? '.', '.config');
    return p.join(config, 'exiftool-ui', 'settings.json');
  }

  /// The saved settings, or the defaults when there is no readable file.
  Future<Settings> load() async {
    try {
      if (!await file.exists()) return Settings();
      return Settings.fromJson(jsonDecode(await file.readAsString()));
    } on Object {
      // A missing, unreadable or damaged file simply means default settings.
      return Settings();
    }
  }

  Future<void> save(Settings settings) async {
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(settings.toJson()),
        flush: true,
      );
    } on FileSystemException {
      // Not being able to remember settings is not worth interrupting the
      // user for; everything still works with the in-memory settings.
    }
  }
}
