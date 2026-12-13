import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../state/app_model.dart';

/// The line at the bottom: where ExifTool came from, how many files are in
/// the list and selected, and what is going on.
class StatusBar extends StatelessWidget {
  const StatusBar({super.key, required this.model, this.onSettings});

  final AppModel model;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final style = theme.textTheme.bodySmall?.apply(color: scheme.onSurfaceVariant);
          final hidden = model.hiddenSelectedCount;
          final busy = model.busy;
          final last = model.log.lastOrNull;
          return Material(
            color: scheme.surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 3, 10, 3),
                  child: Row(
                    children: [
                      Icon(Icons.terminal, size: 15, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 5),
                      Flexible(
                        child: model.exiftoolProblem == null
                            ? Tooltip(
                                message: model.exiftoolDescription ?? '',
                                child: Text(
                                  'ExifTool ${model.exiftool?.version ?? ''}',
                                  style: style,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )
                            : Tooltip(
                                message: model.exiftoolProblem,
                                child: Text(
                                  tr('没有可用的 ExifTool'),
                                  style: style?.apply(color: scheme.error),
                                ),
                              ),
                      ),
                      if (model.exiftoolProblem != null) ...[
                        const SizedBox(width: 6),
                        TextButton(
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), visualDensity: VisualDensity.compact),
                          onPressed: onSettings,
                          child: Text(tr('去设置')),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        [
                          tr('共 {n} 个文件', {'n': model.files.length}),
                          if (model.filterText.isNotEmpty) tr('显示 {n} 个', {'n': model.visible.length}),
                          tr('已选 {n} 个', {'n': model.selectedCount}),
                          if (hidden > 0) tr('（另有 {n} 个已选文件被筛选隐藏，不参与操作）', {'n': hidden}),
                        ].join(tr('，')),
                        style: style,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 170,
                        child: busy
                            ? Row(
                                children: [
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      model.busyLabel ?? tr('处理中'),
                                      style: style,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                last == null
                                    ? tr('就绪')
                                    : tr('上次：{title}', {'title': last.title}),
                                style: style,
                                overflow: TextOverflow.ellipsis,
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}
