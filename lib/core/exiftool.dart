import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../i18n/i18n.dart';
import 'command.dart';
import 'exiftool_locator.dart';
import 'output_parser.dart';
import 'process_runner.dart';

/// Thrown when ExifTool's JSON output cannot be understood.
class ExifToolOutputError implements Exception {
  ExifToolOutputError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Talks to ExifTool.
///
/// Reading goes through one long-lived ExifTool process (`-stay_open`), which
/// answers a query in a few milliseconds instead of the ~150 ms a fresh start
/// costs. Anything that writes goes through a fresh one-shot process, so that
/// its output can be attributed to exactly one operation. If the long-lived
/// process cannot be started, reads fall back to one-shot processes too.
class ExifTool {
  ExifTool(
    this.location, {
    this.runner = const ProcessRunner(),
    this.argFileDirectory,
  });

  /// Files per read request.
  static const readChunkSize = 400;

  final ExifToolLocation location;
  final ProcessRunner runner;

  /// Where argfiles are written. Null means a private temporary folder that
  /// is removed again by [dispose].
  final Directory? argFileDirectory;

  Directory? _ownArgFileDirectory;
  _StayOpenSession? _session;
  int _sessionStarts = 0;
  bool _disposed = false;
  Future<void> _gate = Future.value();

  String get version => location.version;

  /// Runs [command] in a fresh process.
  Future<ExifOutput> run(
    ExifCommand command, {
    Set<String> knownPaths = const {},
  }) async {
    final argFile = await _writeArgFile(command.args);
    try {
      final result = await runner.run(location.command, [
        '-@',
        argFile.file.path,
      ]);
      return ExifOutput.fromRunResult(result, knownPaths: knownPaths);
    } finally {
      argFile.dispose();
    }
  }

  /// Reads tags of [paths] as JSON objects.
  ///
  /// Keys look like `ExifIFD:DateTimeOriginal` (group and tag), or with
  /// [groups] set to `-G0:1` like `EXIF:IFD0:Make` (family and group). With
  /// [numeric] values come back in their raw form: dates as
  /// `2024:01:15 10:30:00`, sizes in bytes, GPS as decimal degrees. A file
  /// that cannot be read has no entry in the result at all.
  ///
  /// [tags] are plain tag names (`DateTimeOriginal`); the leading `-` that
  /// makes them a request instead of a file name is added here.
  Future<List<Map<String, dynamic>>> readJson(
    Iterable<String> paths, {
    List<String> tags = const [],
    bool numeric = true,
    bool duplicates = false,
    String groups = '-G1',
  }) async {
    final result = <Map<String, dynamic>>[];
    final all = paths.toList();
    final requests = [for (final tag in tags) tag.startsWith('-') ? tag : '-$tag'];
    for (var start = 0; start < all.length; start += readChunkSize) {
      final chunk = all.sublist(start, min(start + readChunkSize, all.length));
      final args = [
        '-json',
        groups,
        if (numeric) '-n',
        if (duplicates) '-a',
        ...requests,
        ...chunk,
      ];
      result.addAll(_parseJson(await _requestText(args)));
    }
    return result;
  }

  /// Stops the long-lived process and removes temporary files.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _session?.close();
    _session = null;
    final directory = _ownArgFileDirectory;
    _ownArgFileDirectory = null;
    if (directory != null) {
      try {
        if (directory.existsSync()) directory.deleteSync(recursive: true);
      } on FileSystemException {
        // ignore: a temp folder that cannot be removed is harmless
      }
    }
  }

  Future<String> _requestText(List<String> args) async {
    for (final arg in args) {
      if (arg.contains('\n') || arg.contains('\r')) throw ArgFormatException(arg);
    }
    final session = _disposed ? null : await _sessionForUse();
    if (session != null) {
      final response = await session.request(args);
      if (response != null) return response;
      // The long-lived process broke; this request falls back to a one-shot
      // run and the next request starts a new one.
    }
    final argFile = await _writeArgFile(args);
    try {
      final result = await runner.run(location.command, [
        '-@',
        argFile.file.path,
      ]);
      return result.stdout;
    } finally {
      argFile.dispose();
    }
  }

  Future<_StayOpenSession?> _sessionForUse() => _exclusive(() async {
    final existing = _session;
    if (existing != null && existing.alive) return existing;
    // Give up on the long-lived process after a few failed starts.
    if (_sessionStarts >= 3) return null;
    _sessionStarts++;
    final session = _StayOpenSession(location.command);
    if (!await session.start()) {
      await session.close();
      return null;
    }
    _session = session;
    return session;
  });

