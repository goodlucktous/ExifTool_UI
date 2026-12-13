import 'dart:io';

import 'english.dart';

/// The language of the interface, as chosen in the settings.
enum AppLanguage {
  system('system'),
  chinese('zh'),
  english('en');

  const AppLanguage(this.code);

  final String code;

  static AppLanguage fromCode(String? code) =>
      values.firstWhere((value) => value.code == code, orElse: () => system);
}

/// The language the interface is drawn in: `zh` or `en`.
///
/// Chinese until the settings have been read, so that text built before the
/// window exists has a language, and so that code tested without a window
/// always sees the same one.
String _code = 'zh';

/// The platform language seen when the settings were read; the system choice
/// keeps using it, so a later settings change cannot pick another one.
String? _systemLocale;

String get languageCode => _code;

bool get isEnglish => _code == 'en';

/// Applies [language]. `system` takes the platform's own language; only
/// Chinese and English exist, anything else gets Chinese.
void applyLanguage(AppLanguage language, {String? systemLocale}) {
  if (systemLocale != null) _systemLocale = systemLocale;
  final locale = (_systemLocale ?? Platform.localeName).toLowerCase();
  _code = switch (language) {
    AppLanguage.chinese => 'zh',
    AppLanguage.english => 'en',
    AppLanguage.system => locale.startsWith('en') ? 'en' : 'zh',
  };
}

/// The text of [chinese] in the current language.
///
/// The Chinese text as written in the code is also the key of the English
/// table, so a text that has no translation there simply stays Chinese.
/// Placeholders are written as `{name}` and filled from [arguments].
String tr(String chinese, [Map<String, Object?>? arguments]) {
  var text = _code == 'en' ? (english[chinese] ?? chinese) : chinese;
  if (arguments != null) {
    for (final entry in arguments.entries) {
      text = text.replaceAll('{${entry.key}}', '${entry.value}');
    }
  }
  return text;
}
