import '../core/command.dart';
import '../core/exiftool.dart';
import '../core/model/file_entry.dart';
import '../core/paths.dart';
import '../i18n/i18n.dart';
import 'plan.dart';
import 'write_options.dart';

/// What survives when all other metadata is removed.
class StripOptions {
  const StripOptions({
    this.keepOrientation = true,
    this.keepExif = false,
    this.dropGps = false,
    this.keepColorProfile = true,
    this.keepXmp = false,
    this.keepIptc = false,
  });

  /// Keep the rotation of the photo; without it stripped photos appear
  /// sideways in every viewer.
  final bool keepOrientation;

  /// Keep camera model, exposure settings, shooting date and similar.
  final bool keepExif;

  /// Remove the position while keeping the rest of the shooting information.
  final bool dropGps;

  final bool keepColorProfile;
  final bool keepXmp;
  final bool keepIptc;
}

/// Tags that are read back after a strip or a copy, to confirm what stayed
/// and what went.
const checkTags = [
  'Orientation',
  'Make',
  'Model',
  'Artist',
  'DateTimeOriginal',
  'GPSLatitude',
  'GPSLongitude',
  'Title',
  'Keywords',
];

/// Family of a `-G0:1` key such as `EXIF:IFD0:Make` → `EXIF`.
String familyOf(String key) {
  final separator = key.indexOf(':');
  return separator < 0 ? '' : key.substring(0, separator);
}

/// Group of a `-G0:1` key such as `EXIF:IFD0:Make` → `IFD0`.
String groupOf(String key) {
  final parts = key.split(':');
  return parts.length < 2 ? '' : parts[1];
}

/// Reads [checkTags] of [paths] with families, for the "before" column and
/// for the check afterwards.
Future<Map<String, Map<String, dynamic>>> readCheckTags(
  ExifTool exiftool,
  Iterable<String> paths,
) async {
  final objects = await exiftool.readJson(paths, tags: checkTags, groups: '-G0:1');
  return {
    for (final entry in indexByPath(objects).entries) entry.key: storedTags(entry.value),
  };
}

/// What a file really holds among the tags that were read.
///
/// `SourceFile` is left out, which every object has. So is the Composite
/// group: its values are computed from other tags, and asking for
/// `-GPSLatitude` gives both `EXIF:GPS:GPSLatitude` and
/// `Composite:GPSLatitude`.
Map<String, dynamic> storedTags(Map<String, dynamic> object) => {
      for (final entry in object.entries)
        if (entry.key != 'SourceFile' && familyOf(entry.key) != 'Composite') entry.key: entry.value,
    };

/// Whether a tag is still there after stripping with [options].
///
/// ExifTool can only keep whole groups from `-All=` (`--exif:all`). To keep a
/// single tag inside a deleted group, it has to be put back from the file
/// itself in the same command (`-TagsFromFile @ -Orientation`).
bool keptAfterStrip(String key, StripOptions options) {
  final group = groupOf(key);
  final name = key.substring(key.lastIndexOf(':') + 1);
  switch (familyOf(key)) {
    case 'EXIF':
      if (group == 'GPS') return options.keepExif && !options.dropGps;
      if (name == 'Orientation') return options.keepOrientation || options.keepExif;
      return options.keepExif;
    case 'ICC_Profile':
      return options.keepColorProfile;
    case 'XMP':
      return options.keepXmp;
    case 'IPTC':
      return options.keepIptc;
    default:
      // System, File, Composite: not metadata, ExifTool leaves them alone.
      return true;
  }
}

