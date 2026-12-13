import 'dart:io';

import '../i18n/i18n.dart';

/// An error as one line of text for the user.
String describeError(Object error) => switch (error) {
      ArgumentError _ => error.message?.toString() ?? error.name ?? tr('参数错误'),
      FileSystemException _ => '${error.message}${error.path == null ? '' : '：${error.path}'}',
      ProcessException _ => '${error.message}（${error.executable}）',
      FormatException _ => error.message,
      _ => error.toString(),
    };
