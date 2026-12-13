import 'dart:io';

import '../i18n/i18n.dart';

/// Whether ExifTool keeps a backup before it writes.
enum BackupMode {
  /// Leave a `<name>_original` next to every file it changes.
  keep,

  /// Change the file in place, as `-overwrite_original` does.
  overwrite,
}

/// How files are written.
///
/// An ExifTool command that is split with `-execute` starts every segment
/// with default options, so the flags have to be repeated in each one.
class WriteOptions {
  const WriteOptions({
    this.backupMode = BackupMode.keep,
    this.preserveModifyTime = false,
  });

  final BackupMode backupMode;

  /// Put the modification time back after writing (`-P`). ExifTool lets a
  /// written FileModifyDate win over this, so it is safe to leave it on.
  final bool preserveModifyTime;

  /// ExifTool documents that it can set a file's creation date only on
  /// Windows and macOS; on Linux it can only set the modification date.
  static final bool canSetCreationTime =
      Platform.isWindows || Platform.isMacOS;

  List<String> get flags => [
    if (backupMode == BackupMode.overwrite) '-overwrite_original',
    if (preserveModifyTime) '-P',
  ];

  String get label => switch (backupMode) {
    BackupMode.keep => tr('保留备份（生成 _original 文件）'),
    BackupMode.overwrite => tr('不备份，直接覆盖原文件'),
  };
}
