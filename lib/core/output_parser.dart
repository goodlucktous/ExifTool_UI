import 'dart:convert';
import 'dart:io';

import 'paths.dart';
import 'process_runner.dart';
import '../i18n/i18n.dart';

/// A "Warning:" or "Error:" line from ExifTool's error output.
class ExifMessage {
  const ExifMessage({required this.isError, required this.text, this.path});

  final bool isError;

  /// The message without the "Warning: "/"Error: " prefix and without the
  /// trailing " - file" part.
  final String text;

  /// The file the message is about, or null when the message is not about
  /// one of the files ExifTool was given.
  final String? path;

  String get label => isError ? tr('错误') : tr('警告');
}

/// One "'old' --> 'new'" line printed by a rename dry run.
class RenameLine {
  const RenameLine({required this.from, required this.to});

  final String from;
  final String to;
}

/// Everything ExifTool reported for one invocation, split up so that the app
/// can attribute outcomes to individual files.
///
/// ExifTool has no structured output for write operations. What it gives is
/// summary lines on stdout ("1 image files updated") and messages on stderr
/// that end with the file they are about ("Error: File not found - a.jpg").
class ExifOutput {
  ExifOutput.fromRunResult(RunResult result, {Set<String> knownPaths = const {}})
    : exitCode = result.exitCode,
      stdout = result.stdout,
      stderr = result.stderr,
      elapsed = result.elapsed,
      timedOut = result.timedOut,
      startFailed = result.startFailed {
    final known = {for (final path in knownPaths) pathKey(path): path};
    // Longest first, so that `a.jpg` does not match inside `a.jpg_original`.
    final knownKeys = known.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final line in const LineSplitter().convert(result.stdout)) {
      final count = _countPattern.firstMatch(line);
      if (count != null) {
        final amount = int.parse(count.group(1)!);
        counts.update(count.group(2)!, (value) => value + amount, ifAbsent: () => amount);
        continue;
      }
      final rename = _renamePattern.firstMatch(line);
      if (rename != null) {
        renames.add(RenameLine(from: rename.group(1)!, to: rename.group(2)!));
      }
    }
    for (final line in const LineSplitter().convert(result.stderr)) {
      final message = _messagePattern.firstMatch(line);
      if (message == null) {
        if (line.trim().isNotEmpty) general.add(line.trim());
        continue;
      }
      var text = message.group(2)!.trim();
      final isError = message.group(1) == 'Error';
      final found = _fileIn(text, knownKeys);
      if (found == null) {
        // Not about any file ExifTool was given: an unknown tag, a bad
        // option... It goes in the log, but to no file in particular.
        messages.add(ExifMessage(isError: isError, text: text));
        continue;
      }
      final item = ExifMessage(isError: isError, text: _withoutFile(text, found), path: known[found.key]);
      messages.add(item);
      byPath.putIfAbsent(found.key, () => []).add(item);
    }
  }

  /// The message with the file taken out. The usual form is "message -
  /// file"; where the file sits inside the sentence ("No writable tags set
  /// from file") it comes out together with the word in front of it.
  static String _withoutFile(String text, ({String key, int at, bool suffix}) found) {
    if (found.suffix) return text.substring(0, found.at - 3).trim();
    final file = text.substring(found.at).trim();
    return '${text.substring(0, found.at)}${text.substring(found.at + file.length)}'
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim()
        .replaceFirst(RegExp(r'\s+(from|for|of|to)$'), '');
  }

  /// The known file a message is about, where its name starts in the
  /// message, and whether it is the usual trailing " - file", or null.
  ///
  /// Most messages end with " - file", but some have the file inside the
  /// sentence ("No writable tags set from file", "Error opening file for
  /// writing"), and some name a file the operation never heard of.
  static ({String key, int at, bool suffix})? _fileIn(String text, List<String> knownKeys) {
    if (knownKeys.isEmpty) return null;
    final separator = text.lastIndexOf(' - ');
    if (separator > 0) {
      final at = separator + 3;
      final candidate = pathKey(text.substring(at).trim());
      if (knownKeys.contains(candidate)) return (key: candidate, at: at, suffix: true);
    }
    final folded = Platform.isWindows ? text.toLowerCase().replaceAll('\\', '/') : text;
    // The first file the sentence names is the one it is about. A hit has
    // to be a whole name: `a.jpg` inside `a.jpg_original` is another file.
    ({String key, int at, bool suffix})? found;
    for (final key in knownKeys) {
      var at = folded.indexOf(key);
      while (at >= 0) {
        final end = at + key.length;
        if (end == folded.length || _afterName.hasMatch(folded[end])) break;
        at = folded.indexOf(key, at + 1);
      }
      if (at >= 0 && (found == null || at < found.at)) found = (key: key, at: at, suffix: false);
    }
    return found;
  }

  static final _afterName = RegExp(r'''[\s'"<>,;:)\]}]''');

  static final _countPattern = RegExp(r'^\s*(\d+)\s+([A-Za-z][A-Za-z ]*?)\s*$');
  static final _renamePattern = RegExp(r"^\s*'(.*)'\s*-->\s*'(.*)'\s*$");
  static final _messagePattern = RegExp(r'^(Error|Warning):\s*(.*)$');

  final int exitCode;
  final String stdout;

  /// The raw error output, for the log.
  final String stderr;
  final Duration elapsed;
  final bool timedOut;
  final bool startFailed;

  /// Every warning and error in the order ExifTool printed them.
  final List<ExifMessage> messages = [];

  /// How many files each summary line on stdout reported, keyed by the words
  /// of the line, e.g. "image files updated".
  final Map<String, int> counts = {};

  final List<RenameLine> renames = [];

  /// Warnings and errors about specific files, keyed with [pathKey].
  final Map<String, List<ExifMessage>> byPath = {};

  /// Everything on stderr that is not a "Warning:" or "Error:" line, such as
  /// "Nothing to do." or a note about an option.
  final List<String> general = [];

  int count(String phrase) => counts[phrase] ?? 0;

  /// True when ExifTool could not do everything that was asked.
  bool get failed => timedOut || startFailed || exitCode != 0;

  bool hasErrorFor(String path) =>
      byPath[pathKey(path)]?.any((message) => message.isError) ?? false;

  bool hasMessageFor(String path) => byPath.containsKey(pathKey(path));

  List<ExifMessage> messagesFor(String path) => byPath[pathKey(path)] ?? const [];

  /// The summary lines, without trailing blank lines.
  String get summary => stdout.trim();
}
