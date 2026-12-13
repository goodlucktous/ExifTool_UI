import 'dart:io';

import 'exiftool.dart';
import 'model/file_entry.dart';
import 'paths.dart';
import 'scanning.dart';
import '../i18n/i18n.dart';

/// Reads files and their metadata.
class FileService {
  FileService(this.exiftool);

  /// The tags the table shows. They are requested by plain name in one call,
  /// so ExifTool returns each tag from the group with the highest priority.
  static const tableTags = [
    'FileName',
    'DateTimeOriginal',
    'CreateDate',
    'ModifyDate',
    'FileModifyDate',
    'FileCreateDate',
    'ImageWidth',
    'ImageHeight',
    'Model',
    'FileSize',
    'FileType',
    'Orientation',
  ];

  final ExifTool exiftool;

  /// Lists a folder and reads the table tags of every file in it.
  Future<List<FileEntry>> scan(
    String folder, {
    required bool recursive,
    required bool allTypes,
  }) async {
    final paths = await scanFolder(
      folder,
      ScanOptions(recursive: recursive, allTypes: allTypes),
    );
    return load(paths);
  }

  /// Builds the list entries for [paths] and reads their table tags.
  ///
  /// Files that no longer exist are left out.
  Future<List<FileEntry>> load(Iterable<String> paths) async {
    final entries = [
      for (final path in paths)
        if (File(path).existsSync()) FileEntry(path: path),
    ];
    await refresh(entries);
    return entries;
  }

  /// Reads the table tags of [entries] again, e.g. after an operation.
  Future<void> refresh(Iterable<FileEntry> entries) async {
    final list = entries.toList();
    // A path with a line break can't be passed through an argfile.
    final readable = <String, FileEntry>{
      for (final entry in list)
        if (!entry.path.contains('\n') && !entry.path.contains('\r')) entry.path: entry,
    };
    final Map<String, Map<String, dynamic>> tags;
    if (readable.isEmpty) {
      tags = {};
    } else {
      tags = indexByPath(
        await exiftool.readJson(readable.keys, tags: tableTags),
      );
    }
    for (final entry in list) {
      entry.hasBackup = File(backupPathOf(entry.path)).existsSync();
      if (!readable.containsKey(entry.path)) {
        entry.warning = tr('文件路径包含换行，无法交给 ExifTool');
        continue;
      }
      final object = tags[pathKey(entry.path)];
      if (object == null) {
        entry.warning ??= tr('ExifTool 没有返回这个文件的信息');
        continue;
      }
      entry.updateFromTags(object);
    }
  }

  /// Reads every tag of one file, with human-readable values.
  Future<Map<String, dynamic>?> readAllTags(String path) async {
    final objects = await exiftool.readJson([
      path,
    ], numeric: false, duplicates: true);
    return objects.isEmpty ? null : objects.first;
  }

  /// Reads [tags] of [paths] with numeric values, keyed by [pathKey].
  Future<Map<String, Map<String, dynamic>>> readTags(
    Iterable<String> paths, {
    List<String> tags = const [],
  }) async {
    final list = paths.toList();
    if (list.isEmpty) return {};
    return indexByPath(
      await exiftool.readJson(list, tags: tags, numeric: true),
    );
  }
}
