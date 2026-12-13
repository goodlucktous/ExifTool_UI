import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../i18n/i18n.dart';

/// An argument that cannot be written to an ExifTool argfile.
class ArgFormatException implements Exception {
  ArgFormatException(this.argument)
    : message = tr('ExifTool 的参数文件按行存放参数，参数中不能有换行：{argument}', {
        'argument': argument.length > 60 ? '${argument.substring(0, 60)}…' : argument,
      });

  final String argument;
  final String message;

  @override
  String toString() => message;
}

/// Quotes one argument the way it would have to be typed in a shell.
///
/// This is for display and for the log only. The real command never goes
/// through a shell: every argument is written to an argfile, which is also
/// what keeps non-ASCII file names intact on Windows.
String quoteForShell(String argument) {
  if (RegExp(r'^[A-Za-z0-9_@%+=:,./-]+$').hasMatch(argument)) return argument;
  return '"${argument.replaceAll('"', r'\"')}"';
}

/// One ExifTool invocation.
///
/// [args] are written to a UTF-8 argfile, one argument per line, so they may
/// contain spaces and any Unicode character, but never a line break. [display]
/// is a short human-readable rendering of the same command for the preview and
/// the log; a [FileList] in it stands for the files.
class ExifCommand {
  ExifCommand({required this.title, required this.args, required this.display}) {
    for (final argument in args) {
      if (argument.contains('\n') || argument.contains('\r')) {
        throw ArgFormatException(argument);
      }
    }
  }

  final String title;

  /// Exactly one entry per argfile line.
  final List<String> args;

  /// Plain arguments (unquoted), with a [FileList] where the files go;
  /// rendered with [commandLine].
  final List<Object> display;

  String commandLine(String executable) => [
        executable,
        ...[
          for (final part in display) part is FileList ? part.text : quoteForShell(part as String),
        ].where((word) => word.isNotEmpty),
      ].join(' ');

  @override
  String toString() => commandLine('exiftool');
}

/// The files of a command as its command line shows them.
class FileList {
  const FileList(this.text);

  final String text;

  @override
  String toString() => text;
}

/// Summarises a file list for the human-readable command: every name when
/// there are few, each quoted as it would have to be typed; otherwise the
/// first few and the total.
FileList summarizeFiles(List<String> paths, {int shown = 3}) {
  if (paths.isEmpty) return const FileList('');
  final names = [
    for (final path in paths.take(shown)) quoteForShell(p.basename(path)),
    if (paths.length > shown) tr('…（共 {n} 个文件）', {'n': paths.length}),
  ];
  return FileList(names.join(' '));
}

/// A temporary UTF-8 argfile for one ExifTool invocation.
class ArgFile {
  ArgFile._(this.file);

  final File file;

  static Future<ArgFile> create(
    Iterable<String> args, {
    required Directory directory,
  }) async {
    final file = File(
      p.join(
        directory.path,
        'args_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}.txt',
      ),
    );
    await file.writeAsString('${args.join('\n')}\n', encoding: utf8, flush: true);
    return ArgFile._(file);
  }

  static int _sequence = 0;

  /// Removes the argfile. Never throws: a leftover temp file is harmless.
  void dispose() {
    try {
      if (file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // ignore: a temp file that cannot be deleted is not worth reporting
    }
  }
}
