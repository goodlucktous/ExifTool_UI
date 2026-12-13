import 'package:material_ui/material_ui.dart';

import '../core/model/log_entry.dart';
import '../i18n/i18n.dart';
import '../state/app_model.dart';
import 'dialogs.dart' show commandStyle;

/// What was asked of ExifTool so far, with the command line and everything
/// ExifTool said. Collapsed to its title line until opened.
///
/// Whether it is open is the window's decision, so that it can be opened
/// after an operation from anywhere. [height] is how tall it is when open.
class LogPanel extends StatelessWidget {
  const LogPanel({super.key, required this.model, required this.open, this.height = 210});

  final AppModel model;
  final ValueNotifier<bool> open;
  final double height;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        // The count in the title follows the log, not only the open state.
        listenable: model,
        builder: (context, _) {
          final log = model.log;
          return ValueListenableBuilder(
            valueListenable: open,
            builder: (context, expanded, _) {
              final theme = Theme.of(context);
              final scheme = theme.colorScheme;
              return Material(
                color: scheme.surface,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(height: 1),
                    InkWell(
                      onTap: () => open.value = !expanded,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 3, 6, 3),
                        child: Row(
                          children: [
                            Icon(expanded ? Icons.expand_more : Icons.expand_less, size: 18, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 6),
                            Text(tr('日志（{n}）', {'n': log.length}), style: theme.textTheme.bodySmall),
                            if (log.isNotEmpty) ...[
                              const Spacer(),
                              IconButton(
                                tooltip: tr('清空日志'),
                                visualDensity: VisualDensity.compact,
                                onPressed: log.clear,
                                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (expanded)
                      SizedBox(
                        height: height,
                        child: ListenableBuilder(
                          listenable: model,
                          builder: (context, _) {
                            final entries = model.log;
                            if (entries.isEmpty) {
                              return Center(
                                child: Text(
                                  tr('还没有运行过操作。每次运行都会记下完整的 ExifTool 命令和它的输出。'),
                                  style: theme.textTheme.bodySmall?.apply(color: scheme.onSurfaceVariant),
                                ),
                              );
                            }
                            return ListView.builder(
                              itemCount: entries.length,
                              itemBuilder: (context, index) => _LogTile(
                                key: ValueKey(entries[entries.length - 1 - index].time),
                                entry: entries[entries.length - 1 - index],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      );
}

class _LogTile extends StatelessWidget {
  const _LogTile({super.key, required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failed = entry.exitCode != 0;
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: commandStyle.fontFamily,
      fontFamilyFallback: commandStyle.fontFamilyFallback,
    );
    final notes = [
      for (final message in entry.messages) message,
      if (entry.messages.isEmpty && failed) tr('ExifTool 以代码 {code} 结束。', {'code': entry.exitCode}),
    ];
    return ExpansionTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: Icon(
        failed ? Icons.error_outline : Icons.check_circle_outline,
        size: 17,
        color: failed ? scheme.error : scheme.primary,
      ),
      title: Text('${_clock(entry.time)}  ${entry.title}', style: theme.textTheme.bodySmall),
      subtitle: Text(
        '${entry.summary.replaceAll('\n', ' ')}  （${entry.elapsed.inMilliseconds} ms）',
        style: theme.textTheme.bodySmall?.apply(color: scheme.onSurfaceVariant),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(entry.commandLine, style: mono),
        if (notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(notes.join('\n'), style: mono?.copyWith(color: scheme.error)),
          ),
      ],
    );
  }

  static String _clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
}
