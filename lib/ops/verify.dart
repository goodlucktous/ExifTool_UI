import '../i18n/i18n.dart';

/// Brings an ExifTool value and an expected value into a comparable form.
///
/// Both sides become text. Numbers are compared as numbers, so `4` and `4.0`
/// match; lists are joined with `, `; and a file date ExifTool reports with
/// its time zone (`2024:01:15 10:30:00+08:00`) matches the same date without.
bool valueMatches(Object? actual, Object? expected) {
  if (expected == null) return actual == null;
  final actualText = describeValueOrNull(actual);
  if (actualText == null) return false;
  final expectedText = expected.toString().trim();
  if (actualText == expectedText) return true;
  final actualNumber = num.tryParse(actualText);
  final expectedNumber = num.tryParse(expectedText);
  if (actualNumber != null && expectedNumber != null) {
    return (actualNumber - expectedNumber).abs() < 1e-9;
  }
  if (actualText.startsWith(expectedText) &&
      RegExp(r'^[+-]\d{2}:\d{2}$').hasMatch(actualText.substring(expectedText.length))) {
    return true;
  }
  // The same list in another spelling: "a, b" against "a,b".
  final separators = RegExp(r'[\s,;]+');
  return actualText.replaceAll(separators, '') == expectedText.replaceAll(separators, '');
}

String? describeValueOrNull(Object? value) {
  if (value == null) return null;
  if (value is List) {
    return value.map(describeValueOrNull).where((item) => item != null && item.isNotEmpty).join(', ');
  }
  return value.toString().trim();
}

/// A tag value for a message.
String describeValue(Object? value) => describeValueOrNull(value) ?? tr('（无）');

/// The label of a tag where there is one.
String tagLabel(String tag) => switch (tag) {
  'DateTimeOriginal' => tr('拍摄时间'),
  'CreateDate' => tr('EXIF 创建时间'),
  'ModifyDate' => tr('EXIF 修改时间'),
  'FileModifyDate' => tr('文件修改时间'),
  'FileCreateDate' => tr('文件创建时间'),
  'GPSLatitude' => tr('纬度'),
  'GPSLongitude' => tr('经度'),
  'GPSAltitude' => tr('海拔'),
  _ => tag,
};
