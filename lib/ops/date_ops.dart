import '../core/command.dart';
import '../core/dates.dart';
import '../core/model/file_entry.dart';
import '../i18n/i18n.dart';
import 'plan.dart';
import 'write_options.dart';

/// Which of the three EXIF date/time tags an operation writes.
class DateTags {
  const DateTags({
    this.dateOriginal = true,
    this.createDate = true,
    this.modifyDate = true,
  });

  static const all = DateTags();
  static const originalOnly = DateTags(createDate: false, modifyDate: false);

  final bool dateOriginal;
  final bool createDate;
  final bool modifyDate;

  List<String> get names => [
    if (dateOriginal) 'DateTimeOriginal',
    if (createDate) 'CreateDate',
    if (modifyDate) 'ModifyDate',
  ];

  bool get isAll => dateOriginal && createDate && modifyDate;
  bool get isNone => names.isEmpty;

  /// `-AllDates=value` when all three are written, the way the command
  /// examples do it; otherwise one assignment per selected tag.
  List<String> assignments(String value) =>
      isAll ? ['-AllDates=$value'] : [for (final name in names) '-$name=$value'];

  /// The same for copying a value from another tag.
  List<String> copyAssignments(String sourceTag) => isAll
      ? ['-AllDates<$sourceTag']
      : [for (final name in names) '-$name<$sourceTag'];
}

/// The label of a date/time tag, saying whether it is stored in the EXIF
/// block or by the file system.
String dateLabel(String tag) => switch (tag) {
  'DateTimeOriginal' => tr('拍摄时间'),
  'CreateDate' => tr('EXIF 创建时间'),
  'ModifyDate' => tr('EXIF 修改时间'),
  'FileModifyDate' => tr('文件修改时间'),
  'FileCreateDate' => tr('文件创建时间'),
  _ => tag,
};

String _show(DateTime? value) => value == null ? tr('（无）') : formatDisplayDate(value);

/// Builds the `-execute` segments for files that need different assignments.
///
/// ExifTool applies the assignments on its command line to every file that
/// follows them, so files that should get different values need one segment
/// each; a plain list of assignments does not do it (every file would end up
/// with the last value). Files with the same assignments share a segment.
List<String> _segments(
  List<({String path, List<String> assignments})> items,
  WriteOptions write, {
  List<String> extraFlags = const [],
}) {
  final pathsByAssignment = <String, List<String>>{};
  for (final item in items) {
    pathsByAssignment
        .putIfAbsent(item.assignments.join('\n'), () => [])
        .add(item.path);
  }
  final args = <String>[];
  for (final entry in pathsByAssignment.entries) {
    args
      ..addAll(write.flags)
      ..addAll(extraFlags)
      ..addAll(entry.key.split('\n'))
      ..addAll(entry.value)
      ..add('-execute');
  }
  return args;
}

/// The same write again, without the embedded thumbnail that ExifTool could
/// not read (see [OperationRunner]). The thumbnail is unusable in such a
/// file anyway.
ExifCommand _retryWithoutThumbnail(
  WriteOptions write,
  Iterable<String> paths,
  List<String> assignments,
) {
  final all = paths.toList();
  return ExifCommand(
    title: tr('移除损坏的缩略图后重试'),
    args: [...write.flags, '-ThumbnailImage=', ...assignments, ...all],
    display: [
      ...write.flags,
      '-ThumbnailImage=',
      ...assignments,
      summarizeFiles(all),
    ],
  );
}

