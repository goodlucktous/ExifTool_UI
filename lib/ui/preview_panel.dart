import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/model/file_entry.dart';
import '../i18n/i18n.dart';
import '../ops/extract_op.dart';
import '../state/app_model.dart';
import 'common.dart';

/// The selected file as a picture, with its main facts and ways to open it.
class PreviewPanel extends StatelessWidget {
  const PreviewPanel({super.key, required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final theme = Theme.of(context);
          final entry = model.current;
          if (entry == null) {
            return _placeholder(theme, tr('在列表里点一个文件，这里显示它的图片。'));
          }
          final visible = model.visible;
          final index = visible.indexWhere((item) => item.key == entry.key);
          final inList = index >= 0;
          return Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                  child: _Photo(
                    key: ValueKey('photo:${entry.path}'),
                    entry: entry,
                    model: model,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: entry.path,
                      child: Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        ?entry.dimensions,
                        ?entry.sizeLabel,
                        ?entry.fileType,
                        if (entry.hasBackup) tr('有备份'),
                      ].join('   '),
                      style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: tr('上一个'),
                      onPressed: inList && index > 0 ? () => model.show(visible[index - 1]) : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      tooltip: tr('下一个'),
                      onPressed: inList && index < visible.length - 1 ? () => model.show(visible[index + 1]) : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => openInSystem(entry.path),
                      icon: const Icon(Icons.open_in_new, size: 17),
                      label: Text(tr('打开')),
                    ),
                    TextButton.icon(
                      onPressed: () => showInFolder(entry),
                      icon: const Icon(Icons.folder_outlined, size: 17),
                      label: Text(tr('所在文件夹')),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );

  Widget _placeholder(ThemeData theme, String text) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.image_outlined, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 10),
            Text(text, style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      );
}

/// The picture itself.
///
/// JPEG, PNG, GIF, WebP and BMP are shown directly. For RAW, HEIF, TIFF and
/// video files, which Flutter cannot decode, the preview image the camera
/// stored inside the file can be extracted and shown instead. The picture
/// is turned the way the orientation tag says; that tag is why photos from
/// phones look right in other viewers.
class _Photo extends StatefulWidget {
  const _Photo({super.key, required this.entry, required this.model});

  final FileEntry entry;
  final AppModel model;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  /// An image extracted from the file, shown when the file itself cannot be.
  File? _extracted;
  bool _extracting = false;
  String? _problem;

  Future<void> _extract() async {
    final tool = widget.model.exiftool;
    if (tool == null) return;
    setState(() {
      _extracting = true;
      _problem = null;
    });
    try {
      final base = await widget.model.tempDirectory();
      // A folder of its own per file, emptied first: an older image must
      // never pass for the current file's.
      final out = Directory(p.join(base.path, 'preview', widget.entry.path.hashCode.toUnsigned(32).toString()));
      if (out.existsSync()) out.deleteSync(recursive: true);
      out.createSync(recursive: true);
      final plan = extractImages([widget.entry.path], out.path, thumbnail: true, largePreview: true);
      await tool.run(plan.commands.single);
      // The largest image is the preview rather than the small thumbnail.
      final images = [
        for (final entity in out.listSync())
          if (entity is File) (entity, entity.lengthSync()),
      ]..sort((a, b) => b.$2.compareTo(a.$2));
      if (!mounted) return;
      setState(() {
        _extracting = false;
        if (images.isEmpty) {
          _problem = tr('文件里没有内嵌的预览图，无法显示。');
        } else {
          _extracted = images.first.$1;
        }
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _extracting = false;
        _problem = tr('提取预览图失败：{error}', {'error': error});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final extracted = _extracted;
    final image = extracted == null
        ? Image(
            image: ResizeImage(
              FileImage(File(widget.entry.path)),
              width: 1800,
              height: 1800,
              policy: ResizeImagePolicy.fit,
              allowUpscaling: false,
            ),
            fit: BoxFit.contain,
            frameBuilder: (context, child, frame, wasSync) =>
                wasSync || frame != null ? child : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            errorBuilder: (context, error, stack) => _fallback(theme, scheme),
          )
        : Image.file(extracted, fit: BoxFit.contain, errorBuilder: (context, error, stack) => _fallback(theme, scheme));
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.brightness == Brightness.dark ? const Color(0xFF0C0E10) : const Color(0xFFE4E7EA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: _oriented(image, extracted == null ? widget.entry.orientation : null),
    );
  }

  Widget _fallback(ThemeData theme, ColorScheme scheme) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.image_not_supported_outlined, size: 44, color: scheme.outline),
              const SizedBox(height: 10),
              Text(
                _problem ?? tr('这个格式不能直接显示。'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.apply(color: scheme.onSurfaceVariant),
              ),
              if (_problem == null && _extracted == null) ...[
                const SizedBox(height: 10),
                FilledButton.tonal(
                  onPressed: _extracting ? null : _extract,
                  child: Text(_extracting ? tr('正在提取…') : tr('显示文件里内嵌的预览图')),
                ),
              ],
            ],
          ),
        ),
      );

  /// Turns the picture as the orientation tag (1–8) says it needs.
  Widget _oriented(Widget child, int? orientation) => switch (orientation) {
        2 => Transform.flip(flipX: true, child: child),
        3 => Transform.flip(flipX: true, child: Transform.flip(flipY: true, child: child)),
        4 => Transform.flip(flipY: true, child: child),
        5 => RotatedBox(quarterTurns: 3, child: Transform.flip(flipX: true, child: child)),
        6 => RotatedBox(quarterTurns: 1, child: child),
        7 => RotatedBox(quarterTurns: 1, child: Transform.flip(flipX: true, child: child)),
        8 => RotatedBox(quarterTurns: 3, child: child),
        _ => child,
      };
}
