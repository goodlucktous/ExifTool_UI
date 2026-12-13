import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

/// File types ExifTool can write metadata to and that people sort by date.
///
/// Anything else (text, archives, executables...) is left out of the list
/// unless the user asks to see every file.
const Set<String> mediaExtensions = {
  // photos
  'jpg', 'jpeg', 'jpe', 'png', 'gif', 'bmp', 'tif', 'tiff', 'webp', 'heic',
  'heif', 'heif-sequence', 'avif', 'jxl', 'psd', 'psb', 'ico', 'dng', 'orf',
  'crw', 'cr2', 'cr3', 'nef', 'nrw', 'arw', 'srf', 'sr2', 'raf', 'raw', 'rw2',
  'rwl', 'pef', 'ptx', 'x3f', '3fr', 'erf', 'mrw', 'mdc', 'mos', 'k25', 'kdc',
  'dcr', 'srw', 'iiq', 'rwz', 'nop',
  // videos
  'mp4', 'mov', 'm4v', '3gp', '3g2', 'avi', 'mkv', 'webm', 'wmv', 'asf', 'flv',
  'mts', 'm2ts', 'm2t', 'ts', 'mpg', 'mpeg', 'vob', 'ogv', 'insf', 'insv',
  // documents and sidecars
  'pdf', 'xmp', 'mie', 'vrd', 'dr4', 'thm', 'flif',
};

/// Video containers among [mediaExtensions]. They get a `VID_` prefix when
/// files are renamed, photos `IMG_`.
const Set<String> videoExtensions = {
  'mp4', 'mov', 'm4v', '3gp', '3g2', 'avi', 'mkv', 'webm', 'wmv', 'asf', 'flv',
  'mts', 'm2ts', 'm2t', 'ts', 'mpg', 'mpeg', 'vob', 'ogv', 'insf', 'insv',
};

/// Whether [path] is one of the video containers of [videoExtensions].
bool isVideoFile(String path) {
  final extension = p.extension(path).toLowerCase();
  return extension.length > 1 && videoExtensions.contains(extension.substring(1));
}

/// Which files a folder scan returns.
class ScanOptions {
  const ScanOptions({required this.recursive, required this.allTypes});

  /// Also descend into subfolders.
  final bool recursive;

  /// Include files of every type, not only [mediaExtensions].
  final bool allTypes;
}

/// Lists the files in [folder]. Runs off the UI isolate, so a large tree
/// does not freeze the window.
Future<List<String>> scanFolder(
  String folder,
  ScanOptions options,
) => Isolate.run(
  () => scanFolderSync(folder, options),
  debugName: 'exiftool-ui-scan',
);

List<String> scanFolderSync(String folder, ScanOptions options) {
  final result = <String>[];
  _collect(Directory(folder), options, result);
  return result;
}

bool _wanted(String path, ScanOptions options) {
  final name = p.basename(path);
  // ExifTool's own backups and hidden files such as .DS_Store and Thumbs.db.
  if (name.startsWith('.') || name.endsWith('_original')) return false;
  if (options.allTypes) return true;
  final extension = p.extension(name).toLowerCase();
  return extension.length > 1 && mediaExtensions.contains(extension.substring(1));
}

void _collect(Directory directory, ScanOptions options, List<String> out) {
  final List<FileSystemEntity> entries;
  try {
    entries = directory.listSync(followLinks: false);
  } on FileSystemException {
    // A folder that cannot be read is skipped; the rest is still listed.
    return;
  }
  for (final entry in entries) {
    if (entry is Directory) {
      if (options.recursive) _collect(entry, options, out);
    } else if (entry is File && _wanted(entry.path, options)) {
      out.add(entry.path);
    }
  }
}