/// Writes one date/time to every selected file (notes, commands 1 and 3).
///
/// [withTimeZoneOffset] also records the local offset of [value] in the
/// OffsetTime tags, so that other software shows the time unshifted.
OpPlan setDates(
  Iterable<FileEntry> files,
  DateTime value, {
  DateTags dateTags = DateTags.all,
  required WriteOptions write,
  bool withTimeZoneOffset = false,
  bool setFileModifyTime = false,
  bool setFileCreateTime = false,
  bool? canSetCreationTime,
}) {
  final all = files.toList();
  final formatted = formatExifDate(value);
  final allowCreationTime = canSetCreationTime ?? WriteOptions.canSetCreationTime;
  final writeCreationTime = setFileCreateTime && allowCreationTime;
  final assignments = <String>[
    ...dateTags.assignments(formatted),
    if (withTimeZoneOffset && !dateTags.isNone) ...[
      if (dateTags.dateOriginal) '-OffsetTimeOriginal=${localOffsetString(value)}',
      if (dateTags.createDate) '-OffsetTimeDigitized=${localOffsetString(value)}',
      if (dateTags.modifyDate) '-OffsetTime=${localOffsetString(value)}',
    ],
    if (setFileModifyTime) '-FileModifyDate=$formatted',
    if (writeCreationTime) '-FileCreateDate=$formatted',
  ];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  final shown = formatDisplayDate(value);
  for (final file in all) {
    final after = <String, Object?>{};
    for (final name in dateTags.names) {
      after[name] = formatted;
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel(name),
        before: _show(file.dateOf(name)),
        after: shown,
      ));
    }
    if (setFileModifyTime) {
      after['FileModifyDate'] = formatted;
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('FileModifyDate'),
        before: _show(file.fileModifyDate),
        after: shown,
      ));
    }
    if (setFileCreateTime) {
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('FileCreateDate'),
        before: _show(file.fileCreateDate),
        after: writeCreationTime ? shown : tr('跳过：当前系统不能设置文件创建时间'),
        problem: !writeCreationTime,
      ));
      if (writeCreationTime) after['FileCreateDate'] = formatted;
    }
    expected[file.path] = after;
  }
  final args = [...write.flags, ...assignments, ...all.map((file) => file.path)];
  final display = [
    ...write.flags,
    ...assignments,
    summarizeFiles(all.map((file) => file.path).toList()),
  ];
  return OpPlan(
    title: tr('设置日期时间'),
    commands: [ExifCommand(title: tr('设置日期时间'), args: args, display: display)],
    repair: (paths) => [_retryWithoutThumbnail(write, paths, assignments)],
    files: all.map((file) => file.path).toList(),
    changes: changes,
    expected: expected,
    fileTimesChanged: setFileModifyTime || writeCreationTime,
  );
}

/// Makes the file's dates equal to one of its metadata dates (notes, command 2).
///
/// This is the usual "file time follows the shooting time": on Windows both
/// the modification and the creation date are set, elsewhere only the
/// modification date.
OpPlan syncFileTimesFromExif(
  Iterable<FileEntry> files, {
  required WriteOptions write,
  String sourceTag = 'DateTimeOriginal',
  bool setModifyTime = true,
  bool setCreateTime = true,
  bool? canSetCreationTime,
}) {
  final allowCreationTime = canSetCreationTime ?? WriteOptions.canSetCreationTime;
  final assignments = <String>[
    if (setModifyTime) '-FileModifyDate<$sourceTag',
    if (setCreateTime && allowCreationTime) '-FileCreateDate<$sourceTag',
  ];
  final targets = <FileEntry>[];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  for (final file in files) {
    final source = file.dateOf(sourceTag);
    if (source == null) {
      changes.add(ChangeRow(
        file: file.path,
        field: tr('文件时间'),
        before: _show(file.fileModifyDate),
        after: tr('跳过：文件没有{date}', {'date': dateLabel(sourceTag)}),
        problem: true,
      ));
      continue;
    }
    targets.add(file);
    final formatted = formatExifDate(source);
    final shown = formatDisplayDate(source);
    final after = <String, Object?>{};
    if (setModifyTime) {
      after['FileModifyDate'] = formatted;
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('FileModifyDate'),
        before: _show(file.fileModifyDate),
        after: shown,
      ));
    }
    if (setCreateTime) {
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('FileCreateDate'),
        before: _show(file.fileCreateDate),
        after: allowCreationTime ? shown : tr('跳过：当前系统不能设置文件创建时间'),
        problem: !allowCreationTime,
      ));
      if (allowCreationTime) after['FileCreateDate'] = formatted;
    }
    expected[file.path] = after;
  }
  return OpPlan(
    title: tr('文件创建/修改时间与{date}同步', {'date': dateLabel(sourceTag)}),
    commands: [
      ExifCommand(
        title: tr('文件时间同步'),
        args: [...write.flags, ...assignments, ...targets.map((file) => file.path)],
        display: [...write.flags, ...assignments, summarizeFiles(targets.map((f) => f.path).toList())],
      ),
    ],
    repair: (paths) => [_retryWithoutThumbnail(write, paths, assignments)],
    files: [for (final file in files) file.path],
    targets: targets.map((file) => file.path).toList(),
    changes: changes,
    expected: expected,
    fileTimesChanged: true,
  );
}

