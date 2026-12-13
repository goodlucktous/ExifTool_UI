import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'core/startup_log.dart';
import 'i18n/i18n.dart';
import 'state/app_model.dart';
import 'ui/app_theme.dart';
import 'ui/home_screen.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  // A start that never draws its first frame shows a white window and says
  // nothing else. With EXIFTOOL_UI_STARTUP_LOG set, every stage of the start
  // is written down, and so is anything that goes wrong.
  final log = StartupLog();
  try {
    final model = AppModel();
    await model.load();
    log.mark('设置和 ExifTool 已就绪');
    // A folder or files named on the command line, as when they are dropped
    // onto the program's icon, are opened straight away.
    for (final argument in arguments) {
      final type = FileSystemEntity.typeSync(argument, followLinks: true);
      if (type == FileSystemEntityType.directory) {
        await model.openFolder(argument);
      } else if (type == FileSystemEntityType.file) {
        await model.addPaths([argument]);
      }
    }
    log.mark('命令行参数已处理');
    runApp(ExifToolUiApp(model: model));
    log.mark('界面已启动');
  } on Object catch (error, stack) {
    log.fail('启动', error, stack);
    rethrow;
  }
}

/// The window. It listens to the model for the theme alone; the screens
/// listen for themselves.
class ExifToolUiApp extends StatelessWidget {
  const ExifToolUiApp({super.key, required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) => MaterialApp(
          title: tr('ExifTool 批量工具'),
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: switch (model.settings.themeMode) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          },
          locale: isEnglish ? const Locale('en') : const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HomeScreen(model: model),
        ),
      );
}
