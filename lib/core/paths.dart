import 'dart:io';

import 'package:path/path.dart' as p;

/// A canonical key for comparing file paths.
///
/// Separators are unified and, on Windows, the key is lower-cased, so that a
/// path reported by ExifTool (forward slashes) matches the path the app
/// opened (back slashes).
String pathKey(String path) {
  var key = p.normalize(p.absolute(path)).replaceAll('\\', '/');
  if (Platform.isWindows) key = key.toLowerCase();
  return key;
}

/// Whether [first] and [second] refer to the same file.
bool samePath(String first, String second) => pathKey(first) == pathKey(second);

/// The backup ExifTool creates for [path] when it is not told to overwrite.
String backupPathOf(String path) => '${path}_original';