/// The other way round: the metadata dates are taken from the file's
/// modification time.
OpPlan copyFileTimeToExif(Iterable<FileEntry> files, {required WriteOptions write}) {
  final targets = <FileEntry>[];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  const dateTags = DateTags.all;
  for (final file in files) {
    final value = file.fileModifyDate;
    if (value == null) {
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('DateTimeOriginal'),
        before: _show(file.shootingDate),
        after: tr('跳过：读不到文件的修改时间'),
        problem: true,
      ));
      continue;
    }
    targets.add(file);
    final formatted = formatExifDate(value);
    expected[file.path] = {for (final name in dateTags.names) name: formatted};
    changes.add(ChangeRow(
      file: file.path,
      field: tr('拍摄、创建、修改时间'),
      before: _show(file.shootingDate),
      after: tr('{date}（取自文件修改时间）', {'date': formatDisplayDate(value)}),
    ));
  }
  return OpPlan(
    title: tr('日期取自文件修改时间'),
    commands: [
      ExifCommand(
        title: tr('日期取自文件修改时间'),
        args: [...write.flags, ...dateTags.copyAssignments('FileModifyDate'), ...targets.map((file) => file.path)],
        display: [...write.flags, ...dateTags.copyAssignments('FileModifyDate'), summarizeFiles(targets.map((f) => f.path).toList())],
      ),
    ],
    repair: (paths) => [_retryWithoutThumbnail(write, paths, dateTags.copyAssignments('FileModifyDate'))],
    files: [for (final file in files) file.path],
    targets: targets.map((file) => file.path).toList(),
    changes: changes,
    expected: expected,
  );
}

/// Moves every existing metadata date by the same amount, e.g. "one day
/// back" or "1 year 2 months forward".
///
/// Each file's new dates are worked out here and written as plain values.
/// ExifTool's own shift assignment (`-AllDates+=…`) does the calendar
/// arithmetic for the first file of a command only; the others are moved by
/// the resulting number of seconds. A month on from January 31 is March 2,
/// 31 days; a photo from April 15 is then moved to May 16, where a month is
/// May 15. The time zone and the sub-second part are separate tags and stay
/// as they are, just as they do with ExifTool's shift.
OpPlan shiftDates(
  Iterable<FileEntry> files,
  DateShift shift, {
  required WriteOptions write,
  DateTags dateTags = DateTags.all,
}) {
  final items = <({String path, List<String> assignments})>[];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  final reported = <String>[];
  for (final file in files) {
    reported.add(file.path);
    final present = {for (final name in dateTags.names) if (file.dateOf(name) != null) name: file.dateOf(name)!};
    if (present.isEmpty) {
      changes.add(ChangeRow(
        file: file.path,
        field: tr('日期'),
        before: _show(file.shootingDate),
        after: tr('跳过：文件没有可平移的日期'),
        problem: true,
      ));
      continue;
    }
    final moved = {for (final entry in present.entries) entry.key: shift.apply(entry.value)};
    if (moved.values.any((value) => !isWritableExifYear(value.year))) {
      changes.add(ChangeRow(
        file: file.path,
        field: tr('日期'),
        before: _show(file.shootingDate),
        after: tr('跳过：平移后的日期超出了可写入的年份范围（1–9999）'),
        problem: true,
      ));
      continue;
    }
    final after = {for (final entry in moved.entries) entry.key: formatExifDate(entry.value)};
    items.add((
      path: file.path,
      assignments: [for (final entry in after.entries) '-${entry.key}=${entry.value}'],
    ));
    expected[file.path] = after;
    changes.addAll([
      for (final entry in moved.entries)
        ChangeRow(
          file: file.path,
          field: dateLabel(entry.key),
          before: _show(present[entry.key]),
          after: formatDisplayDate(entry.value),
        ),
    ]);
  }
  final paths = items.map((item) => item.path).toList();
  // The shift as it would be typed; the command that really runs writes each
  // file's new dates as values, which the note below explains.
  final display = [
    ...write.flags,
    shift.assignment(dateTags.isAll ? 'AllDates' : dateTags.names.join('/')),
    summarizeFiles(paths),
  ];
  return OpPlan(
    title: tr('平移日期'),
    commands: [
      ExifCommand(
        title: tr('平移日期'),
        args: _segments(items, write),
        display: display,
      ),
    ],
    repair: (paths) {
      final wanted = paths.toSet();
      final retry = [for (final item in items) if (wanted.contains(item.path)) item];
      return [
        ExifCommand(
          title: tr('移除损坏的缩略图后重试'),
          args: _segments(retry, write, extraFlags: const ['-ThumbnailImage=']),
          display: [
            ...write.flags,
            '-ThumbnailImage=',
            shift.assignment(dateTags.isAll ? 'AllDates' : dateTags.names.join('/')),
            summarizeFiles(retry.map((item) => item.path).toList()),
          ],
        ),
      ];
    },
    files: reported,
    targets: items.map((item) => item.path).toList(),
    changes: changes,
    expected: expected,
    note: items.length < 2
        ? null
        : tr('上面的平移命令相当于对每个文件各执行一次。ExifTool 自己的平移只对一条命令里的第一个文件'
            '按日历计算，其余文件只加减同样的秒数；这里给每个文件分别算出新日期再写入，月末也不会出错。'),
  );
}

