import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/command.dart';
import '../core/model/file_entry.dart';
import '../core/paths.dart';
import '../i18n/i18n.dart';
import 'plan.dart';
import 'write_options.dart';

/// One tag to write or to delete.
class TagEdit {
  const TagEdit({
    required this.tag,
    this.value = '',
    this.delete = false,
    this.list = false,
  });

  /// ExifTool tag name, optionally with a group: `Artist`, `Keywords`,
  /// `XMP-dc:Title`.
  final String tag;
  final String value;

  /// Remove the tag instead of setting it (`-TAG=`).
  final bool delete;

  /// The value is a list; [splitListValue] cuts it into items, each written
  /// with its own `-TAG=item`.
  final bool list;
}

final _tagPattern = RegExp(r'^[A-Za-z0-9_-]+(?::[A-Za-z0-9_*?-]+)*$');

/// Why [tag] is not a tag name ExifTool can be given, or null if it is fine.
String? validateTagName(String tag) =>
    _tagPattern.hasMatch(tag) ? null : tr('标签名只能用字母、数字、下划线、连字符和冒号：{tag}', {'tag': tag});

/// Cuts a list value into items: one per line, or separated by `;` or `,`.
List<String> splitListValue(String value) => [
    for (final line in value.split(RegExp(r'[\r\n;；]')))
      for (final item in line.split(','))
        if (item.trim().isNotEmpty) item.trim(),
  ];

/// The tag without its group: `XMP-dc:Title` → `Title`.
String tagNameOf(String tag) => tag.substring(tag.lastIndexOf(':') + 1);

/// Text tags that only exist in the old IPTC block.
///
/// That block is Latin unless it carries a character set marker, so a
/// character outside ASCII would be written as `?` and lost. With
/// `-IPTC:CodedCharacterSet=UTF8` in the same command ExifTool stores UTF-8
/// and every reader gets the text right.
const _iptcTextTags = {
  'keywords', 'supplementalcategories', 'objectname', 'caption-abstract', 'headline',
  'by-line', 'by-linetitle', 'city', 'sub-location', 'province-state',
  'country-primarylocationname', 'contentlocationname', 'copyrightnotice',
  'specialinstructions', 'contact', 'credit', 'source', 'writer-editor',
  'originaltransmissionreference', 'category', 'editstatus', 'editorialupdate',
  'fixtureidentifier', 'originatingprogram', 'programversion', 'languageidentifier',
  'localcaption', 'documentnotes', 'documenthistory', 'catalogsets',
  'uniqueobjectname', 'destination', 'serviceidentifier', 'productid',
};

bool _isIptc(String tag) {
  final lower = tag.toLowerCase();
  return lower.startsWith('iptc:') || _iptcTextTags.contains(tagNameOf(lower));
}

bool _hasNonAscii(String text) => text.codeUnits.any((unit) => unit > 0x7f);

/// Writes tags to every selected file.
///
/// Values that contain line breaks cannot go through an argfile, so each of
/// them is written to a temporary file and ExifTool reads the value from
/// there (`-TAG<=file`). [current] holds the tags of the files as read
/// before (keyed with [pathKey], like [FileService.readTags] returns them),
/// used only for the "before" column of the preview.
Future<OpPlan> setTags(
  List<String> files,
  List<TagEdit> edits,
  WriteOptions write, {
  required Directory tempDirectory,
  Map<String, Map<String, dynamic>> current = const {},
}) async {
  final args = <String>[];
  final expectedTags = <String, Object?>{};
  final temporary = <File>[];
  var needsUtf8Marker = false;
  var sequence = 0;
  for (final edit in edits) {
    final problem = validateTagName(edit.tag);
    if (problem != null) throw ArgumentError(problem);
    if (edit.delete) {
      args.add('-${edit.tag}=');
      expectedTags[tagNameOf(edit.tag)] = null;
      continue;
    }
    final value = edit.value.trim();
    if (value.isEmpty) continue;
    final items = edit.list ? splitListValue(value) : null;
    // Only what is actually written counts: a list separator such as `；`
    // never reaches the file.
    final written = items ?? [value];
    needsUtf8Marker = needsUtf8Marker || (_isIptc(edit.tag) && written.any(_hasNonAscii));
    if (items != null) {
      args.addAll([for (final item in items) '-${edit.tag}=$item']);
      expectedTags[tagNameOf(edit.tag)] = items.join(', ');
    } else if (value.contains('\n')) {
      final file = File(p.join(tempDirectory.path, 'value_${sequence++}.txt'));
      await file.writeAsString(value, encoding: utf8, flush: true);
      temporary.add(file);
      args.add('-${edit.tag}<=${file.path}');
      expectedTags[tagNameOf(edit.tag)] = value;
    } else {
      args.add('-${edit.tag}=$value');
      expectedTags[tagNameOf(edit.tag)] = value;
    }
  }
  final commandArgs = [
    ...write.flags,
    if (needsUtf8Marker) '-IPTC:CodedCharacterSet=UTF8',
    ...args,
    ...files,
  ];
  return OpPlan(
    title: tr('编辑标签'),
    commands: [
      ExifCommand(
        title: tr('编辑标签'),
        args: commandArgs,
        display: [...commandArgs.take(commandArgs.length - files.length), summarizeFiles(files)],
      ),
    ],
    files: List.of(files),
    changes: [
      for (final file in files)
        for (final entry in expectedTags.entries)
          ChangeRow(
            file: file,
            field: entry.key,
            before: _oneLine(_showValue(tagValue(current[pathKey(file)] ?? const {}, entry.key))),
            after: entry.value == null ? tr('删除') : _oneLine(entry.value.toString()),
          ),
    ],
    expected: {for (final file in files) file: Map.of(expectedTags)},
    note: needsUtf8Marker
        ? tr('IPTC 里的关键词等含中文时，会一并写入 IPTC 字符集标记（UTF-8），其他软件才能正确读出。')
        : null,
    cleanup: temporary.isEmpty
        ? null
        : () {
            for (final file in temporary) {
              try {
                if (file.existsSync()) file.deleteSync();
              } on FileSystemException {
                // ignore: a leftover temp file is harmless
              }
            }
          },
  );
}

