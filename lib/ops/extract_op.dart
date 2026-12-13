import 'package:path/path.dart' as p;

import '../core/command.dart';
import '../i18n/i18n.dart';
import 'plan.dart';

/// Saves the preview image that cameras store inside a file.
///
/// RAW and HEIF files usually hold one or more JPEG previews; plain JPEGs
/// often hold a small thumbnail. ExifTool writes them with `-w!`, which
/// overwrites without asking, so the names always get a suffix: that way
/// they can never be the name of the file they come from.
OpPlan extractImages(
  List<String> files,
  String outputDirectory, {
  required bool thumbnail,
  required bool largePreview,
}) {
  final directory = p.normalize(p.absolute(outputDirectory));
  final suffix = thumbnail && largePreview
      ? '_image'
      : thumbnail
      ? '_thumb'
      : '_preview';
  final args = [
    '-b',
    if (thumbnail) '-ThumbnailImage',
    if (largePreview) ...['-JpgFromRaw', '-PreviewImage', '-OtherImage'],
    '-w!',
    '$directory${p.separator}%f%-c$suffix.jpg',
    ...files,
  ];
  final what = [
    if (thumbnail) tr('缩略图'),
    if (largePreview) tr('预览图'),
  ].join(tr('和'));
  return OpPlan(
    title: tr('提取{what}', {'what': what}),
    commands: [
      ExifCommand(
        title: tr('提取{what}', {'what': what}),
        args: args,
        display: [...args.take(args.length - files.length), summarizeFiles(files)],
      ),
    ],
    files: List.of(files),
    changes: [
      for (final file in files)
        ChangeRow(
          file: file,
          field: what,
          before: '—',
          after: '${p.basename(file)} → $directory',
        ),
    ],
    note: tr('没有内嵌{what}的文件会在结果里标为“没有可提取的图片”。', {'what': what}),
    extracted: (directory: directory, suffix: suffix),
  );
}
