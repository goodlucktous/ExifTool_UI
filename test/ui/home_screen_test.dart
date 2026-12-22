import 'dart:io';

import 'dart:math' as math;

import 'package:exiftool_ui/core/exiftool.dart';
import 'package:exiftool_ui/core/exiftool_locator.dart';
import 'package:exiftool_ui/core/settings_store.dart' show FileView, SettingsStore;
import 'package:exiftool_ui/ops/date_ops.dart';
import 'package:exiftool_ui/state/app_model.dart';
import 'package:exiftool_ui/ui/actions/date_section.dart';
import 'package:exiftool_ui/ui/actions/rename_section.dart';
import 'package:exiftool_ui/ui/app_theme.dart';
import 'package:exiftool_ui/ui/file_table.dart';
import 'package:exiftool_ui/ui/home_screen.dart';
import 'package:exiftool_ui/ui/side_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/helpers.dart';

/// The window against a real ExifTool: select, filter, sort, then run an
/// operation from the date panel and rename from the rename panel.
/// Skipped when no ExifTool can be found.
void main() {
  ExifTool? available;
  late Directory root;
  late AppModel model;

  setUpAll(() async => available = await findExifTool());
  tearDownAll(() async => available?.dispose());

  setUp(() {
    root = Directory.systemTemp.createTempSync('exiftool_ui_window_');
    model = AppModel(
      store: SettingsStore(givenPath: p.join(root.path, 'settings.json')),
      searchRoots: [Directory.current.path],
    );
  });

  tearDown(() {
    model.dispose();
    deleteTemp(root);
  });

  String image(String name) {
    final file = File(p.join(root.path, name))..writeAsBytesSync(File('test/data/sample.jpg').readAsBytesSync());
    return file.path;
  }

  Widget app() => MaterialApp(
        theme: buildTheme(Brightness.light),
        themeMode: ThemeMode.light,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HomeScreen(model: model),
      );

  /// Everything that talks to ExifTool or the disk runs on the real clock.
  Future<void> real(WidgetTester tester, Future<void> Function() action) async {
    await tester.runAsync(action);
  }

  /// Lets animations finish and pending frames render. Not `pumpAndSettle`:
  /// the picture and the tags of the selected file are still loading in a
  /// test, and their spinners would never let that settle.
  Future<void> calm(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Waits, on the real clock, until [condition] holds in the window: for
  /// work ExifTool does outside an operation, such as a rename's dry run.
  ///
  /// The clock of the test is moved as well. Work that starts from a tap
  /// runs in the test's fake time, and `Process.start` begins with a timer
  /// of no length that only fires when that clock moves; real time alone
  /// leaves it waiting forever.
  Future<void> until(WidgetTester tester, bool Function() condition) async {
    await tester.pump();
    for (var attempt = 0; attempt < 400 && !condition(); attempt++) {
      await real(tester, () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await calm(tester);
  }

  /// Waits for a running operation, then renders what it changed.
  Future<void> settle(WidgetTester tester) async {
    await until(tester, () => !model.busy);
  }

  /// Opens the window with the given files in the list.
  Future<void> open(WidgetTester tester, List<String> names) async {
    // A window of a usual size: on the runner's small default, the lower
    // part of the panels is never built.
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await real(tester, () async {
      await model.load(systemLocale: 'zh_CN');
      await model.addPaths([for (final name in names) image(name)]);
    });
    await tester.pumpWidget(app());
    await calm(tester);
  }

  Finder row(String name) => find.descendant(of: find.byType(FileTable), matching: find.text(name));

  /// The checkbox of a row of the file list.
  Finder checkboxOf(String name) => find.descendant(
        of: find.ancestor(of: row(name), matching: find.byType(InkWell)).first,
        matching: find.byType(Checkbox),
      );

  /// The fields of the date page; its first one is the date the "set" mode
  /// writes.
  Finder dateFields() => find.descendant(of: find.byType(DateSection), matching: find.byType(TextField));
  Finder dateField() => dateFields().first;

  Future<void> click(WidgetTester tester, Finder finder, {bool control = false, bool shift = false}) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(finder);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  Future<void> openActions(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(Tab, '操作'));
    await calm(tester);
  }

  /// Chooses an entry of the date page's menu of operations: the first of
  /// its menus, above the parameters.
  Future<void> pickMode(WidgetTester tester, String title) async {
    await tester.tap(find.descendant(
      of: find.byType(DateSection),
      matching: find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
    ).first);
    await tester.pump(const Duration(milliseconds: 500));
    // The open menu lies over the page, so its entry is the last of the two.
    await tester.tap(find.text(title).last);
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('lists the files, selects like a file manager, filters and sorts', (tester) async {
    await open(tester, ['IMG_10.jpg', 'IMG_2.jpg', 'DSC_001.jpg', 'photo 001.jpg']);

    expect(model.exiftool, isNotNull, reason: model.exiftoolProblem);
    expect(find.textContaining('共 4 个文件'), findsOneWidget);
    // By name, and by number within the name: IMG_2 before IMG_10.
    expect(model.visible.map((entry) => entry.name), ['DSC_001.jpg', 'IMG_2.jpg', 'IMG_10.jpg', 'photo 001.jpg']);

    // A click only moves the mark of the file the panels show; it checks
    // nothing.
    await click(tester, row('IMG_2.jpg'));
    expect(model.selectedCount, 0);
    expect(model.current?.name, 'IMG_2.jpg');

    // The checkbox checks it, at once.
    await click(tester, checkboxOf('IMG_2.jpg'));
    expect(model.selectedEntries.map((entry) => entry.name), ['IMG_2.jpg']);

    // Ctrl+click adds.
    await click(tester, row('DSC_001.jpg'), control: true);
    expect(model.selectedEntries.map((entry) => entry.name), ['DSC_001.jpg', 'IMG_2.jpg']);

    // Shift+click takes the range from the last click to this one.
    await click(tester, row('photo 001.jpg'), shift: true);
    expect(model.selectedEntries.map((entry) => entry.name), ['DSC_001.jpg', 'IMG_2.jpg', 'IMG_10.jpg', 'photo 001.jpg']);

    // Ctrl+click on a checked file removes it.
    await click(tester, row('IMG_2.jpg'), control: true);
    expect(model.selectedEntries.map((entry) => entry.name), ['DSC_001.jpg', 'IMG_10.jpg', 'photo 001.jpg']);

    // A plain click leaves the checks alone.
    await click(tester, row('IMG_10.jpg'));
    expect(model.selectedCount, 3);
    expect(model.current?.name, 'IMG_10.jpg');

    // The filter keeps matching names only.
    await tester.enterText(find.byType(TextField).first, 'IMG_*.jpg');
    await calm(tester);
    expect(row('IMG_2.jpg'), findsOneWidget);
    expect(row('DSC_001.jpg'), findsNothing);
    expect(find.textContaining('显示 2 个'), findsOneWidget);
    expect(find.textContaining('被筛选隐藏'), findsOneWidget);
    expect(model.selectedCount, 3);
    expect(model.selectedEntries.length, 1);
    await tester.enterText(find.byType(TextField).first, '');
    await calm(tester);
    expect(row('DSC_001.jpg'), findsOneWidget);

    // Clicking the column that already sorts reverses the order.
    await tester.tap(find.text('文件名'));
    await calm(tester);
    expect(tester.getTopLeft(row('IMG_10.jpg')).dy, lessThan(tester.getTopLeft(row('IMG_2.jpg')).dy));
    await tester.tap(find.text('文件名'));
    await calm(tester);
    expect(tester.getTopLeft(row('IMG_2.jpg')).dy, lessThan(tester.getTopLeft(row('IMG_10.jpg')).dy));

    // Select all, then none.
    await tester.tap(find.text('全选'));
    await tester.pump();
    expect(model.selectedCount, 4);
    await tester.tap(find.byTooltip('取消选择（Esc）'));
    await tester.pump();
    expect(model.selectedCount, 0);
  });

  testWidgets('the arrow keys move through the list and its columns', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg', 'c.jpg']);
    await click(tester, row('a.jpg'));
    expect(model.current?.name, 'a.jpg');
    expect(model.selectedCount, 0);

    // Up and down move the mark; they do not check anything.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(model.current?.name, 'b.jpg');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(model.current?.name, 'c.jpg');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(model.current?.name, 'c.jpg');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(model.current?.name, 'b.jpg');
    expect(model.selectedCount, 0);

    // Left and right move the columns that do not fit in the window.
    Finder header(String title) => find.descendant(of: find.byType(FileTable), matching: find.text(title));
    final before = tester.getTopLeft(header('大小')).dx;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final after = tester.getTopLeft(header('大小')).dx;
    expect(after, lessThan(before));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(tester.getTopLeft(header('大小')).dx, before);

    // Typing in a field keeps the arrows for the caret.
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    final current = model.current?.name;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(model.current?.name, current);
  });

  testWidgets('the arrow keys move between icons in the icon views', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg', 'f.jpg']);
    await tester.tap(find.byTooltip('大图标'));
    await calm(tester);
    // Four tiles fit in a row at this window size: a–d, then e–f.
    expect(model.visible.map((entry) => entry.name), ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg', 'f.jpg']);
    await click(tester, row('a.jpg'));
    expect(model.current?.name, 'a.jpg');

    Future<void> arrow(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }

    await arrow(LogicalKeyboardKey.arrowRight);
    expect(model.current?.name, 'b.jpg');
    await arrow(LogicalKeyboardKey.arrowDown);
    expect(model.current?.name, 'f.jpg');
    await arrow(LogicalKeyboardKey.arrowLeft);
    expect(model.current?.name, 'e.jpg');
    await arrow(LogicalKeyboardKey.arrowUp);
    expect(model.current?.name, 'a.jpg');
    await arrow(LogicalKeyboardKey.arrowLeft);
    expect(model.current?.name, 'a.jpg');
    expect(model.selectedCount, 0);

    // The same grid movement in the small-icon view.
    await tester.tap(find.byTooltip('小图标'));
    await calm(tester);
    await click(tester, row('a.jpg'));
    await arrow(LogicalKeyboardKey.arrowRight);
    expect(model.current?.name, 'b.jpg');
  });

  testWidgets('the scrollbar of the details view follows the list and scrolls it', (tester) async {
    // On Windows the scrollbar thumb can be dragged.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final names = [for (var i = 0; i < 60; i++) 'img_${i.toString().padLeft(2, '0')}.jpg'];
    await open(tester, names);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(position.pixels, 0);
    expect(position.maxScrollExtent, greaterThan(0));

    final table = tester.getRect(find.byType(FileTable));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(table.center));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 200)));
    await tester.pump();
    final scrolled = position.pixels;
    expect(scrolled, greaterThan(0));

    // Drag the thumb back up: its place must follow the scrolled list.
    const trackTop = 32.0;
    final trackHeight = table.height - trackTop;
    final total = position.maxScrollExtent + position.viewportDimension;
    final thumbHeight = math.max(48.0, trackHeight * position.viewportDimension / total);
    final thumbTop = trackTop + (trackHeight - thumbHeight) * scrolled / position.maxScrollExtent;
    final gesture = await tester.startGesture(
      Offset(table.right - 4, table.top + thumbTop + thumbHeight / 2),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(position.pixels, lessThan(scrolled));
  });

  testWidgets('Home and End jump to the first and last file', (tester) async {
    final names = [for (var i = 0; i < 40; i++) 'img_${i.toString().padLeft(2, '0')}.jpg'];
    await open(tester, names);
    await click(tester, row(names.first));
    expect(model.current?.name, names.first);

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(model.current?.name, names.last);
    expect(row(names.last), findsWidgets);
    expect(row(names.first), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(model.current?.name, names.first);
    expect(row(names.first), findsWidgets);
    expect(row(names.last), findsNothing);
    expect(model.selectedCount, 0);
  });

  testWidgets('a double click on a row still brings the preview to the front', (tester) async {
    // On Windows the selection area reacts to mouse clicks of its own.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await open(tester, ['a.jpg']);
    await tester.tap(find.widgetWithText(Tab, '元数据'));
    await calm(tester);

    int sidePage() => tester
        .widget<IndexedStack>(find.descendant(of: find.byType(SidePanel), matching: find.byType(IndexedStack)))
        .index!;
    expect(sidePage(), 1);

    await tester.tap(row('a.jpg'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(row('a.jpg'));
    await calm(tester);
    expect(sidePage(), 0);
  });

  testWidgets('the file the arrows move to is highlighted', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg']);
    await click(tester, row('a.jpg'));

    /// The row of a file: its background and its border.
    BoxDecoration rowDecoration(String name) => tester
        .widget<Container>(find.ancestor(of: row(name), matching: find.byType(Container)).first)
        .decoration! as BoxDecoration;

    expect(rowDecoration('a.jpg').color, isNotNull);
    expect(rowDecoration('a.jpg').border, isNotNull);
    expect(rowDecoration('b.jpg').color, isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(rowDecoration('a.jpg').color, isNull);
    expect(rowDecoration('b.jpg').color, isNotNull);
    expect(rowDecoration('b.jpg').border, isNotNull);
  });

  testWidgets('pressing Enter or space toggles the current file', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg', 'c.jpg']);
    await click(tester, row('a.jpg'));
    expect(model.current?.name, 'a.jpg');
    expect(model.selectedCount, 0);

    // Enter checks the current file.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(model.selectedEntries.map((entry) => entry.name), ['a.jpg']);

    // Enter again unchecks it.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(model.selectedCount, 0);

    // The space bar does the same: check the current file again.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(model.selectedEntries.map((entry) => entry.name), ['a.jpg']);

    // The arrows move the current file; Enter checks the new one too,
    // while the previously checked file stays checked.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(model.selectedEntries.map((entry) => entry.name), ['a.jpg', 'b.jpg']);
  });

  testWidgets('a file can be dragged to a new place in the list', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg', 'c.jpg']);
    final handles = find.byIcon(Icons.drag_indicator);
    expect(handles, findsNWidgets(3));

    await tester.drag(handles.first, const Offset(0, 60));
    await calm(tester);
    expect([for (final entry in model.visible) entry.name], ['b.jpg', 'a.jpg', 'c.jpg']);
    expect(model.manualOrder, isTrue);
  });

  testWidgets('the right-click menu copies a whole field or a dragged selection', (tester) async {
    // The right-click of Windows, where a click outside a selection drops it
    // and the menu then offers the cell under the mouse.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await open(tester, ['DSC_0001 a rather long file name.jpg', 'b.jpg']);
    final dated = model.visible.firstWhere((entry) => entry.name == 'b.jpg')..dateOriginal = DateTime(2023, 5, 6, 7, 8, 9);
    model.show(dated);
    await tester.pump();

    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    Future<void> rightClickAt(Offset position) async {
      final gesture = await tester.startGesture(
        position,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> rightClick(Finder target) => rightClickAt(tester.getCenter(target));

    // A right-click on the name copies the whole name without the extension,
    // however much of it fits in the column.
    await rightClick(row('DSC_0001 a rather long file name.jpg'));
    expect(find.text('打开文件目录'), findsOneWidget);
    await tester.tap(find.text('复制'));
    await calm(tester);
    expect(copied.last, 'DSC_0001 a rather long file name');

    // And the same for another column: the shooting time.
    await rightClick(find.text('2023-05-06 07:08:09'));
    await tester.tap(find.text('复制'));
    await calm(tester);
    expect(copied.last, '2023-05-06 07:08:09');

    // Dragging selects characters; a right-click inside the selection copies
    // only those.
    final start = tester.getTopLeft(row('b.jpg')) + const Offset(1, 7);
    final drag = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await drag.moveTo(start + const Offset(10, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 100));

    await rightClickAt(start + const Offset(4, 0));
    expect(find.text('全选文本'), findsOneWidget);
    await tester.tap(find.text('复制'));
    await calm(tester);
    expect('b.jpg', startsWith(copied.last));
    expect(copied.last.length, lessThan('b.jpg'.length));
  });

  testWidgets('the pattern menu shows the marked file\'s new name', (tester) async {
    await open(tester, ['photo.jpg']);
    // A date on the file, without asking ExifTool to write one.
    model.visible.single.dateOriginal = DateTime(2023, 5, 6, 7, 8, 9);
    await click(tester, row('photo.jpg'));
    await openActions(tester);
    await tester.tap(find.widgetWithText(Tab, '重命名'));
    await calm(tester);

    await tester.tap(find.byTooltip('常用格式'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('IMG_20230506_070809.jpg'), findsOneWidget);
    expect(find.text('IMG_2023-05-06_070809.jpg'), findsOneWidget);
    expect(find.text('IMG_2023-05-06 07.08.09.jpg'), findsOneWidget);
    expect(find.text('IMG_20230506.jpg'), findsOneWidget);
    // The fixed examples are not shown while a file with a date is marked.
    expect(find.text('IMG_20240115_103000.jpg'), findsNothing);
  });

  testWidgets('sets a date from the date panel: preview, confirm, done', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg', 'c.jpg']);

    await click(tester, row('a.jpg'), control: true);
    await click(tester, row('c.jpg'), control: true);
    await openActions(tester);
    expect(find.textContaining('下面的操作作用于已选的 2 个文件'), findsOneWidget);

    await tester.enterText(dateField(), '2024-01-15 10:30:00');
    await tester.pump();
    await tester.tap(find.text('预览变更…'));
    await calm(tester);

    // The preview says what will change, file by file and tag by tag.
    final title = find.text('确认变更：设置日期时间');
    final dialog = find.byType(AlertDialog);
    expect(title, findsOneWidget);
    expect(find.textContaining('2 个文件会被更改'), findsOneWidget);
    expect(find.text('拍摄时间'), findsWidgets);
    expect(find.text('2024-01-15 10:30:00'), findsWidgets);
    // The command as it will really be given: one file per argument.
    expect(
      find.descendant(of: dialog, matching: find.textContaining('-AllDates=2024:01:15 10:30:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.textContaining('"-AllDates=2024:01:15 10:30:00" a.jpg c.jpg')),
      findsOneWidget,
    );
    // Nothing is written before the confirmation.
    expect(model.files.every((entry) => entry.dateOriginal == null), isTrue);

    await tester.tap(find.text('取消'));
    await calm(tester);
    expect(title, findsNothing);
    expect(model.files.every((entry) => entry.dateOriginal == null), isTrue);
    expect(model.log, isEmpty);

    await tester.tap(find.text('预览变更…'));
    await calm(tester);
    expect(title, findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '执行'));
    await settle(tester);

    expect(model.log, hasLength(1));
    expect(model.visible.map((entry) => entry.dateOriginal), [
      DateTime(2024, 1, 15, 10, 30), null, DateTime(2024, 1, 15, 10, 30),
    ]);
    expect(title, findsNothing);
    expect(find.textContaining('完成：2 个完成'), findsOneWidget);
    expect(find.textContaining('已选 2 个'), findsOneWidget);
  });

  testWidgets('a date that cannot be read is refused with a message', (tester) async {
    await open(tester, ['a.jpg']);
    await tester.tap(find.text('全选'));
    await openActions(tester);

    await tester.enterText(dateField(), 'not a date');
    await tester.pump();
    expect(find.text('认不出这个日期'), findsOneWidget);
    await tester.tap(find.text('预览变更…'));
    await calm(tester);

    expect(find.text('无法执行'), findsOneWidget);
    expect(find.textContaining('日期和时间认不出来'), findsOneWidget);
    expect(model.log, isEmpty);
    expect(model.files.single.dateOriginal, isNull);
  });

  testWidgets('another operation picked from the menu brings its own fields', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg']);
    await tester.tap(find.text('全选'));
    await openActions(tester);
    expect(dateField(), findsOneWidget);
    // Every operation shows the command it stands for.
    expect(find.textContaining('-AllDates=2024:01:15 10:30:00'), findsOneWidget);

    await pickMode(tester, '文件创建/修改时间跟随拍摄时间');
    expect(find.text('跟随哪个'), findsOneWidget);
    expect(dateFields(), findsNothing);
    expect(
      find.text('exiftool "-FileCreateDate<DateTimeOriginal" "-FileModifyDate<DateTimeOriginal" *.jpg -overwrite_original'),
      findsOneWidget,
    );

    await pickMode(tester, '按顺序递增时间');
    expect(dateField(), findsOneWidget);
    expect(find.text('每个递增（秒）'), findsOneWidget);
    expect(find.textContaining(r'${filesequence'), findsOneWidget);
  });

  testWidgets('a typed date time stays when the operation menu changes', (tester) async {
    await open(tester, ['a.jpg']);
    await openActions(tester);
    await tester.enterText(dateField(), '2024-01-15 10:30:00');
    await tester.pump();

    for (final title in ['日期和文件时间一起设置', '按顺序递增时间']) {
      await pickMode(tester, title);
      expect(tester.widget<TextField>(dateField()).controller!.text, '2024-01-15 10:30:00');
    }
    await pickMode(tester, '平移日期');
    expect(find.text('改为'), findsNothing);
    await pickMode(tester, '设置为指定的日期时间');
    expect(tester.widget<TextField>(dateField()).controller!.text, '2024-01-15 10:30:00');
  });

  testWidgets('the history button lists the last five date times and copies one', (tester) async {
    await open(tester, ['a.jpg']);
    await openActions(tester);
    for (var day = 1; day <= 6; day++) {
      await tester.enterText(dateField(), '2024-01-0$day 10:00:00');
      await tester.pump();
      await tester.tap(find.text('历史'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    }
    expect(model.settings.recentDateTimes, [
      for (var day = 6; day >= 2; day--) '2024-01-0$day 10:00:00',
    ]);

    await tester.tap(find.text('历史'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(5));
    expect(find.text('2024-01-01 10:00:00'), findsNothing);
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final copy = find.byIcon(Icons.copy_outlined).first;
    expect(copy, findsOneWidget);
    await tester.tap(copy);
    await calm(tester);
    expect(copied, ['2024-01-06 10:00:00']);
    expect(find.text('已复制到剪贴板'), findsOneWidget);
  });

  testWidgets('tapping a history date loads it into the date field', (tester) async {
    await open(tester, ['a.jpg']);
    await openActions(tester);
    await tester.enterText(dateField(), '2024-01-01 10:00:00');
    await tester.pump();
    await tester.tap(find.text('历史'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.enterText(dateField(), '2024-01-02 10:00:00');
    await tester.pump();
    await tester.tap(find.text('历史'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024-01-01 10:00:00'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(dateField()).controller!.text, '2024-01-01 10:00:00');
    expect(find.byIcon(Icons.copy_outlined), findsNothing);
  });

  testWidgets('the file list switches between large icons, small icons and details', (tester) async {
    await open(tester, ['a.jpg', 'b.jpg', 'c.jpg']);
    expect(find.byTooltip('列表'), findsNothing);

    for (final (tooltip, view) in const [
      ('大图标', FileView.largeIcons),
      ('小图标', FileView.smallIcons),
    ]) {
      await tester.tap(find.byTooltip(tooltip));
      await calm(tester);
      expect(model.settings.fileView, view);
      expect(row('a.jpg'), findsOneWidget);
      expect(row('b.jpg'), findsOneWidget);
      expect(row('c.jpg'), findsOneWidget);
      expect(find.text('文件名'), findsNothing);
    }

    // Selecting and checking still work in an icon view.
    await tester.tap(find.byTooltip('小图标'));
    await calm(tester);
    await click(tester, row('a.jpg'));
    expect(model.current?.name, 'a.jpg');
    await click(tester, checkboxOf('a.jpg'));
    expect(model.selectedEntries.map((entry) => entry.name), ['a.jpg']);
    await click(tester, row('b.jpg'), control: true);
    expect(model.selectedEntries.map((entry) => entry.name), ['a.jpg', 'b.jpg']);

    await tester.tap(find.byTooltip('详细信息'));
    await calm(tester);
    expect(model.settings.fileView, FileView.details);
    expect(find.text('文件名'), findsOneWidget);
    expect(row('a.jpg'), findsOneWidget);
  });

  testWidgets('operation buttons stay grey until files are selected, on every page', (tester) async {
    await open(tester, ['a.jpg']);
    await openActions(tester);
    FilledButton filled(String text) => tester.widget<FilledButton>(find.widgetWithText(FilledButton, text));
    OutlinedButton outlined(String text) => tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, text));

    expect(find.textContaining('还没有选中文件'), findsOneWidget);
    expect(filled('预览变更…').onPressed, isNull);
    // The button of the toolbar: the warning line has one of its own.
    await tester.tap(find.widgetWithText(OutlinedButton, '全选'));
    await tester.pump();
    expect(find.textContaining('下面的操作作用于已选的 1 个文件'), findsOneWidget);
    expect(filled('预览变更…').onPressed, isNotNull);

    // Pages that were built before anything was selected follow too.
    for (final (tab, text) in const [
      ('重命名', '预览新文件名…'),
      ('标签', '预览变更…'),
      ('清除/复制', '预览清除效果…'),
      ('导出', '选择位置并导出…'),
      ('位置/缩略图', '预览写入位置…'),
    ]) {
      await tester.tap(find.widgetWithText(Tab, tab));
      await tester.pump();
      expect(filled(text).onPressed, isNotNull, reason: tab);
    }
    expect(outlined('清除位置信息…').onPressed, isNotNull);
  });

  testWidgets('renames by date and undoes it', (tester) async {
    await open(tester, ['x.jpg', 'y.jpg']);
    await tester.tap(find.text('全选'));
    await tester.pump();

    // Give the files dates first, straight through the model.
    await real(tester, () => model.run(sequenceDates(model.selectedEntries, DateTime(2024, 1, 15, 10), const Duration(seconds: 5), write: model.writeOptions())));
    await calm(tester);

    await openActions(tester);
    await tester.tap(find.widgetWithText(Tab, '重命名'));
    await calm(tester);
    await tester.tap(find.text('预览新文件名…'));
    // The dry run is real work for ExifTool.
    await until(tester, () => find.text('确认变更：按日期重命名').evaluate().isNotEmpty);

    expect(find.text('IMG_20240115_100000.jpg'), findsOneWidget);
    expect(find.text('IMG_20240115_100005.jpg'), findsOneWidget);
    // The dry run is in the log too, and nothing has been renamed yet.
    expect(model.log, hasLength(2));
    expect(model.visible.map((entry) => entry.name), ['x.jpg', 'y.jpg']);

    await tester.tap(find.widgetWithText(FilledButton, '执行'));
    await settle(tester);
    expect(model.visible.map((entry) => entry.name), ['IMG_20240115_100000.jpg', 'IMG_20240115_100005.jpg']);
    expect(model.selectedCount, 2);
    expect(model.canUndoRename, isTrue);

    final undo = find.text('撤销上次重命名（2 个文件）');
    await tester.ensureVisible(undo);
    await tester.pump();
    await tester.tap(undo);
    await settle(tester);
    expect(model.visible.map((entry) => entry.name), ['x.jpg', 'y.jpg']);
    expect(model.canUndoRename, isFalse);
    expect(model.log.last.title, '撤销重命名');
  });

  testWidgets('renames with custom characters and undoes it', (tester) async {
    await open(tester, ['x.jpg', 'y.jpg']);
    await tester.tap(find.text('全选'));
    await tester.pump();

    await openActions(tester);
    await tester.tap(find.widgetWithText(Tab, '重命名'));
    await calm(tester);

    // Switch this page to the custom mode; the date source is then hidden.
    final modeMenu = find.descendant(
      of: find.byType(RenameSection),
      matching: find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
    ).first;
    await tester.tap(modeMenu);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('自定义重命名').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('日期来源'), findsNothing);
    expect(find.text('%%-c.%%e'), findsOneWidget);

    final customField = find.descendant(
      of: find.byType(RenameSection),
      matching: find.byType(TextField),
    ).first;
    await tester.enterText(customField, '旅行_');
    await tester.pump();
    expect(find.textContaining('-FileName=旅行_%-c.%e'), findsOneWidget);

    await tester.tap(find.text('预览新文件名…'));
    await until(tester, () => find.text('确认变更：自定义重命名').evaluate().isNotEmpty);
    expect(find.text('旅行_-1.jpg'), findsOneWidget);
    expect(find.text('旅行_-2.jpg'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '执行'));
    await settle(tester);
    expect(model.visible.map((entry) => entry.name), ['旅行_-1.jpg', '旅行_-2.jpg']);
    expect(model.canUndoRename, isTrue);

    final undo = find.text('撤销上次重命名（2 个文件）');
    await tester.ensureVisible(undo);
    await tester.pump();
    await tester.tap(undo);
    await settle(tester);
    expect(model.visible.map((entry) => entry.name), ['x.jpg', 'y.jpg']);
  });

  testWidgets('the log panel shows what was asked of ExifTool', (tester) async {
    await open(tester, ['a.jpg']);
    await tester.tap(find.text('全选'));
    await tester.pump();
    await openActions(tester);
    await tester.enterText(dateField(), '2024-01-01 00:00:00');
    await tester.pump();
    await tester.tap(find.text('预览变更…'));
    await calm(tester);
    await tester.tap(find.widgetWithText(FilledButton, '执行'));
    await settle(tester);

    expect(find.text('日志（1）'), findsOneWidget);
    await tester.tap(find.text('日志（1）'));
    await calm(tester);
    final entry = find.textContaining(RegExp(r'^\d\d:\d\d:\d\d  设置日期时间$'));
    expect(entry, findsOneWidget);
    await tester.tap(entry);
    await calm(tester);
    expect(find.textContaining('-AllDates=2024:01:01 00:00:00'), findsWidgets);
  });

  testWidgets('without ExifTool the window says so instead of failing', (tester) async {
    final bare = AppModel(
      store: SettingsStore(givenPath: p.join(root.path, 'settings.json')),
      locator: ExifToolLocator(isWindows: true, environment: {}, probe: (_) async => null),
    );
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await real(tester, () => bare.load(systemLocale: 'zh_CN'));
    addTearDown(bare.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: HomeScreen(model: bare),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      locale: const Locale('zh', 'CN'),
    ));
    await calm(tester);
    expect(find.text('没有可用的 ExifTool'), findsOneWidget);
    expect(find.text('去设置'), findsOneWidget);
    expect(find.text('列表是空的'), findsOneWidget);
  });
}
