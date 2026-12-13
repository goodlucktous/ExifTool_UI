import 'package:material_ui/material_ui.dart';

import '../core/exiftool_locator.dart';
import '../core/settings_store.dart';
import '../i18n/i18n.dart';
import '../ops/rename_op.dart';
import '../state/app_model.dart';
import 'common.dart';
import 'pickers.dart';

Future<void> showSettingsDialog(BuildContext context, AppModel model) =>
    showDialog<void>(context: context, builder: (_) => _SettingsDialog(model: model));

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({required this.model});

  final AppModel model;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late final TextEditingController _exiftool;
  late final TextEditingController _renameFormat;
  late String _theme;
  late String _language;
  late bool _overwrite;
  late bool _preserve;
  late bool _recursive;
  late bool _allTypes;
  var _testing = false;
  String? _testResult;
  bool? _testOk;
  String? _formatProblem;

  @override
  void initState() {
    super.initState();
    final settings = widget.model.settings;
    _exiftool = TextEditingController(text: settings.exiftoolPath ?? '');
    _renameFormat = TextEditingController(text: settings.renameFormat);
    _theme = settings.themeMode;
    _language = settings.languageMode;
    _overwrite = settings.overwriteOriginal;
    _preserve = settings.preserveModifyTime;
    _recursive = settings.recursiveScan;
    _allTypes = settings.includeAllTypes;
  }

  @override
  void dispose() {
    _exiftool.dispose();
    _renameFormat.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final paths = await pickFiles();
    if (paths.isNotEmpty && mounted) setState(() => _exiftool.text = paths.first);
  }

  /// Starts what was typed with `-ver` and says what answered.
  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
      _testOk = null;
    });
    final typed = _exiftool.text.trim();
    final location = await ExifToolLocator().locate(
      configuredPath: typed.isEmpty ? null : typed,
      searchRoots: AppModel.defaultSearchRoots(),
    );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = location != null;
      _testResult = location == null
          ? tr('找不到能运行的 ExifTool。请填 exiftool.exe 的完整路径。')
          : tr('可以用：{where}（版本 {version}）', {
              'where': location.description,
              'version': location.version,
            });
    });
  }

  Future<void> _save() async {
    final problem = validateRenameFormat(_renameFormat.text);
    if (problem != null) {
      setState(() => _formatProblem = problem);
      return;
    }
    final model = widget.model;
    final typed = _exiftool.text.trim();
    final path = typed.isEmpty ? null : typed;
    final pathChanged = path != model.settings.exiftoolPath;
    model.updateSettings((settings) {
      settings.exiftoolPath = path;
      settings.renameFormat = _renameFormat.text.trim();
      settings.themeMode = _theme;
      settings.languageMode = _language;
      settings.overwriteOriginal = _overwrite;
      settings.preserveModifyTime = _preserve;
      settings.recursiveScan = _recursive;
      settings.includeAllTypes = _allTypes;
    });
    if (pathChanged || model.exiftool == null) await model.locateExifTool();
    if (mounted) Navigator.of(context).pop();
  }

  /// The heading of a part of the settings. The room below it is for the
  /// label of a text field, which stands half over the field's top edge.
  Widget _title(BuildContext context, String text, {IconData? icon}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: theme.colorScheme.primary),
            const SizedBox(width: 7),
          ],
          Text(text, style: theme.textTheme.titleSmall),
        ],
      ),
    );
  }

  Widget _switch(BuildContext context, String title, String detail, bool value, ValueChanged<bool> onChanged) =>
      CheckboxListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        controlAffinity: ListTileControlAffinity.leading,
        // Small on purpose: the whole line is the target.
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        value: value,
        onChanged: (checked) => setState(() => onChanged(checked ?? false)),
        title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
        subtitle: Text(
          detail,
          style: Theme.of(context).textTheme.bodySmall?.apply(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final model = widget.model;
    final detail = theme.textTheme.bodySmall?.apply(color: scheme.onSurfaceVariant);
    return AlertDialog(
      title: Text(tr('设置')),
      contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 4),
      content: SizedBox(
        width: 580,
        child: ScrollArea(
          builder: (context, scroll) => Scrollbar(
            controller: scroll,
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _title(context, 'ExifTool', icon: Icons.terminal),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _exiftool,
                          style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                          decoration: InputDecoration(
                            labelText: tr('exiftool 的路径'),
                            hintText: tr('留空：自动在程序旁边和 PATH 里找'),
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('选择 exiftool.exe'),
                        onPressed: _browse,
                        icon: const Icon(Icons.folder_open, size: 19),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: _testing ? null : _test,
                        icon: const Icon(Icons.play_arrow_outlined, size: 17),
                        label: Text(_testing ? tr('正在测试…') : tr('测试这个路径')),
                      ),
                      const SizedBox(width: 4),
                      TextButton(onPressed: () => setState(() => _exiftool.clear()), child: Text(tr('清除'))),
                    ],
                  ),
                  if (_testResult != null)
                    Text(
                      _testResult!,
                      style: detail?.copyWith(color: _testOk == true ? scheme.primary : scheme.error),
                    )
                  else
                    Text(
                      model.exiftoolDescription ?? model.exiftoolProblem ?? '',
                      style: detail,
                    ),
                  const Divider(),
                  _title(context, tr('写入'), icon: Icons.edit_outlined),
                  _switch(
                    context,
                    tr('默认直接覆盖，不保留备份'),
                    tr('留一份 <文件名>_original 很稳妥，但会占空间。关闭后默认留备份。'),
                    _overwrite,
                    (value) => _overwrite = value,
                  ),
                  _switch(
                    context,
                    tr('写入后保留文件的修改时间'),
                    tr('适合在意“文件是什么时候改的”的场景；专门设置文件时间的操作不受影响。'),
                    _preserve,
                    (value) => _preserve = value,
                  ),
                  _title(context, tr('列表'), icon: Icons.list),
                  _switch(context, tr('打开文件夹时包含子文件夹'), '', _recursive, (value) => _recursive = value),
                  _switch(
                    context,
                    tr('列出所有类型的文件'),
                    tr('默认只列照片、视频等媒体文件。'),
                    _allTypes,
                    (value) => _allTypes = value,
                  ),
                  _title(context, tr('重命名'), icon: Icons.drive_file_rename_outline),
                  TextField(
                    controller: _renameFormat,
                    style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                    decoration: InputDecoration(
                      labelText: tr('默认的文件名格式'),
                      hintText: Settings.defaultRenameFormat,
                      helperText: tr('图片前缀 IMG_，视频自动改用 VID_'),
                      isDense: true,
                      errorText: _formatProblem,
                    ),
                    onChanged: (_) => setState(() => _formatProblem = null),
                  ),
                  _title(context, tr('外观'), icon: Icons.palette_outlined),
                  RadioGroup<String>(
                    groupValue: _theme,
                    onChanged: (value) => setState(() => _theme = value!),
                    child: Column(
                      children: [
                        for (final (mode, label) in [
                          ('system', tr('跟随系统')),
                          ('light', tr('浅色')),
                          ('dark', tr('深色')),
                        ])
                          RadioListTile<String>(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            value: mode,
                            title: Text(label, style: theme.textTheme.bodyMedium),
                          ),
                      ],
                    ),
                  ),
                  _title(context, tr('语言'), icon: Icons.translate),
                  RadioGroup<String>(
                    groupValue: _language,
                    onChanged: (value) => setState(() => _language = value!),
                    child: Column(
                      children: [
                        for (final (mode, label) in [
                          ('system', tr('跟随系统')),
                          ('zh', '中文'),
                          ('en', 'English'),
                        ])
                          RadioListTile<String>(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            value: mode,
                            title: Text(label, style: theme.textTheme.bodyMedium),
                          ),
                      ],
                    ),
                  ),
                  // Room for the scrollbar at the end, and between the last
                  // control and the buttons.
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('取消'))),
        FilledButton(onPressed: _save, child: Text(tr('保存'))),
      ],
    );
  }
}
