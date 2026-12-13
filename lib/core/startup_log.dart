import 'dart:io';

/// Writes how far the app's start-up got, for finding out where a start
/// stops: an app that never draws its first frame shows a white window and
/// says nothing else.
///
/// Off unless EXIFTOOL_UI_STARTUP_LOG is set, so that a normal run writes
/// nothing. The log lands in the temporary folder.
class StartupLog {
  StartupLog()
      : _file = Platform.environment['EXIFTOOL_UI_STARTUP_LOG'] == null
            ? null
            : File(_path());

  final File? _file;

  static String _path() {
    final temp = Platform.environment['TEMP'] ?? Platform.environment['TMP'] ?? '.';
    final separator = temp.endsWith('\\') || temp.endsWith('/') ? '' : Platform.pathSeparator;
    return '$temp${separator}exiftool_ui_startup.log';
  }

  /// Says that [what] has finished, with the time since the start.
  void mark(String what) {
    final file = _file;
    if (file == null) return;
    try {
      final watch = _watch ??= Stopwatch()..start();
      file.writeAsStringSync(
        '${watch.elapsedMilliseconds} ms  $what\n',
        mode: FileMode.append,
        flush: true,
      );
    } on FileSystemException {
      // nowhere to write: nothing depends on this log
    }
  }

  /// Says that [what] failed, with everything Dart knows about it.
  void fail(String what, Object error, StackTrace stack) {
    final file = _file;
    if (file == null) return;
    try {
      file.writeAsStringSync(
        'FAILED after ${_watch?.elapsedMilliseconds ?? '?'} ms: $what\n'
        '$error\n$stack\n',
        mode: FileMode.append,
        flush: true,
      );
    } on FileSystemException {
      // nowhere to write: nothing depends on this log
    }
  }

  Stopwatch? _watch;
}
