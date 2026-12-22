import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/model/file_entry.dart';
import '../../i18n/i18n.dart';
import '../../ops/date_ops.dart';
import '../../ops/plan.dart';
import '../../ops/rename_op.dart' show renameSources;
import '../../state/app_model.dart';
import '../common.dart';
import '../dialogs.dart' show commandStyle;
import '../run_flow.dart';

enum _Mode {
  set,
  syncTimes,
  setWithTimes,
  shift,
  sequence,
  fromFileTime,
  fromName;

  String get title => switch (this) {
        _Mode.set => tr('设置为指定的日期时间'),
        _Mode.syncTimes => tr('文件创建/修改时间跟随拍摄时间'),
        _Mode.setWithTimes => tr('日期和文件时间一起设置'),
        _Mode.shift => tr('平移日期'),
        _Mode.sequence => tr('按顺序递增时间'),
        _Mode.fromFileTime => tr('日期取自文件修改时间'),
        _Mode.fromName => tr('日期取自文件名'),
      };

  /// What it does, in plain words.
  String get detail => switch (this) {
        _Mode.set => tr('把所选的日期标签改成一个值。'),
        _Mode.syncTimes => tr('把文件的创建时间、修改时间改成与所选日期一致，整理照片时最常用。'),
        _Mode.setWithTimes => tr('一次写入日期标签和文件的修改、创建时间，全部是同一个值。'),
        _Mode.shift => tr('把已有的日期整体往前或往后挪，例如“往后 1 个月 2 天”。每个月按日历算，月末也对。'),
        _Mode.sequence => tr('第 1 个文件用起始时间，之后每个文件加一个步长，例如连拍每个加 10 秒。'),
        _Mode.fromFileTime => tr('文件没有拍摄时间、但文件时间是对的：把它写进日期标签。'),
        _Mode.fromName => tr('文件名里有日期时（如 IMG_20240115_103000.jpg），把它写进日期标签。'),
      };

  /// Whether the operation writes the file system dates, which must not be
  /// restored afterwards by the "keep the modification time" option.
  bool get touchesFileTimes => this == syncTimes || this == setWithTimes;

  /// Whether the date tags can be chosen for it.
  bool get choosesTags => this == set || this == shift || this == sequence || this == fromName;
}

/// Changing dates: set, follow another date, shift, number in sequence.
class DateSection extends StatefulWidget {
  const DateSection({super.key, required this.model});

  final AppModel model;

  @override
  State<DateSection> createState() => _DateSectionState();
}

class _DateSectionState extends State<DateSection> {
  _Mode _mode = _Mode.set;
  var _original = true;
  var _create = true;
  var _modify = true;
  var _fileCreate = true;
  var _fileModify = true;
  var _timeZone = false;
  var _backwards = false;
  var _order = 0;
  String _source = 'DateTimeOriginal';

  final _date = TextEditingController();
  final _historyMenu = MenuController();
  final _step = TextEditingController(text: '10');
  final _years = TextEditingController();
  final _months = TextEditingController(text: '1');
  final _days = TextEditingController();
  final _hours = TextEditingController();
  final _minutes = TextEditingController();
  final _seconds = TextEditingController();

  @override
  void dispose() {
    for (final controller in [_date, _step, _years, _months, _days, _hours, _minutes, _seconds]) {
      controller.dispose();
    }
    super.dispose();
  }

  int _amount(TextEditingController controller, String label) {
    final text = controller.text.trim();
    if (text.isEmpty) return 0;
    final value = int.tryParse(text);
    if (value == null || value < 0) throw ArgumentError(tr('{label} 要填一个不小于 0 的整数', {'label': label}));
    return value;
  }

  /// The files in the order the numbering should follow.
  List<FileEntry> _ordered(List<FileEntry> files) => switch (_order) {
        1 => (List.of(files)..sort((a, b) {
            final left = a.dateOriginal, right = b.dateOriginal;
            if (left == null || right == null) return left == right ? 0 : (left == null ? 1 : -1);
            return left.compareTo(right);
          })),
        2 => List.of(files)..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
        _ => files,
      };

  /// The date typed, or the example value when the field is still empty.
  String _dateText() {
    final text = _date.text.trim();
    return text.isEmpty ? '2024:01:15 10:30:00' : text.replaceAll('-', ':');
  }

  String _numberText(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? '0' : text;
  }

