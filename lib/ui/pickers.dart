import 'package:file_selector/file_selector.dart';

import '../i18n/i18n.dart';

/// The system dialogs for choosing a folder, files, or where to save.
///
/// They are kept apart from the rest so that everything else can be tested
/// without them.

Future<String?> pickFolder() => getDirectoryPath(confirmButtonText: tr('打开这个文件夹'));

Future<List<String>> pickFiles() async => [for (final file in await openFiles(confirmButtonText: tr('添加'))) file.path];

/// Where to save a file called [name]; null when the dialog is cancelled.
Future<String?> pickSaveFile(String name) async {
  final location = await getSaveLocation(suggestedName: name);
  return location?.path;
}
