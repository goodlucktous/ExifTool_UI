/// Orders file names the way people read them: by the name without the
/// extension first, then by the extension.
///
/// So `20240115_103000.jpg` comes before `20240115_103000-2.jpg`, where a
/// plain character comparison would put the `-` files first because `-`
/// precedes `.`.
int compareFileNames(String a, String b) {
  final order = compareNamesNatural(_stem(a), _stem(b));
  return order != 0 ? order : compareNamesNatural(_extension(a), _extension(b));
}

/// `photo.jpg` → `photo`; `.hidden` stays `.hidden`, like everywhere in Dart.
String _stem(String name) {
  final extension = _extension(name);
  return extension.isEmpty ? name : name.substring(0, name.length - extension.length);
}

String _extension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(dot) : '';
}

/// Compares text as people expect it to be ordered: by the characters, but
/// runs of digits by their value, so `IMG_2` comes before `IMG_10`. Letter
/// case does not matter.
int compareNamesNatural(String a, String b) {
  final left = _parts(a), right = _parts(b);
  final length = left.length < right.length ? left.length : right.length;
  for (var index = 0; index < length; index++) {
    final order = _comparePart(left[index], right[index]);
    if (order != 0) return order;
  }
  return left.length.compareTo(right.length);
}

/// Splits into runs of digits and runs of other characters: `IMG_10a` →
/// `IMG_`, `10`, `a`.
List<String> _parts(String text) => RegExp(r'\d+|\D+')
    .allMatches(text)
    .map((match) => match[0]!)
    .toList();

int _comparePart(String a, String b) {
  final aDigits = _digits.hasMatch(a), bDigits = _digits.hasMatch(b);
  if (aDigits && bDigits) {
    // Without leading zeros, so that `007` and `7` are equal in value;
    // the shorter number is the smaller one.
    final left = a.replaceFirst(RegExp(r'^0+'), '');
    final right = b.replaceFirst(RegExp(r'^0+'), '');
    if (left.length != right.length) return left.length.compareTo(right.length);
    final order = left.compareTo(right);
    if (order != 0) return order;
    return a.length.compareTo(b.length);
  }
  if (aDigits != bDigits) return aDigits ? -1 : 1;
  final order = a.toLowerCase().compareTo(b.toLowerCase());
  return order != 0 ? order : a.compareTo(b);
}

final _digits = RegExp(r'^\d+$');