  String _shiftText() =>
      '${_numberText(_years)}:${_numberText(_months)}:${_numberText(_days)} '
      '${_numberText(_hours)}:${_numberText(_minutes)}:${_numberText(_seconds)}';

  /// The selected EXIF tags, or `AllDates` for all three.
  List<String> _dateAssignments(String suffix) {
    final names = [
      if (_original) 'DateTimeOriginal',
      if (_create) 'CreateDate',
      if (_modify) 'ModifyDate',
    ];
    if (names.length == 3) return ['-AllDates$suffix'];
    return [for (final name in names.isEmpty ? ['DateTimeOriginal'] : names) '-$name$suffix'];
  }

  String _quoted(List<String> assignments) => assignments.map((assignment) => '"$assignment"').join(' ');

  /// The command the current choices stand for, shown as an example.
  String _command(_Mode mode) {
    final stamp = _dateText();
    switch (mode) {
      case _Mode.set:
        return 'exiftool ${_quoted([
              ..._dateAssignments('=$stamp'),
              if (_timeZone) ...[
                if (_original) '-OffsetTimeOriginal=+08:00',
                if (_create) '-OffsetTimeDigitized=+08:00',
                if (_modify) '-OffsetTime=+08:00',
              ],
            ])} *.jpg -overwrite_original';
      case _Mode.setWithTimes:
        return 'exiftool ${_quoted([
              ..._dateAssignments('=$stamp'),
              '-FileCreateDate=$stamp',
              '-FileModifyDate=$stamp',
            ])} *.jpg -overwrite_original';
      case _Mode.syncTimes:
        return 'exiftool "-FileCreateDate<$_source" "-FileModifyDate<$_source" *.jpg -overwrite_original';
      case _Mode.shift:
        final sign = _backwards ? '-=' : '+=';
        return 'exiftool ${_quoted(_dateAssignments('$sign${_shiftText()}'))} *.jpg';
      case _Mode.sequence:
        final step = int.tryParse(_step.text.trim()) ?? 10;
        final expression = r'${filesequence;$_*=' '$step}';
        return 'exiftool ${_quoted([
              ..._dateAssignments('+<0:0:$expression'),
              if (_fileCreate) '-FileCreateDate+<0:0:$expression',
              if (_fileModify) '-FileModifyDate+<0:0:$expression',
            ])} *.jpg';
      case _Mode.fromFileTime:
        return 'exiftool ${_quoted(_dateAssignments('<FileModifyDate'))} *.jpg';
      case _Mode.fromName:
        return 'exiftool ${_quoted(_dateAssignments('<Filename'))} *.jpg';
    }
  }

  Future<OpPlan?> _plan() async {
    final model = widget.model;
    final files = model.selectedEntries;
    if (files.isEmpty) throw ArgumentError(tr('请先在列表里选择文件'));
    final tags = DateTags(dateOriginal: _original, createDate: _create, modifyDate: _modify);
    final sequenceWritesFileTimes = _mode == _Mode.sequence && (_fileCreate || _fileModify);
    if (_mode.choosesTags && tags.isNone && !sequenceWritesFileTimes) {
      throw ArgumentError(tr('至少选一个要写入的日期'));
    }
    final write = model.writeOptions(
      touchesFileTimes: _mode.touchesFileTimes || sequenceWritesFileTimes,
    );
    switch (_mode) {
      case _Mode.set:
      case _Mode.setWithTimes:
        final value = tryParseUserDate(_date.text);
        if (value == null) throw ArgumentError(tr('日期和时间认不出来，请写成 2024-01-15 10:30:00 这样的形式'));
        _rememberDate(value);
        final withTimes = _mode == _Mode.setWithTimes;
        return setDates(
          files,
          value,
          dateTags: tags,
          write: write,
          withTimeZoneOffset: _timeZone,
          setFileModifyTime: withTimes,
          setFileCreateTime: withTimes,
        );
      case _Mode.syncTimes:
        return syncFileTimesFromExif(files, write: write, sourceTag: _source);
      case _Mode.shift:
        final shift = DateShift(
          years: _amount(_years, tr('年')),
          months: _amount(_months, tr('月')),
          days: _amount(_days, tr('天')),
          hours: _amount(_hours, tr('小时')),
          minutes: _amount(_minutes, tr('分钟')),
          seconds: _amount(_seconds, tr('秒')),
          backwards: _backwards,
        );
        if (shift.isZero) throw ArgumentError(tr('请填写要平移多少'));
        return shiftDates(files, shift, write: write, dateTags: tags);
      case _Mode.sequence:
        final start = tryParseUserDate(_date.text);
        if (start == null) throw ArgumentError(tr('起始时间认不出来，请写成 2024-01-15 10:30:00 这样的形式'));
        _rememberDate(start);
        final step = int.tryParse(_step.text.trim());
        if (step == null) throw ArgumentError(tr('递增的秒数要填一个整数，可以是负数'));
        return sequenceDates(
          _ordered(files),
          start,
          Duration(seconds: step),
          write: write,
          dateTags: tags,
          setFileModifyTime: _fileModify,
          setFileCreateTime: _fileCreate,
        );
      case _Mode.fromFileTime:
        return copyFileTimeToExif(files, write: write);
      case _Mode.fromName:
        return datesFromFileNames(files, write: write, dateTags: tags);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final model = widget.model;
    final mode = _mode;
    return ActionPage(children: [
      SectionCard(
        title: tr('要做什么'),
        icon: Icons.schedule,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<_Mode>(
              initialValue: mode,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(),
              items: [
                for (final value in _Mode.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(value.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _mode = value!),
            ),
            const SizedBox(height: 6),
            Hint(mode.detail),
            const SizedBox(height: 4),
            ListenableBuilder(
              listenable: Listenable.merge([
                _date, _step, _years, _months, _days, _hours, _minutes, _seconds,
              ]),
              builder: (context, _) => Text(_command(mode), style: commandStyle),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SectionCard(title: tr('参数'), child: _parameters(theme)),
      const SizedBox(height: 12),
      ListenableBuilder(
        listenable: model,
        builder: (context, _) => FilledButton.icon(
          onPressed: model.selectedCount == 0 || model.busy ? null : () => launchPlan(context, model, _plan),
          icon: const Icon(Icons.preview_outlined, size: 19),
          label: Text(tr('预览变更…')),
        ),
      ),
      const SizedBox(height: 4),
      Hint(tr('预览会列出每个文件从什么变成什么；确认之后才真正写入，写完再回读核对。')),
    ]);
  }

  void _rememberDate(DateTime value) {
    final text = formatDisplayDate(value);
    final recent = widget.model.settings.recentDateTimes;
    if (recent.isNotEmpty && recent.first == text) return;
    widget.model.updateSettings((settings) => settings.recentDateTimes = [
          text,
          ...recent.where((item) => item != text),
        ].take(5).toList());
    if (mounted) setState(() {});
  }

  Widget _dateRow(String label, {bool clear = false}) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          DateTimeField(controller: _date, label: tr(label), width: 200),
          TextButton(
            onPressed: () => _date.text = formatDisplayDate(DateTime.now()),
            child: Text(tr('现在')),
          ),
          _historyButton(),
          if (clear)
            TextButton(
              onPressed: () {
                _date.clear();
                setState(() => _timeZone = false);
              },
              child: Text(tr('清除')),
            ),
        ],
      );

  Widget _historyButton() => MenuAnchor(
        controller: _historyMenu,
        menuChildren: [
          if (widget.model.settings.recentDateTimes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(tr('暂无历史记录')),
            )
          else
            for (final value in widget.model.settings.recentDateTimes.take(5))
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () {
                        _date.text = value;
                        _historyMenu.close();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Text(value),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: tr('复制'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: value));
                        if (mounted) showCopied(context);
                      },
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
        ],
        builder: (context, controller, _) => TextButton(
          onPressed: () {
            final value = tryParseUserDate(_date.text);
            if (value != null) _rememberDate(value);
            controller.isOpen ? controller.close() : controller.open();
          },
          child: Text(tr('历史')),
        ),
      );

  /// What the selected operation needs to know, and, where it applies,
  /// which of the date tags to write.
  Widget _parameters(ThemeData theme) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ..._controls(theme),
          if (_mode.choosesTags) ...[const Divider(height: 17), _tagChoices(theme)],
        ],
      );

  List<Widget> _controls(ThemeData theme) => switch (_mode) {
        _Mode.set => [
            _dateRow('改为', clear: true),
            _check(tr('同时写入时区偏移（OffsetTime）'), _timeZone, (value) => _timeZone = value),
            Hint(tr('只写日期不写时间时，时间部分按 00:00:00。')),
          ],
        _Mode.setWithTimes => [
            _dateRow('全部改为'),
            const SizedBox(height: 4),
            Hint(tr('Linux 不能设置文件的创建时间，那里只改修改时间，预览里会注明。')),
          ],
        _Mode.syncTimes => [
            LabeledField(
              label: tr('跟随哪个'),
              child: DropdownButtonFormField<String>(
                initialValue: _source,
                isDense: true,
                isExpanded: true,
                items: [
                  for (final (tag, label) in renameSources())
                    DropdownMenuItem(value: tag, child: Text(label)),
                ],
                onChanged: (value) => setState(() => _source = value!),
              ),
            ),
            const SizedBox(height: 6),
            Hint(tr('没有这个日期的文件会被跳过，不会改动。')),
          ],
        _Mode.shift => [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: true, label: Text(tr('往后（+）'))),
                ButtonSegment(value: false, label: Text(tr('往前（−）'))),
              ],
              selected: {!_backwards},
              onSelectionChanged: (selection) => setState(() => _backwards = !selection.first),
            ),
            // Room for the labels of the fields below, which stand half
            // over their top edge once they have a value.
            const SizedBox(height: 18),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                NumberField(label: tr('年'), controller: _years, width: 72),
                NumberField(label: tr('月'), controller: _months, width: 72),
                NumberField(label: tr('天'), controller: _days, width: 72),
                NumberField(label: tr('小时'), controller: _hours, width: 72),
                NumberField(label: tr('分'), controller: _minutes, width: 72),
                NumberField(label: tr('秒'), controller: _seconds, width: 72),
              ],
            ),
            const SizedBox(height: 6),
            Hint(
              tr('各项分别相加：1 月 31 日往后 1 个月是 3 月 2 日，再过 1 天是 3 月 3 日。\n'
                  '每个文件的新日期都按日历单独计算；时区和毫秒部分保持不变。'),
            ),
          ],
        _Mode.sequence => [
            _dateRow('第 1 个文件的时间'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NumberField(label: tr('每个递增（秒）'), controller: _step, width: 150),
                LabeledField(
                  label: tr('顺序'),
                  labelWidth: 36,
                  width: 170,
                  child: DropdownButtonFormField<int>(
                    initialValue: _order,
                    isDense: true,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(value: 0, child: Text(tr('列表里的顺序'))),
                      DropdownMenuItem(value: 1, child: Text(tr('按拍摄时间'))),
                      DropdownMenuItem(value: 2, child: Text(tr('按文件名'))),
                    ],
                    onChanged: (value) => setState(() => _order = value ?? 0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Hint(
              tr('相当于命令行里让时间按文件序号递增的写法，\n这里直接给每个文件算出目标时间再写入。步长可以是负数。'),
            ),
          ],
        _Mode.fromFileTime => [
            Hint(tr('所选文件的三个日期标签都改为各自的文件修改时间。')),
          ],
        _Mode.fromName => [
            Hint(
              tr('认不出的文件名会被跳过，预览里会列出原因。\n支持 20240115、2024-01-15、2024_01_15，后面可跟时分秒。'),
            ),
          ],
      };

  /// Which of the date tags are written, with the file system dates for the
  /// operations that can move them one file at a time.
  Widget _tagChoices(ThemeData theme) => Wrap(
        spacing: 14,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Tooltip(
            message: tr('三个一起改相当于命令行里的 -AllDates。'),
            child: Text(tr('写哪些日期'), style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.onSurfaceVariant)),
          ),
          _check(dateLabel('DateTimeOriginal'), _original, (value) => _original = value),
          _check(dateLabel('CreateDate'), _create, (value) => _create = value),
          _check(dateLabel('ModifyDate'), _modify, (value) => _modify = value),
          if (_mode == _Mode.sequence) ...[
            _check(dateLabel('FileCreateDate'), _fileCreate, (value) => _fileCreate = value),
            _check(dateLabel('FileModifyDate'), _fileModify, (value) => _fileModify = value),
          ],
        ],
      );

  /// A checkbox with its text, the whole of it clickable. Small on purpose:
  /// the text is part of the target, so the box itself need not be.
  Widget _check(String label, bool value, ValueChanged<bool> onChanged) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => setState(() => onChanged(!value)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: value,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              onChanged: (checked) => setState(() => onChanged(checked ?? false)),
            ),
            Text(label, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