/// Gives the files consecutive times: the first one [start], every next one
/// [step] later (notes, command 6, where the step is 10 seconds).
///
/// [setFileModifyTime] and [setFileCreateTime] also move the file system
/// dates, so a renamed or sorted batch keeps a coherent timeline. The
/// creation time is skipped where the system cannot set it.
OpPlan sequenceDates(
  List<FileEntry> files,
  DateTime start,
  Duration step, {
  required WriteOptions write,
  DateTags dateTags = DateTags.all,
  bool setFileModifyTime = false,
  bool setFileCreateTime = false,
  bool? canSetCreationTime,
}) {
  final allowCreationTime = canSetCreationTime ?? WriteOptions.canSetCreationTime;
  final writeCreationTime = setFileCreateTime && allowCreationTime;
  final items = <({String path, List<String> assignments})>[];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  var index = 0;
  for (final file in files) {
    final value = start.add(step * index);
    final formatted = formatExifDate(value);
    final shown = formatDisplayDate(value);
    if (!isWritableExifYear(value.year)) {
      changes.add(ChangeRow(
        file: file.path,
        field: tr('日期'),
        before: _show(file.shootingDate),
        after: tr('跳过：第 {n} 个文件的时间超出了可写入的年份范围', {'n': index + 1}),
        problem: true,
      ));
      index++;
      continue;
    }
    items.add((
      path: file.path,
      assignments: [
        ...dateTags.assignments(formatted),
        if (setFileModifyTime) '-FileModifyDate=$formatted',
        if (writeCreationTime) '-FileCreateDate=$formatted',
      ],
    ));
    final after = <String, Object?>{};
    for (final name in dateTags.names) {
      after[name] = formatted;
    }
    if (setFileModifyTime) after['FileModifyDate'] = formatted;
    if (writeCreationTime) after['FileCreateDate'] = formatted;
    expected[file.path] = after;
    changes.add(ChangeRow(
      file: file.path,
      field: tr('日期（第 {n} 个）', {'n': index + 1}),
      before: _show(file.shootingDate),
      after: shown,
    ));
    if (setFileModifyTime) {
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('FileModifyDate'),
        before: _show(file.fileModifyDate),
        after: shown,
      ));
    }
    if (setFileCreateTime) {
      changes.add(ChangeRow(
        file: file.path,
        field: dateLabel('FileCreateDate'),
        before: _show(file.fileCreateDate),
        after: writeCreationTime ? shown : tr('跳过：当前系统不能设置文件创建时间'),
        problem: !writeCreationTime,
      ));
    }
    index++;
  }
  final paths = items.map((item) => item.path).toList();
  return OpPlan(
    title: tr('按顺序递增时间'),
    commands: [
      ExifCommand(
        title: tr('按顺序递增时间'),
        args: _segments(items, write),
        display: [
          ...write.flags,
          tr('-{tags}=…（第 1 个为 {start}，每个递增 {step} 秒）', {
            'tags': dateTags.isAll ? 'AllDates' : dateTags.names.join('/'),
            'start': formatExifDate(start),
            'step': step.inSeconds,
          }),
          summarizeFiles(paths),
        ],
      ),
    ],
    repair: (retryPaths) {
      final wanted = retryPaths.toSet();
      final retry = [for (final item in items) if (wanted.contains(item.path)) item];
      return [
        ExifCommand(
          title: tr('移除损坏的缩略图后重试'),
          args: _segments(retry, write, extraFlags: const ['-ThumbnailImage=']),
          display: [
            ...write.flags,
            '-ThumbnailImage=',
            tr('-{tags}=…（第 1 个为 {start}，每个递增 {step} 秒）', {
              'tags': dateTags.isAll ? 'AllDates' : dateTags.names.join('/'),
              'start': formatExifDate(start),
              'step': step.inSeconds,
            }),
            summarizeFiles(retry.map((item) => item.path).toList()),
          ],
        ),
      ];
    },
    files: files.map((file) => file.path).toList(),
    targets: paths,
    changes: changes,
    expected: expected,
    fileTimesChanged: setFileModifyTime || writeCreationTime,
  );
}