  /// Runs [action] one at a time, in call order.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _gate.then((_) => action());
    _gate = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<ArgFile> _writeArgFile(List<String> args) async {
    var directory = argFileDirectory ?? _ownArgFileDirectory;
    if (directory == null) {
      directory = await Directory.systemTemp.createTemp('exiftool_ui_');
      _ownArgFileDirectory = directory;
    }
    return ArgFile.create(args, directory: directory);
  }

  static List<Map<String, dynamic>> _parseJson(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const [];
    final Object? data;
    try {
      data = jsonDecode(trimmed);
    } on FormatException catch (error) {
      throw ExifToolOutputError(tr('ExifTool 返回的内容不是有效的 JSON（{error}）：\n{output}', {
        'error': error,
        'output': _short(trimmed),
      }));
    }
    if (data is! List) {
      throw ExifToolOutputError(tr('ExifTool 返回的 JSON 不是列表：{output}', {'output': _short(trimmed)}));
    }
    return [
      for (final item in data)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static String _short(String text) =>
      text.length > 300 ? '${text.substring(0, 300)}…' : text;
}

/// One long-lived ExifTool process (`exiftool -stay_open True -@ -`).
///
/// Arguments are written to its stdin, one per line, followed by `-execute`.
/// ExifTool answers with the command's output and a final line `{ready}`.
class _StayOpenSession {
  _StayOpenSession(this.command);

  final List<String> command;
  static const _requestTimeout = Duration(minutes: 10);

  Process? _process;
  bool _closed = false;
  final _output = StringBuffer();
  final _errorLines = <String>[];
  Completer<String?>? _waiting;
  Future<void> _gate = Future.value();

  bool get alive => _process != null && !_closed;

  /// Error output of the most recent request, for diagnostics.
  String lastErrors = '';

  /// Starts the process and checks that it answers.
  Future<bool> start() async {
    try {
      final process = await Process.start(
        command.first,
        [...command.skip(1), '-stay_open', 'True', '-@', '-'],
      ).timeout(const Duration(seconds: 30));
      process.stdin.encoding = utf8;
      process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_errorLines.add, cancelOnError: true);
      process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_onLine, onError: (Object _) => _fail(), onDone: _fail, cancelOnError: true);
      unawaited(process.exitCode.then((_) => _fail()));
      _process = process;
    } on Object {
      return false;
    }
    final answer = await request(['-ver']);
    return answer != null && answer.trim().isNotEmpty;
  }

  void _onLine(String line) {
    if (line.startsWith('{ready')) {
      final waiting = _waiting;
      _waiting = null;
      if (waiting != null && !waiting.isCompleted) {
        waiting.complete(_output.toString());
      }
      _output.clear();
    } else {
      _output.writeln(line);
    }
  }

  void _fail() {
    _closed = true;
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null && !waiting.isCompleted) waiting.complete(null);
  }

  /// Sends one command and returns its output, or null if the process failed.
  Future<String?> request(List<String> args) => _exclusive(() async {
    final process = _process;
    if (_closed || process == null) return null;
    final errorStart = _errorLines.length;
    final waiting = Completer<String?>();
    _waiting = waiting;
    try {
      for (final arg in args) {
        process.stdin.writeln(arg);
      }
      process.stdin.writeln('-execute');
      await process.stdin.flush();
    } on Object {
      _fail();
    }
    final response = await waiting.future.timeout(
      _requestTimeout,
      onTimeout: () {
        _kill();
        return null;
      },
    );
    lastErrors = _errorLines.sublist(errorStart).join('\n');
    return response;
  });

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _gate.then((_) => action());
    _gate = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  void _kill() {
    final process = _process;
    _closed = true;
    if (process != null) {
      try {
        process.kill(ProcessSignal.sigkill);
      } on Object {
        // already gone
      }
    }
    _fail();
  }

  /// Stops the process politely and waits for it to exit.
  Future<void> close() async {
    final process = _process;
    _closed = true;
    if (process == null) return;
    try {
      process.stdin.writeln('-stay_open\nFalse');
      await process.stdin.flush();
      await process.exitCode.timeout(const Duration(seconds: 5), onTimeout: () {
        try {
          process.kill(ProcessSignal.sigkill);
        } on Object {
          // already gone
        }
        return -1;
      });
    } on Object {
      // the process is already gone
    }
    _process = null;
  }
}
