import 'package:path/path.dart' as p;

import '../dates.dart';
import '../paths.dart';

/// One file in the list, with the few tags the table shows.
class FileEntry {
  // The path is kept in its own field because `key` is cached for it.
  FileEntry({required String path, this.hasBackup = false})
      // ignore: prefer_initializing_formals
      : _path = path;

  /// An entry with its columns filled from one JSON object of an ExifTool read.
  factory FileEntry.fromTags(String path, Map<String, dynamic> tags) =>
      FileEntry(path: path)..updateFromTags(tags);

  String _path;
  String? _key;

  /// Where the file is now. It changes when the file is renamed.
  String get path => _path;

  set path(String value) {
    _path = value;
    _key = null;
  }

  /// [pathKey] of the file, worked out once per path.
  String get key => _key ??= pathKey(_path);

  /// Whether a `<name>_original` backup sits next to the file.
  bool hasBackup;

  DateTime? dateOriginal;
  DateTime? createDate;
  DateTime? modifyDate;
  DateTime? fileModifyDate;
  DateTime? fileCreateDate;
  int? width;
  int? height;
  int? orientation;
  int? size;
  String? model;
  String? fileType;

  /// Why ExifTool could not read the file, if it could not.
  String? warning;

  String get name => p.basename(_path);
  String get folder => p.dirname(_path);

  /// The date the file was taken: the EXIF "date/time original" when there
  /// is one, otherwise the first other date that exists.
  DateTime? get shootingDate =>
      dateOriginal ?? createDate ?? modifyDate ?? fileModifyDate;

  /// The value of [name] as a date, or null.
  DateTime? dateOf(String tagName) => switch (tagName.toLowerCase()) {
    'datetimeoriginal' => dateOriginal,
    'createdate' => createDate,
    'modifydate' => modifyDate,
    'filemodifydate' => fileModifyDate,
    'filecreatedate' => fileCreateDate,
    _ => null,
  };

  String? get dimensions =>
      width != null && height != null ? '$width×$height' : null;

  String? get sizeLabel {
    final bytes = size;
    if (bytes == null) return null;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  /// Fills the table columns from one JSON object of an ExifTool read.
  void updateFromTags(Map<String, dynamic> tags) {
    dateOriginal = tryParseExifDate(tagValue(tags, 'DateTimeOriginal'));
    createDate = tryParseExifDate(tagValue(tags, 'CreateDate'));
    modifyDate = tryParseExifDate(tagValue(tags, 'ModifyDate'));
    fileModifyDate = tryParseExifDate(tagValue(tags, 'FileModifyDate'));
    fileCreateDate = tryParseExifDate(tagValue(tags, 'FileCreateDate'));
    width = _asInt(tagValue(tags, 'ImageWidth'));
    height = _asInt(tagValue(tags, 'ImageHeight'));
    orientation = _asInt(tagValue(tags, 'Orientation'));
    size = _asInt(tagValue(tags, 'FileSize'));
    model = _asString(tagValue(tags, 'Model'));
    fileType = _asString(tagValue(tags, 'FileType'));
    warning = _asString(tags['Warning'] ?? tags['Error']);
  }
}

/// Value of the first tag whose name, without its group, is [name].
///
/// ExifTool reports the same tag name in more than one group (for example
/// `ExifIFD:CreateDate` and `XMP-xmp:CreateDate`). When tags were requested
/// by plain name it returns only the one with the highest priority. For
/// some names it adds a value it computes from other tags
/// (`Composite:GPSLatitude` next to `EXIF:GPS:GPSLatitude`); a tag that is
/// really stored wins over such a computed one, so that removing the EXIF
/// position counts as removing the position.
Object? tagValue(Map<String, dynamic> tags, String name) {
  final wanted = name.toLowerCase();
  Object? computed;
  for (final entry in tags.entries) {
    final key = entry.key;
    final separator = key.lastIndexOf(':');
    final tagName = separator < 0 ? key : key.substring(separator + 1);
    if (tagName.toLowerCase() != wanted) continue;
    if (!key.startsWith('Composite:')) return entry.value;
    computed ??= entry.value;
  }
  return computed;
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String? _asString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

/// Indexes ExifTool JSON objects by the file they describe.
Map<String, Map<String, dynamic>> indexByPath(
  Iterable<Map<String, dynamic>> objects,
) {
  final result = <String, Map<String, dynamic>>{};
  for (final object in objects) {
    final source = object['SourceFile'];
    if (source is String) result[pathKey(source)] = object;
  }
  return result;
}
