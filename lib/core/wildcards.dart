/// Matches file names against the text typed into the filter box.
///
/// `*` and `?` work as on the command line, so every pattern from the
/// command notes can be typed as is: `IMG_*.jpg`, `DSC_*.jpg`,
/// `IMG_????.jpg`, `*001.jpg`. Several patterns are separated by `;` or
/// `,`. A pattern without wildcards matches names that contain it.
/// Matching ignores case, so `img_*.jpg` finds `IMG_0001.JPG`.
///
/// A name with a space can be typed as it is (`photo 001.jpg`,
/// `photo 001*.jpg`): a space separates two patterns only where both sides
/// have a wildcard, as in `IMG_*.jpg DSC_*.jpg`.
class NameFilter {
  NameFilter._(this._patterns);

  /// Parses [text]; an empty or blank text matches everything.
  factory NameFilter.parse(String text) {
    final patterns = text
        .split(RegExp(r'[;；,，]+'))
        .map((pattern) => pattern.trim())
        .where((pattern) => pattern.isNotEmpty)
        .expand(_expressionsFor);
    return NameFilter._(patterns.toList());
  }

  /// A filter that matches everything.
  factory NameFilter.empty() => NameFilter._(const []);

  final List<RegExp> _patterns;

  bool get isEmpty => _patterns.isEmpty;

  bool matches(String name) =>
      _patterns.isEmpty || _patterns.any((pattern) => pattern.hasMatch(name));

  static bool _hasWildcard(String pattern) => pattern.contains('*') || pattern.contains('?');

  /// The expressions one pattern may stand for: usually one, more where a
  /// space could be between two wildcard patterns.
  static Iterable<RegExp> _expressionsFor(String pattern) sync* {
    if (!_hasWildcard(pattern)) {
      yield _search(pattern);
      return;
    }
    yield _wholeName(pattern);
    for (final word in pattern.split(RegExp(r'\s+'))) {
      if (word != pattern && _hasWildcard(word)) yield _wholeName(word);
    }
  }

  /// A wildcard pattern has to match the whole name.
  static RegExp _wholeName(String pattern) => RegExp('^${_escaped(pattern)}\$', caseSensitive: false);

  /// Plain text is searched for anywhere in the name.
  static RegExp _search(String text) => RegExp(_escaped(text), caseSensitive: false);

  static String _escaped(String pattern) {
    final buffer = StringBuffer();
    for (final rune in pattern.runes) {
      final character = String.fromCharCode(rune);
      buffer.write(switch (character) {
        '*' => '.*',
        '?' => '.',
        _ => RegExp.escape(character),
      });
    }
    return buffer.toString();
  }
}
