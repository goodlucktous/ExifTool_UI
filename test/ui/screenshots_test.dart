// Renders the window to pictures, for checking how it looks without a
// screen. Not part of the usual test run: it only does something when
// EXIFTOOL_UI_SCREENSHOTS names a folder to write the pictures into.
//
//   set EXIFTOOL_UI_SCREENSHOTS=build\screenshots && flutter test test/ui/screenshots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:exiftool_ui/core/settings_store.dart';
import 'package:exiftool_ui/ops/date_ops.dart';
import 'package:exiftool_ui/ops/gps_ops.dart';
import 'package:exiftool_ui/ops/tag_ops.dart';
import 'package:exiftool_ui/ops/write_options.dart';
import 'package:exiftool_ui/state/app_model.dart';
import 'package:exiftool_ui/ui/action_panel.dart';
import 'package:exiftool_ui/ui/actions/date_section.dart';
import 'package:exiftool_ui/ui/app_theme.dart';
import 'package:exiftool_ui/ui/file_table.dart';
import 'package:exiftool_ui/ui/home_screen.dart';
import 'package:exiftool_ui/ui/metadata_panel.dart';
import 'package:exiftool_ui/ui/side_panel.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/helpers.dart';

const _font = 'Microsoft YaHei';

void main() {
  final out = Platform.environment['EXIFTOOL_UI_SCREENSHOTS'];
  final target =
      out == null || out.trim().isEmpty ? null : (p.isAbsolute(out) ? out : p.join(Directory.current.path, out));

  testWidgets('pictures of the window', (tester) async {
    if (target == null) {
      markTestSkipped('EXIFTOOL_UI_SCREENSHOTS is not set');
      return;
    }
    Directory(target).createSync(recursive: true);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Says where a run is, so that a step that never ends can be told from
    // the steps that went fine.
    final clock = Stopwatch()..start();
    void step(String text) => debugPrint('[${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)}s] $text');

    late final Sandbox box;
    late final AppModel model;
    await tester.runAsync(() async {
      final fonts = p.join(r'C:\Windows\Fonts');
      await _loadFont(_font, [p.join(fonts, 'msyh.ttc'), p.join(fonts, 'msyh.ttf')]);
      await _loadFont('Consolas', [p.join(fonts, 'consola.ttf')]);
      final sdk = Platform.environment['FLUTTER_ROOT'];
      if (sdk != null) {
        await _loadFont('MaterialIcons', [p.join(sdk, 'bin', 'cache', 'artifacts', 'material_fonts', 'MaterialIcons-Regular.otf')]);
      }

      box = await Sandbox.create();
      model = AppModel(
        store: SettingsStore(givenPath: p.join(box.root.path, 'settings.json')),
        searchRoots: [Directory.current.path],
      );
      await model.load(systemLocale: 'zh_CN');
      final files = box.images([
        'IMG_0001.jpg', 'IMG_0002.jpg', 'IMG_0003.jpg', 'IMG_0004.jpg', 'IMG_0005.jpg', 'IMG_0006.jpg',
        'DSC_0123.jpg', 'DSC_0124.jpg', '暑假 青岛之旅.jpg', '2023-12-31 23.59.59.jpg', 'P1020451.JPG', 'VID_20240115_103000.mp4',
        'sub\\IMG_0007.jpg',
      ]);
      box.textFile('说明.txt');
      await model.openFolder(box.root.path);
      // A few believable values: dates, a camera, a position, a backup.
      final write = const WriteOptions(backupMode: BackupMode.overwrite);
      await model.run(sequenceDates(model.visible.take(6).toList(), DateTime(2024, 1, 15, 10, 30), const Duration(seconds: 3), write: write));
      await model.run(await setTags(
        [files[0], files[1], files[6]],
        const [
          TagEdit(tag: 'Make', value: 'Canon'),
          TagEdit(tag: 'Model', value: 'Canon EOS R6'),
          TagEdit(tag: 'Artist', value: '张三'),
          TagEdit(tag: 'Keywords', value: '青岛, 海边', list: true),
        ],
        write,
        tempDirectory: box.root,
      ));
      await model.run(setGps([files[0]], 36.0661, 120.3826, write: write));
      await model.run(setDates([model.visible[7]], DateTime(2023, 7, 20, 14, 5), write: write));
      // Written once without overwriting: that leaves a backup.
      await model.run(setDates([model.visible[1]], DateTime(2024, 1, 15, 10, 30, 3), write: const WriteOptions()));
      model.log.clear();
    });
    step('ready');

    // The whole window is captured, dialogs included: they are drawn above
    // the home screen, so the boundary has to be outside the app.
    final captureKey = GlobalKey();
    Widget window() => RepaintBoundary(
          key: captureKey,
          child: ListenableBuilder(
            listenable: model,
            builder: (context, _) => MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(Brightness.light, fontFamily: _font),
              darkTheme: buildTheme(Brightness.dark, fontFamily: _font),
              themeMode: switch (model.settings.themeMode) {
                'light' => ThemeMode.light,
                'dark' => ThemeMode.dark,
                _ => ThemeMode.system,
              },
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: HomeScreen(model: model),
            ),
          ),
        );

    // Real time for ExifTool, the disk and the picture; the clock of the
    // test is moved too, since work that starts from a tap waits on timers
    // of the test's fake time. Not `pumpAndSettle`: a spinner that is still
    // loading would never let that finish.
    Future<void> pause([int milliseconds = 400]) =>
        tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: milliseconds)));

    Future<void> calm() async {
      // A second timed frame: a change of theme sets one animation going,
      // and that one starts the next.
      await tester.pump();
      await pause();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    Future<void> until(bool Function() ready, {String? what}) async {
      await tester.pump();
      for (var attempt = 0; attempt < 600 && !ready(); attempt++) {
        await pause(50);
        await tester.pump(const Duration(milliseconds: 50));
      }
      if (!ready()) debugPrint('[until] gave up waiting for ${what ?? 'a condition'}');
      await calm();
    }

    /// Gives a picture time to be decoded: that is real work, and each step
    /// of it needs a frame to hand over to the next.
    Future<void> pictures() async {
      for (var attempt = 0; attempt < 15; attempt++) {
        await pause(100);
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
    }

    /// Chooses an entry of the date page's menu of operations: the first of
    /// its menus, above the parameters.
    Future<void> pickMode(String title) async {
      await tap(find.descendant(
        of: find.byType(DateSection),
        matching: find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
      ).first);
      await tester.pump(const Duration(milliseconds: 500));
      // The menu lies over the page, so its entry is the last of the two.
      await tap(find.text(title).last);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> snap(String name) async {
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(p.join(target, name)).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      step('wrote $name');
    }

    /// Where the main parts of the window are: tells a panel that was
    /// squeezed to nothing from one that is simply offstage.
    void geometry(String label) {
      final parts = <String>[];
      for (final type in [FileTable, SidePanel, ActionPanel, DateSection]) {
        final finder = find.byType(type);
        if (finder.evaluate().isEmpty) {
          parts.add('${type.toString().split('.').last}=none');
        } else {
          final rect = tester.getRect(finder.first);
          parts.add('${type.toString().split('.').last}=${rect.width.toStringAsFixed(0)}x${rect.height.toStringAsFixed(0)}@${rect.left.toStringAsFixed(0)},${rect.top.toStringAsFixed(0)}');
        }
      }
      final fields = find.descendant(of: find.byType(DateSection), matching: find.byType(TextField));
      parts.add('dateFields=${fields.evaluate().length}');
      // Whether the page has to be scrolled to reach its button.
      final button = find.text('预览变更…');
      final page = find.byType(DateSection);
      if (button.evaluate().isNotEmpty && page.evaluate().isNotEmpty) {
        parts.add('buttonBottom=${tester.getRect(button).bottom.toStringAsFixed(0)} pageBottom=${tester.getRect(page).bottom.toStringAsFixed(0)}');
      }
      debugPrint('[geometry] $label: ${parts.join('  ')}');
    }

    await tester.pumpWidget(window());
    await calm();
    await pictures();
    await snap('01_window_preview.png');
    geometry('preview tab');

    model.selectAll();
    await calm();
    await snap('02_window_all_selected.png');

    await tap(find.widgetWithText(Tab, '元数据'));
    final loading = find.descendant(of: find.byType(MetadataPanel), matching: find.byType(CircularProgressIndicator));
    await until(() => loading.evaluate().isEmpty, what: 'the tags of the file');
    await snap('03_window_metadata.png');

    await tap(find.widgetWithText(Tab, '操作'));
    await calm();
    await snap('04_actions_date.png');
    geometry('actions tab, 13 files');

    for (final (tab, name) in const [
      ('重命名', '05_actions_rename.png'),
      ('标签', '06_actions_tags.png'),
      ('清除/复制', '07_actions_strip_copy.png'),
      ('导出', '08_actions_export.png'),
      ('位置/缩略图', '09_actions_media.png'),
    ]) {
      await tap(find.widgetWithText(Tab, tab));
      await calm();
      await snap(name);
    }

    // The confirmation before a rename: a dry run goes to ExifTool first.
    await tap(find.widgetWithText(Tab, '重命名'));
    await calm();
    await tap(find.text('预览新文件名…'));
    await until(() => find.text('确认变更：按日期重命名').evaluate().isNotEmpty, what: 'the rename preview');
    await snap('10_dialog_rename_preview.png');
    await tap(find.text('取消'));
    await calm();

    // The confirmation before a date is written.
    await tap(find.widgetWithText(Tab, '日期'));
    await calm();
    await tester.enterText(
      find.descendant(of: find.byType(DateSection), matching: find.byType(TextField)).first,
      '2024-01-15 10:30:00',
    );
    await tester.pump();
    await tap(find.text('预览变更…'));
    await until(() => find.text('确认变更：设置日期时间').evaluate().isNotEmpty, what: 'the date preview');
    await snap('11_dialog_date_preview.png');
    await tap(find.text('取消'));
    await calm();

    // The other operations of the date page, each with its own parameters.
    await pickMode('平移日期');
    await snap('11c_actions_shift_mode.png');
    geometry('shift mode');
    await pickMode('按顺序递增时间');
    await snap('11d_actions_sequence_mode.png');
    geometry('sequence mode');
    await pickMode('日期取自文件名');

    // What comes after an operation that left some files alone.
    await pickMode('文件创建/修改时间跟随拍摄时间');
    await snap('11b_actions_sync_mode.png');
    await tap(find.text('预览变更…'));
    await until(() => find.text('确认变更：文件时间与拍摄时间同步').evaluate().isNotEmpty, what: 'the sync preview');
    await tap(find.widgetWithText(FilledButton, '执行'));
    await until(() => !model.busy && find.byType(AlertDialog).evaluate().isNotEmpty, what: 'the result dialog');
    await snap('12_dialog_result.png');
    final close = find.widgetWithText(FilledButton, '关闭');
    if (close.evaluate().isNotEmpty) {
      await tap(close);
      await calm();
    }

    // The log, opened, with the command line of the last operation.
    await tap(find.textContaining(RegExp(r'^日志（')));
    await calm();
    await tap(find.textContaining(RegExp(r'^\d\d:\d\d:\d\d  ')).first);
    await calm();
    await snap('13_window_log.png');
    await tap(find.textContaining(RegExp(r'^日志（')));
    await calm();

    // Settings.
    await tap(find.text('工具'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await snap('14_menu_tools.png');
    await tap(find.text('设置…'));
    await calm();
    await snap('15_dialog_settings.png');
    await tap(find.text('取消'));
    await calm();

    // The dark theme, on a smaller window.
    tester.view.physicalSize = const Size(1024, 680);
    model.updateSettings((settings) => settings.themeMode = 'dark');
    await calm();
    await snap('16_window_dark_small.png');
    geometry('dark, 1024x680');

    // The situation of the window tests: three files added one by one, none
    // of them selected.
    tester.view.physicalSize = const Size(1280, 800);
    model.updateSettings((settings) => settings.themeMode = 'light');
    model.selectNone();
    model.removeSelected();
    await tester.runAsync(() => model.addPaths([box.image('a.jpg'), box.image('b.jpg'), box.image('c.jpg')]));
    await calm();
    await snap('17_window_nothing_selected.png');
    geometry('nothing selected');
    await tap(find.widgetWithText(Tab, '元数据'));
    await until(() => loading.evaluate().isEmpty, what: 'the tags of a.jpg');
    await snap('18_window_metadata.png');

    await tester.runAsync(box.dispose);
    model.dispose();
  }, timeout: const Timeout(Duration(minutes: 4)));
}

Future<void> _loadFont(String family, List<String> candidates) async {
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    final loader = FontLoader(family)..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
    return;
  }
}
