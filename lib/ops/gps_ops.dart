import '../core/command.dart';
import '../i18n/i18n.dart';
import 'plan.dart';
import 'write_options.dart';

/// Writes one position to every selected file.
///
/// ExifTool takes latitude and longitude as positive numbers plus a separate
/// north/south and east/west reference. It does not work out the reference
/// from a negative number (the sign is simply dropped) and it accepts
/// latitudes of 99 degrees, so both are checked here.
OpPlan setGps(
  List<String> files,
  double latitude,
  double longitude, {
  double? altitude,
  required WriteOptions write,
}) {
  final latitudeProblem = latitude.isNaN || latitude.abs() > 90;
  final longitudeProblem = longitude.isNaN || longitude.abs() > 180;
  if (latitudeProblem || longitudeProblem) {
    throw ArgumentError(
      latitudeProblem ? tr('纬度必须在 -90 到 90 之间') : tr('经度必须在 -180 到 180 之间'),
    );
  }
  if (altitude != null && (altitude.isNaN || altitude.abs() > 100000)) {
    throw ArgumentError(tr('海拔必须是 -100000 到 100000 之间的米数'));
  }
  // Six decimals of a degree are about a tenth of a metre.
  String number(double value) => value.abs().toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
  final args = [
    ...write.flags,
    '-GPSLatitude=${number(latitude)}',
    '-GPSLatitudeRef=${latitude < 0 ? 'S' : 'N'}',
    '-GPSLongitude=${number(longitude)}',
    '-GPSLongitudeRef=${longitude < 0 ? 'W' : 'E'}',
    if (altitude != null) ...[
      '-GPSAltitude=${number(altitude)}',
      '-GPSAltitudeRef=${altitude < 0 ? 'below sea level' : 'above sea level'}',
    ],
    ...files,
  ];
  final text = tr('{lat}° {ns}, {lon}° {ew}', {
        'lat': latitude.abs().toStringAsFixed(6),
        'ns': latitude < 0 ? tr('南纬') : tr('北纬'),
        'lon': longitude.abs().toStringAsFixed(6),
        'ew': longitude < 0 ? tr('西经') : tr('东经'),
      }) +
      (altitude == null ? '' : tr('，海拔 {alt} 米', {'alt': altitude.toStringAsFixed(1)}));
  final expected = <String, Object?>{
    'GPSLatitude': latitude.abs(),
    'GPSLongitude': longitude.abs(),
    if (altitude != null) 'GPSAltitude': altitude.abs(),
  };
  return OpPlan(
    title: tr('写入位置'),
    commands: [
      ExifCommand(
        title: tr('写入位置'),
        args: args,
        display: [...args.take(args.length - files.length), summarizeFiles(files)],
      ),
    ],
    files: List.of(files),
    changes: [
      for (final file in files)
        ChangeRow(file: file, field: tr('位置'), before: tr('（见执行结果）'), after: text),
    ],
    expected: {for (final file in files) file: Map.of(expected)},
  );
}

/// Removes the position from every selected file.
OpPlan clearGps(List<String> files, WriteOptions write) {
  final args = [...write.flags, '-GPS:all=', ...files];
  return OpPlan(
    title: tr('清除位置'),
    commands: [
      ExifCommand(
        title: tr('清除位置'),
        args: args,
        display: [...args.take(args.length - files.length), summarizeFiles(files)],
      ),
    ],
    files: List.of(files),
    changes: [
      for (final file in files)
        ChangeRow(file: file, field: tr('位置'), before: tr('（见执行结果）'), after: tr('删除')),
    ],
    expected: {
      for (final file in files)
        file: {'GPSLatitude': null, 'GPSLongitude': null},
    },
  );
}