/// A tag value as text for the preview table.
String _showValue(Object? value) {
  if (value == null) return tr('（无）');
  if (value is List) return value.join(', ');
  return value.toString();
}

String _oneLine(String value) => value.length > 80 ? '${value.substring(0, 80)}…' : value;

/// The fields of the "common tags" form and the ExifTool tags they write.
///
/// Keywords and description are written to both the older tag and the XMP
/// tag, because different programs read different ones.
List<({String id, String label, List<String> tags, bool list})> commonTagFields() => [
  (id: 'artist', label: tr('作者'), tags: ['Artist'], list: false),
  (id: 'copyright', label: tr('版权'), tags: ['Copyright'], list: false),
  (id: 'keywords', label: tr('关键词'), tags: ['Keywords', 'Subject'], list: true),
  (id: 'title', label: tr('标题'), tags: ['Title'], list: false),
  (id: 'description', label: tr('描述'), tags: ['ImageDescription', 'Description'], list: false),
];

/// 0–5, as stars.
const ratingTag = 'Rating';

/// Turns the form into edits. An empty field that is not marked for deletion
/// is skipped.
List<TagEdit> editsFromForm(
  Map<String, String> values, {
  Set<String> deleteFields = const {},
  String? rating,
  bool deleteRating = false,
}) {
  final edits = <TagEdit>[];
  for (final field in commonTagFields()) {
    final value = values[field.id]?.trim() ?? '';
    if (deleteFields.contains(field.id)) {
      edits.addAll([for (final tag in field.tags) TagEdit(tag: tag, delete: true)]);
    } else if (value.isNotEmpty) {
      edits.addAll([
        for (final tag in field.tags) TagEdit(tag: tag, value: value, list: field.list),
      ]);
    }
  }
  if (deleteRating) {
    edits.add(const TagEdit(tag: ratingTag, delete: true));
  } else if (rating != null && rating.trim().isNotEmpty) {
    final number = num.tryParse(rating.trim());
    if (number == null || number < 0 || number > 5 || number != number.round()) {
      throw ArgumentError(tr('评分必须是 0 到 5 之间的整数'));
    }
    edits.add(TagEdit(tag: ratingTag, value: number.toInt().toString()));
  }
  return edits;
}

/// Parses the custom `TAG = value` lines of the advanced area.
///
/// An empty value deletes the tag. Throws [ArgumentError] with a message for
/// the user when a line cannot be understood.
List<TagEdit> editsFromCustomLines(String text) {
  final edits = <TagEdit>[];
  final lines = text.split(RegExp(r'[\r\n]+'));
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final separator = line.indexOf('=');
    if (separator <= 0) {
      throw ArgumentError(tr('第 {n} 行不是“标签名=值”的形式：{line}', {'n': index + 1, 'line': line}));
    }
    final tag = line.substring(0, separator).trim();
    final value = line.substring(separator + 1).trim();
    final problem = validateTagName(tag);
    if (problem != null) throw ArgumentError(tr('第 {n} 行：{error}', {'n': index + 1, 'error': problem}));
    edits.add(TagEdit(tag: tag, value: value, delete: value.isEmpty));
  }
  return edits;
}