/// Removes the metadata of every selected file.
///
/// [before] is what [readCheckTags] returned for the files.
OpPlan stripMetadata(
  List<String> files,
  StripOptions options,
  WriteOptions write, {
  required Map<String, Map<String, dynamic>> before,
}) {
  final recoverExif = options.keepExif && options.dropGps;
  final args = [
    ...write.flags,
    '-All=',
    if (options.keepExif && !options.dropGps) '--exif:all',
    if (options.keepColorProfile) '--icc_profile:all',
    if (options.keepXmp) '--xmp:all',
    if (options.keepIptc) '--iptc:all',
    if (options.keepOrientation || recoverExif) ...[
      '-TagsFromFile',
      '@',
      if (options.keepOrientation) '-Orientation',
      if (recoverExif) ...['-exif:all', '--gps:all'],
    ],
    ...files,
  ];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  for (final file in files) {
    final tags = before[pathKey(file)] ?? const <String, dynamic>{};
    final after = <String, Object?>{};
    for (final entry in tags.entries) {
      final name = entry.key.substring(entry.key.lastIndexOf(':') + 1);
      if (familyOf(entry.key) == 'System' || familyOf(entry.key) == 'File') continue;
      final kept = keptAfterStrip(entry.key, options);
      after[name] = kept ? entry.value : null;
      changes.add(ChangeRow(
        file: file,
        field: entry.key,
        before: _show(entry.value),
        after: kept ? tr('保留') : tr('删除'),
      ));
    }
    expected[file] = after;
  }
  final keepNote = [
    if (options.keepOrientation) tr('照片方向'),
    if (options.keepExif) options.dropGps ? tr('拍摄信息（不含位置）') : tr('拍摄信息'),
    if (options.keepColorProfile) tr('色彩配置'),
    if (options.keepXmp) 'XMP',
    if (options.keepIptc) 'IPTC',
  ];
  return OpPlan(
    title: tr('清除元数据'),
    commands: [
      ExifCommand(
        title: tr('清除元数据'),
        args: args,
        display: [...args.take(args.length - files.length), summarizeFiles(files)],
      ),
    ],
    files: List.of(files),
    changes: changes,
    expected: expected,
    note: keepNote.isEmpty
        ? tr('所选文件的元数据会被全部删除，文件内容不变。')
        : tr('除 {kept} 以外的元数据会被删除，文件内容不变。', {'kept': keepNote.join(tr('、'))}),
  );
}

/// Copies metadata from [reference] to every other file.
///
/// [referenceTags] and [targetTags] come from [readCheckTags]. GPS is either
/// copied, left out, or the only thing that is copied.
OpPlan copyMetadata(
  List<String> files,
  String reference,
  CopyMode mode,
  WriteOptions write, {
  required Map<String, Map<String, dynamic>> referenceTags,
  required Map<String, Map<String, dynamic>> targetTags,
}) {
  final targets = [
    for (final file in files)
      if (!samePath(file, reference)) file,
  ];
  final source = referenceTags[pathKey(reference)] ?? const <String, dynamic>{};
  final args = [
    ...write.flags,
    '-TagsFromFile',
    reference,
    if (mode == CopyMode.gpsOnly)
      '-GPS:all'
    else ...[
      // `-All:All` copies whole blocks. An exclusion (`--gps:all`) has no
      // effect on a block copy, so the position is deleted right after it.
      '-All:All',
      if (mode == CopyMode.allButGps) '-GPS:all=',
    ],
    ...targets,
  ];
  final sourceIsGps = <String, bool>{
    for (final key in source.keys) key.substring(key.lastIndexOf(':') + 1): groupOf(key) == 'GPS',
  };
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  for (final file in targets) {
    final current = targetTags[pathKey(file)] ?? const <String, dynamic>{};
    final after = <String, Object?>{};
    final names = {
      for (final key in [...source.keys, ...current.keys])
        key.substring(key.lastIndexOf(':') + 1),
    };
    for (final name in names) {
      final isGps = sourceIsGps[name] ?? name.toLowerCase().startsWith('gps');
      if (mode == CopyMode.gpsOnly && !isGps) continue;
      final sourceValue = tagValue(source, name);
      // A tag the reference does not have is left alone in the target, so
      // there is nothing to check for it, with one exception: position tags
      // are removed when they are left out of the copy.
      if (sourceValue == null && !(isGps && mode == CopyMode.allButGps)) continue;
      final wanted = isGps && mode == CopyMode.allButGps ? null : sourceValue;
      after[name] = wanted;
      changes.add(ChangeRow(
        file: file,
        field: name,
        before: _show(tagValue(current, name)),
        after: _show(wanted),
      ));
    }
    expected[file] = after;
  }
  return OpPlan(
    title: switch (mode) {
      CopyMode.everything => tr('复制全部元数据'),
      CopyMode.allButGps => tr('复制元数据（不含位置）'),
      CopyMode.gpsOnly => tr('只复制位置信息'),
    },
    commands: [
      ExifCommand(
        title: tr('复制元数据'),
        args: args,
        display: [...args.take(args.length - targets.length), summarizeFiles(targets)],
      ),
    ],
    files: targets,
    targets: targets,
    changes: changes,
    expected: expected,
    note: tr('参考文件：{path}', {'path': reference}),
  );
}

String _show(Object? value) {
  if (value == null) return tr('（无）');
  if (value is List) return value.join(', ');
  return value.toString();
}

/// What a copy transfers.
enum CopyMode { everything, allButGps, gpsOnly }
