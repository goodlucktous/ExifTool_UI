import '../../i18n/i18n.dart';

/// One ExifTool invocation as shown in the log panel.
class LogEntry {
  LogEntry({
    required this.time,
    required this.title,
    required this.commandLine,
    required this.summary,
    required this.messages,
    required this.exitCode,
    required this.elapsed,
  });

  final DateTime time;
  final String title;

  /// The command as it would be typed, with long file lists summarised.
  final String commandLine;

  /// What ExifTool printed, e.g. "12 image files updated".
  final String summary;

  /// Warnings and errors, in order.
  final List<String> messages;
  final int exitCode;
  final Duration elapsed;

  bool get failed => exitCode != 0;

  /// Everything on one page, for "copy log".
  String plainText() => [
        '[$time] $title',
        commandLine,
        summary,
        ...messages,
        tr('退出代码 {code}，用时 {ms} 毫秒', {'code': exitCode, 'ms': elapsed.inMilliseconds}),
      ].join('\n');
}
