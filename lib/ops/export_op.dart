import '../core/command.dart';
import '../i18n/i18n.dart';

/// The formats metadata can be exported to.
enum ExportFormat {
  csv('csv', ['-csv', '-G1']),
  json('json', ['-json', '-G1']),
  text('txt', ['-g1', '-a']);

  const ExportFormat(this.extension, this.arguments);

  final String extension;

  /// ExifTool options that make it print this format.
  final List<String> arguments;

  String get label => switch (this) {
        ExportFormat.csv => tr('CSV 表格（可用 Excel 打开）'),
        ExportFormat.json => 'JSON',
        ExportFormat.text => tr('分组的文本'),
      };
}

/// The columns of the file list, for an export that is a table to read
/// rather than a dump of every tag.
const listExportTags = [
  'FileName',
  'Directory',
  'DateTimeOriginal',
  'CreateDate',
  'ModifyDate',
  'FileModifyDate',
  'ImageWidth',
  'ImageHeight',
  'Model',
  'FileSize',
  'Orientation',
];

/// Prints the metadata of the files in [format]; the caller saves what
/// ExifTool prints.
///
/// With [tags], only those are printed, as columns or keys without their
/// group; without, everything.
ExifCommand exportCommand(
  ExportFormat format,
  List<String> files, {
  List<String> tags = const [],
}) {
  // Chosen tags read better as plain names than as `ExifIFD:DateTimeOriginal`.
  final options = format.arguments.where((option) => tags.isEmpty || !option.startsWith('-G')).toList();
  return ExifCommand(
    title: tr('导出 {format}', {'format': format.label}),
    args: [...options, ...tags, ...files],
    display: [
      ...options,
      ...tags.take(3),
      if (tags.length > 3) tr('…（共 {n} 个标签）', {'n': tags.length}),
      summarizeFiles(files),
    ],
  );
}
