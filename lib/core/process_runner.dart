import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../i18n/i18n.dart';

/// The outcome of one ExifTool run.
class RunResult {
  const RunResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.elapsed,
    this.timedOut = false,
    this.startFailed = false,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
  final Duration elapsed;
  final bool timedOut;
  final bool startFailed;

  /// ExifTool exits with 0 only when every file was processed without error.
  bool get succeeded => !timedOut && !startFailed && exitCode == 0;
}

/// Runs a command to completion and collects its output as text.
class ProcessRunner {
  const ProcessRunner({this.timeout = const Duration(minutes: 60)});

  final Duration timeout;

  Future<RunResult> run(List<String> command, List<String> arguments) async {
    final watch = Stopwatch()..start();
    Process process;
    try {
      process = await Process.start(command.first, [...command.skip(1), ...arguments]);
    } on ProcessException catch (error) {
      return RunResult(
        exitCode: -1,
        stdout: '',
        stderr: tr('无法启动 {command}：{error}', {'command': command.join(' '), 'error': error.message}),
        elapsed: watch.elapsed,
        startFailed: true,
      );
    } on ArgumentError catch (error) {
      return RunResult(
        exitCode: -1,
        stdout: '',
        stderr: tr('无法启动 ExifTool：{error}', {'error': error.message}),
        elapsed: watch.elapsed,
        startFailed: true,
      );
    }

    // Closing stdin makes an unexpected confirmation prompt fail instead of
    // waiting forever for an answer nobody will type.
    unawaited(process.stdin.close().catchError((Object _) {}));

    final output = _drain(process.stdout);
    final errors = _drain(process.stderr);

    var timedOut = false;
    var exitCode = await process.exitCode.timeout(timeout, onTimeout: () {
      timedOut = true;
      process.kill(ProcessSignal.sigkill);
      return -1;
    });
    // A kill triggered by the timeout does not complete exitCode by itself.
    if (timedOut) {
      exitCode = await process.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () => -1,
      );
    }

    const grace = Duration(seconds: 10);
    return RunResult(
      exitCode: exitCode,
      stdout: await output.timeout(grace, onTimeout: () => ''),
      stderr: await errors.timeout(grace, onTimeout: () => ''),
      elapsed: watch.elapsed,
      timedOut: timedOut,
    );
  }

  static Future<String> _drain(Stream<List<int>> stream) async {
    final chunks = await stream.toList();
    final bytes = chunks.expand((chunk) => chunk).toList();
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      bytes.removeRange(0, 3);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }
}