/// The default rule for getting a date out of a file name: four digits for
/// the year, then month and day, each optionally separated by `-`, `_`, `.`
/// or nothing; the time may follow in the same manner.
final defaultFileNameDatePattern = RegExp(
  r'(\d{4})[-_.]?(\d{1,2})[-_.]?(\d{1,2})(?:[-_. T]?(\d{1,2})[-_.]?(\d{2})?[-_.]?(\d{2})?)?',
);

/// Reads the date out of each file name, e.g. `IMG_20240115_103000.jpg`.
///
/// The first run of digits that forms a valid date wins, so `IMG_001_2024...`
/// is read from the 2024 part and not from `001`. Candidates overlap: after
/// `1234_20` of `DSC_1234_20240115.jpg` turned out not to be a date, the
/// search goes on digit by digit and finds `20240115`.
DateTime? dateFromFileName(String name, RegExp pattern) {
  for (var start = 0; start < name.length; start++) {
    final match = pattern.matchAsPrefix(name, start);
    if (match == null) continue;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.tryParse(match.group(4) ?? '') ?? 0;
    final minute = int.tryParse(match.group(5) ?? '') ?? 0;
    final second = int.tryParse(match.group(6) ?? '') ?? 0;
    if (month < 1 || month > 12 || day < 1 || day > 31) continue;
    if (hour > 23 || minute > 59 || second > 59) continue;
    final value = DateTime(year, month, day, hour, minute, second);
    if (value.year == year && value.month == month && value.day == day) return value;
  }
  return null;
}

/// Takes each file's date from its name.
OpPlan datesFromFileNames(
  Iterable<FileEntry> files, {
  required WriteOptions write,
  RegExp? pattern,
  DateTags dateTags = DateTags.all,
}) {
  final rule = pattern ?? defaultFileNameDatePattern;
  final items = <({String path, List<String> assignments})>[];
  final expected = <String, Map<String, Object?>>{};
  final changes = <ChangeRow>[];
  final reported = <String>[];
  for (final file in files) {
    reported.add(file.path);
    final value = dateFromFileName(file.name, rule);
    if (value == null) {
      changes.add(ChangeRow(
        file: file.path,
        field: tr('日期'),
        before: _show(file.shootingDate),
        after: tr('跳过：文件名里没有可识别的日期'),
        problem: true,
      ));
      continue;
    }
    final formatted = formatExifDate(value);
    items.add((path: file.path, assignments: dateTags.assignments(formatted)));
    expected[file.path] = {for (final name in dateTags.names) name: formatted};
    changes.add(ChangeRow(
      file: file.path,
      field: tr('日期'),
      before: _show(file.shootingDate),
      after: formatDisplayDate(value),
    ));
  }
  return OpPlan(
    title: tr('日期取自文件名'),
    commands: [
      ExifCommand(
        title: tr('日期取自文件名'),
        args: _segments(items, write),
        display: [
          ...write.flags,
          tr('-{tags}=…（每个文件的日期各不相同）', {
            'tags': dateTags.isAll ? 'AllDates' : dateTags.names.join('/'),
          }),
          summarizeFiles(items.map((item) => item.path).toList()),
        ],
      ),
    ],
    repair: (retryPaths) {
      final wanted = retryPaths.toSet();
      final retry = [for (final item in items) if (wanted.contains(item.path)) item];
      return [
        ExifCommand(
          title: tr('移除损坏的缩略图后重试'),
          args: _segments(retry, write, extraFlags: const ['-ThumbnailImage=']),
          display: [
            ...write.flags,
            '-ThumbnailImage=',
            tr('-{tags}=…（每个文件的日期各不相同）', {
              'tags': dateTags.isAll ? 'AllDates' : dateTags.names.join('/'),
            }),
            summarizeFiles(retry.map((item) => item.path).toList()),
          ],
        ),
      ];
    },
    files: reported,
    targets: items.map((item) => item.path).toList(),
    changes: changes,
    expected: expected,
  );
}
