import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../i18n/i18n.dart';
import '../../ops/extract_op.dart';
import '../../ops/gps_ops.dart';
import '../../ops/plan.dart';
import '../../state/app_model.dart';
import '../common.dart';
import '../pickers.dart';
import '../run_flow.dart';
/// Thumbnails and preview images stored inside files, and the position.
class MediaSection extends StatefulWidget {
  const MediaSection({super.key, required this.model});

  final AppModel model;

  @override
  State<MediaSection> createState() => _MediaSectionState();
}

class _MediaSectionState extends State<MediaSection> {
  var _thumbnail = true;
  var _preview = false;
  final _output = TextEditingController();

  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _altitude = TextEditingController();

  @override
  void dispose() {
    _output.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _altitude.dispose();
    super.dispose();
  }

  List<String> _selected() {
    final files = widget.model.selectedEntries.map((entry) => entry.path).toList();
    if (files.isEmpty) throw ArgumentError(tr('请先在列表里选择文件'));
    return files;
  }

  Future<OpPlan?> _extractPlan() async {
    if (!_thumbnail && !_preview) throw ArgumentError(tr('至少选一种要提取的图片'));
    var output = _output.text.trim();
    if (output.isEmpty) {
      // Next to the files by default, in a folder of its own, so that the
      // images never get mixed up with the files they come from.
      final first = _selected().first;
      output = p.join(p.dirname(first), tr('内嵌图片'));
    }
    return extractImages(_selected(), output, thumbnail: _thumbnail, largePreview: _preview);
  }

  Future<void> _pickOutput() async {
    final folder = await pickFolder();
    if (folder != null && mounted) setState(() => _output.text = folder);
  }

  Future<OpPlan?> _gpsPlan() async {
    final latitude = double.tryParse(_latitude.text.trim());
    final longitude = double.tryParse(_longitude.text.trim());
    if (latitude == null || longitude == null) {
      throw ArgumentError(tr('纬度和经度都要填数字，例如 39.9042 和 116.4074'));
    }
    final altitudeText = _altitude.text.trim();
    return setGps(
      _selected(),
      latitude,
      longitude,
      altitude: altitudeText.isEmpty ? null : double.tryParse(altitudeText),
      write: widget.model.writeOptions(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final model = widget.model;
    final check = theme.copyWith(visualDensity: VisualDensity.compact);
    return ActionPage(children: [
      SectionCard(
        title: tr('提取内嵌的缩略图和预览图'),
        subtitle: tr('相机在 RAW、HEIF 和 JPEG 文件里存了小图，可以把它们另存为 JPEG。'),
        command: 'exiftool -b -ThumbnailImage -w! %f_thumb.jpg *.jpg',
        icon: Icons.photo_size_select_actual_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Theme(
              data: check,
              child: Wrap(
                spacing: 10,
                children: [
                  FilterChip(
                    label: Text(tr('缩略图（小）')),
                    selected: _thumbnail,
                    onSelected: (value) => setState(() => _thumbnail = value),
                  ),
                  FilterChip(
                    label: Text(tr('预览图（大，多为 RAW）')),
                    selected: _preview,
                    onSelected: (value) => setState(() => _preview = value),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _output,
                    decoration: InputDecoration(
                      labelText: tr('存到哪里'),
                      hintText: tr('留空：文件所在文件夹里的“内嵌图片”'),
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(tooltip: tr('选择文件夹'), onPressed: _pickOutput, icon: const Icon(Icons.folder_open, size: 19)),
              ],
            ),
            const SizedBox(height: 6),
            Hint(tr('文件名是“原文件名_thumb.jpg”或“_preview.jpg”；同名文件会被覆盖。\n没有内嵌图片的文件会在结果里标出来。')),
            const SizedBox(height: 8),
            _go(context, model, _extractPlan, tr('预览…')),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SectionCard(
        title: tr('写入位置（GPS）'),
        subtitle: tr('给所选文件写上经纬度，地图软件就能显示拍摄地点。'),
        command: 'exiftool -GPSLatitude=39.9042 -GPSLatitudeRef=N -GPSLongitude=116.4074 -GPSLongitudeRef=E *.jpg',
        icon: Icons.place_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                SizedBox(width: 150, child: _coordinate(tr('纬度'), _latitude, '39.9042')),
                SizedBox(width: 150, child: _coordinate(tr('经度'), _longitude, '116.4074')),
                SizedBox(width: 150, child: TextField(
                  controller: _altitude,
                  keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                  decoration: InputDecoration(labelText: tr('海拔（米）'), isDense: true),
                )),
              ],
            ),
            const SizedBox(height: 6),
            Hint(tr('南纬、西经用负数，海拔可以留空。纬度在 −90 到 90 之间，经度在 −180 到 180 之间。')),
            const SizedBox(height: 8),
            // Both buttons follow the selection: this is rebuilt whenever
            // the model changes.
            ListenableBuilder(
              listenable: model,
              builder: (context, _) => Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: model.selectedCount == 0 || model.busy ? null : () => launchPlan(context, model, _gpsPlan),
                    icon: const Icon(Icons.preview_outlined, size: 19),
                    label: Text(tr('预览写入位置…')),
                  ),
                  OutlinedButton(
                    onPressed: model.selectedCount == 0 || model.busy
                        ? null
                        : () => launchPlan(context, model, () async => clearGps(_selected(), model.writeOptions())),
                    child: Text(tr('清除位置信息…')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _coordinate(String label, TextEditingController controller, String hint) => TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        decoration: InputDecoration(labelText: label, hintText: hint, isDense: true),
      );

  Widget _go(BuildContext context, AppModel model, Future<OpPlan?> Function() plan, String label) =>
      ListenableBuilder(
        listenable: model,
        builder: (context, _) => FilledButton.tonalIcon(
          onPressed: model.selectedCount == 0 || model.busy ? null : () => launchPlan(context, model, plan),
          icon: const Icon(Icons.preview_outlined, size: 19),
          label: Text(label),
        ),
      );
}
