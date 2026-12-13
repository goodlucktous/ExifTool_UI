// Development helper: runs ExifTool with the given arguments, through an
// argfile exactly the way the app does, and prints both output streams.
//
//   dart run tool/exif.dart -TestName<DateTimeOriginal -d %Y%m%d%%-c.%%e a.jpg
//
// Arguments may also come from stdin, one per line (`-` instead of them),
// which avoids shell quoting entirely.
import 'dart:convert';
import 'dart:io';

import 'package:exiftool_ui/core/command.dart';
import 'package:exiftool_ui/core/exiftool.dart';
import 'package:exiftool_ui/core/exiftool_locator.dart';

Future<void> main(List<String> arguments) async {
  final List<String> args = arguments.length == 1 && arguments.first == '-'
      ? await const LineSplitter().bind(utf8.decoder.bind(stdin)).toList()
      : arguments;
  final location = await ExifToolLocator().locate(searchRoots: [Directory.current.path]);
  if (location == null) {
    stderr.writeln('ExifTool not found');
    exitCode = 2;
    return;
  }
  final temp = Directory.systemTemp.createTempSync('exiftool_ui_dev_');
  final exiftool = ExifTool(location, argFileDirectory: temp);
  try {
    final output = await exiftool.run(ExifCommand(title: 'dev', args: args, display: args));
    stdout.write(output.stdout);
    stderr.write(output.stderr);
    exitCode = output.exitCode;
  } finally {
    await exiftool.dispose();
    try {
      temp.deleteSync(recursive: true);
    } on FileSystemException {
      // a leftover temp folder is harmless
    }
  }
}
