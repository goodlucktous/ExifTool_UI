import 'dart:io';
import 'dart:typed_data';

import 'package:exiftool_ui/core/exiftool.dart';
import 'package:exiftool_ui/core/exiftool_locator.dart';
import 'package:path/path.dart' as p;

/// A real ExifTool for integration tests: the copy in the project folder, or
/// one on the PATH. Null when there is none; tests then skip themselves.
Future<ExifTool?> findExifTool() async {
  final location = await ExifToolLocator().locate(
    searchRoots: [Directory.current.path],
  );
  if (location == null) return null;
  return ExifTool(
    location,
    argFileDirectory: await Directory.systemTemp.createTemp('exiftool_ui_test_args_'),
  );
}

/// A private temporary folder with copies of the sample image.
class Sandbox {
  Sandbox._(this.root);

  final Directory root;

  static Future<Sandbox> create() async =>
      Sandbox._(await Directory.systemTemp.createTemp('exiftool_ui_test_'));

  Uint8List get sampleBytes => File(
    p.join(Directory.current.path, 'test', 'data', 'sample.jpg'),
  ).readAsBytesSync();

  /// Makes copies of the sample image and returns their absolute paths.
  /// A name may contain subfolders.
  List<String> images(List<String> names) => [
    for (final name in names) image(name),
  ];

  String image(String name, {Uint8List? bytes}) {
    final file = File(p.join(root.path, name));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes ?? sampleBytes);
    return file.path;
  }

  /// A file ExifTool can read but not write.
  String textFile(String name, [String content = 'not an image\n']) {
    final file = File(p.join(root.path, name));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
    return file.path;
  }

  String path(String name) => p.join(root.path, name);

  Future<void> dispose() async => deleteTemp(root);
}

/// Removes a temporary folder.
///
/// A file that was written a moment ago may still be open in a virus
/// scanner, which makes the removal fail. After a few short retries the
/// folder is left to the system's temp cleaner; that is not worth failing a
/// test over.
void deleteTemp(Directory directory) {
  for (var attempt = 0; ; attempt++) {
    try {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      if (attempt >= 8) return;
      sleep(const Duration(milliseconds: 100));
    }
  }
}
