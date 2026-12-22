import 'dart:io';

import 'package:exiftool_ui/core/exiftool.dart';
import 'package:exiftool_ui/core/exiftool_locator.dart';
import 'package:exiftool_ui/core/model/file_entry.dart';
import 'package:exiftool_ui/core/settings_store.dart';
import 'package:exiftool_ui/ops/date_ops.dart';
import 'package:exiftool_ui/ops/rename_op.dart';
import 'package:exiftool_ui/ops/runner.dart';
import 'package:exiftool_ui/state/app_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/helpers.dart';

/// The whole flow without any window: open, select, filter, sort, run an
/// operation, rename and undo. Skipped when no ExifTool can be found.
void main() {
  ExifTool? available;
  late Sandbox box;
  late AppModel model;

  setUpAll(() async => available = await findExifTool());
  tearDownAll(() async => available?.dispose());

  setUp(() async {
    if (available == null) return;
    box = await Sandbox.create();
    model = AppModel(store: SettingsStore(givenPath: p.join(box.root.path, 'settings.json')));
    await model.load(systemLocale: 'zh_CN');
  });

  tearDown(() async {
    if (available == null) return;
    model.dispose();
    await box.dispose();
  });

  List<String> names(Iterable<FileEntry> entries) => [for (final entry in entries) entry.name];

  test('finds ExifTool', () {
    expect(model.exiftool, isNotNull, reason: model.exiftoolProblem);
    expect(model.exiftoolDescription, contains('版本'));
  });

  test('opens a folder, reads the columns and orders the names by number', () async {
    box.images(['IMG_10.jpg', 'IMG_2.jpg', 'sub/deep.jpg', 'notes.txt', 'a.jpg_original']);
    await model.openFolder(box.root.path, recursive: false);

    expect(model.files, hasLength(2));
    expect(names(model.visible), ['IMG_2.jpg', 'IMG_10.jpg']);
    expect(model.visible.first.sizeLabel, isNotNull);
    expect(model.visible.first.dimensions, '64×48');
    expect(model.folder, box.root.path);
    expect(model.current?.name, 'IMG_2.jpg');
    expect(model.selectedCount, 0);
    expect(model.busy, isFalse);

    await model.openFolder(box.root.path, recursive: true);
    expect(model.files, hasLength(3));
    expect(model.settings.recentFolders.first, box.root.path);
  });

  test('adds files and folders without taking anything twice', () async {
    final first = box.image('a.jpg');
    await model.addPaths([first]);
    expect(model.files, hasLength(1));

    box.image('b.jpg');
    box.image('sub/c.jpg');
    await model.addPaths([first, p.join(box.root.path, 'sub')]);
    expect(names(model.visible), ['a.jpg', 'c.jpg']);
  });

  test('click, Ctrl+click and Shift+click select as in a file manager', () async {
    await model.addPaths(box.images(['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg']));
    final list = model.visible;

    model.toggle(list[1], extend: false);
    expect(names(model.selectedEntries), ['b.jpg']);
    expect(model.current?.name, 'b.jpg');

    model.toggle(list[3], extend: true);
    expect(names(model.selectedEntries), ['b.jpg', 'd.jpg']);

    model.toggle(list[1], extend: true);
    expect(names(model.selectedEntries), ['d.jpg']);

    model.toggle(list[1], extend: false);
    model.selectRange(list[3], add: false);
    expect(names(model.selectedEntries), ['b.jpg', 'c.jpg', 'd.jpg']);

    // A new range replaces the old one, not the files clicked before it.
    model.selectRange(list[0], add: false);
    expect(names(model.selectedEntries), ['a.jpg', 'b.jpg']);

    model.toggle(list[0], extend: false);
    model.selectRange(list[2], add: true);
    expect(names(model.selectedEntries), ['a.jpg', 'b.jpg', 'c.jpg']);

    model.selectAll();
    expect(model.selectedCount, 5);
    model.invertSelection();
    expect(model.selectedCount, 0);

    model.toggle(list[4], extend: false);
    model.invertSelection();
    expect(names(model.selectedEntries), ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg']);

    model.selectNone();
    expect(model.selectedCount, 0);
  });

  test('the filter keeps matching names; hidden selected files are left out of operations', () async {
    await model.addPaths(box.images(['IMG_0001.jpg', 'IMG_0002.jpg', 'DSC_001.jpg', 'photo 001.jpg']));
    model.selectAll();
    model.setFilter('IMG_*.jpg');
    expect(names(model.visible), ['IMG_0001.jpg', 'IMG_0002.jpg']);
    expect(model.selectedCount, 4);
    expect(model.hiddenSelectedCount, 2);
    expect(names(model.selectedEntries), ['IMG_0001.jpg', 'IMG_0002.jpg']);

    model.setFilter('photo 001.jpg');
    expect(names(model.visible), ['photo 001.jpg']);
    model.setFilter('');
    expect(model.visible, hasLength(4));
  });

  test('sorts by any column, missing values last either way', () async {
    await model.addPaths(box.images(['a.jpg', 'b.jpg', 'c.jpg']));
    for (final entry in model.files) {
      // No date of any kind: the list entry was only just read.
      entry
        ..fileModifyDate = null
        ..dateOriginal = null;
      if (entry.name == 'b.jpg') entry.dateOriginal = DateTime(2020, 5, 5);
      if (entry.name == 'c.jpg') entry.dateOriginal = DateTime(2021, 1, 1);
    }
    model.sortBy(SortColumn.shooting);
    expect(names(model.visible), ['b.jpg', 'c.jpg', 'a.jpg']);
    model.sortBy(SortColumn.shooting);
    expect(model.descending, isTrue);
    expect(names(model.visible), ['c.jpg', 'b.jpg', 'a.jpg']);
    model.sortBy(SortColumn.name);
    expect(names(model.visible), ['a.jpg', 'b.jpg', 'c.jpg']);
    expect(model.descending, isFalse);
    // Clicking the same column again reverses it, whichever the column.
    for (final entry in model.files) {
      entry.size = switch (entry.name) { 'a.jpg' => 300, 'b.jpg' => 100, _ => 200 };
    }
    for (final column in [SortColumn.name, SortColumn.folder, SortColumn.size]) {
      // From another column, so that the first click sorts upwards.
      model.sortBy(SortColumn.shooting);
      model.sortBy(column);
      expect(model.descending, isFalse, reason: '$column');
      final ascending = names(model.visible);
      model.sortBy(column);
      expect(model.descending, isTrue, reason: '$column');
      expect(names(model.visible), ascending.reversed.toList(), reason: '$column');
    }
  });

  test('dragging files changes their order and a rename follows it', () async {
    final files = box.images(['a.jpg', 'b.jpg']);
    await model.addPaths(files);
    model.selectAll();
    await model.run(sequenceDates(model.selectedEntries, DateTime(2024, 1, 15, 10), Duration.zero, write: model.writeOptions()));

    model.moveVisible(0, 1);
    expect(model.manualOrder, isTrue);
    expect(names(model.visible), ['b.jpg', 'a.jpg']);
    expect(names(model.selectedEntries), ['b.jpg', 'a.jpg']);

    final preview = await previewRename(
      model.exiftool!,
      RenameRequest(
        files: model.selectedEntries.map((entry) => entry.path).toList(),
        sourceTag: 'DateTimeOriginal',
        format: '%Y%m%d_%H%M%S%%-c.%%e',
      ),
    );
    expect(preview.renamedCount, 2);
    expect(preview.plan.renamedTo[files[1]], box.path('20240115_100000-1.jpg'));
    expect(preview.plan.renamedTo[files[0]], box.path('20240115_100000-2.jpg'));
    final outcome = await model.run(preview.plan);
    expect(outcome!.renamedTo, hasLength(2));
    expect(outcome.count(OutcomeStatus.skipped), 0);
    expect(names(model.visible), ['20240115_100000-1.jpg', '20240115_100000-2.jpg']);

    model.sortBy(SortColumn.name);
    expect(model.manualOrder, isFalse);
    expect(names(model.visible), ['20240115_100000-1.jpg', '20240115_100000-2.jpg']);
  });

  test('runs an operation and brings the list up to date', () async {
    await model.addPaths(box.images(['a.jpg', 'b.jpg', 'c.jpg']));
    model.toggle(model.visible[0], extend: false);
    model.toggle(model.visible[2], extend: true);
    final plan = setDates(model.selectedEntries, DateTime(2024, 1, 15, 10, 30), write: model.writeOptions());

    final outcome = await model.run(plan);
    expect(outcome, isNotNull);
    expect(outcome!.outcomes.every((item) => item.status == OutcomeStatus.ok), isTrue, reason: outcome.summary);
    expect(model.busy, isFalse);
    expect(model.log, hasLength(1));
    expect(model.log.single.title, '设置日期时间');
    expect(model.visible.map((entry) => entry.dateOriginal), [
      DateTime(2024, 1, 15, 10, 30), null, DateTime(2024, 1, 15, 10, 30),
    ]);
    expect(model.visible.map((entry) => entry.hasBackup), [true, false, true]);
    expect(names(model.selectedEntries), ['a.jpg', 'c.jpg']);
  });

  test('renames and puts the files back on undo', () async {
    await model.addPaths(box.images(['x.jpg', 'y.jpg']));
    model.selectAll();
    await model.run(sequenceDates(model.selectedEntries, DateTime(2024, 1, 15, 10), const Duration(seconds: 10), write: model.writeOptions()));
    final preview = await previewRename(
      model.exiftool!,
      RenameRequest(
        files: model.selectedEntries.map((entry) => entry.path).toList(),
        sourceTag: 'DateTimeOriginal',
        format: '%Y%m%d_%H%M%S%%-c.%%e',
      ),
    );
    final outcome = await model.run(preview.plan);
    expect(outcome!.renamedTo, hasLength(2));
    expect(names(model.visible), ['20240115_100000.jpg', '20240115_100010.jpg']);
    expect(model.visible.every((entry) => File(entry.path).existsSync()), isTrue);
    expect(names(model.selectedEntries), ['20240115_100000.jpg', '20240115_100010.jpg']);
    expect(model.canUndoRename, isTrue);
    expect(model.undoFileCount, 2);

    final undone = await model.undoLastRename();
    expect(undone, isNotNull);
    expect(undone!.outcomes.every((item) => item.status == OutcomeStatus.renamed), isTrue, reason: undone.summary);
    expect(names(model.visible), ['x.jpg', 'y.jpg']);
    expect(names(model.selectedEntries), ['x.jpg', 'y.jpg']);
    expect(model.canUndoRename, isFalse);
    // The dates written before the rename survived the round trip.
    expect(model.visible.first.dateOriginal, DateTime(2024, 1, 15, 10));
  });

  test('a plan without work does nothing', () async {
    await model.addPaths(box.images(['a.jpg']));
    final plan = setDates(model.selectedEntries, DateTime(2024), write: model.writeOptions());
    expect(plan.hasWork, isFalse);
    expect(await model.run(plan), isNull);
    expect(model.log, isEmpty);
  });

  test('files that disappear leave the list on refresh', () async {
    final files = box.images(['a.jpg', 'b.jpg']);
    await model.addPaths(files);
    File(files[1]).deleteSync();
    await model.refresh();
    expect(names(model.files), ['a.jpg']);
  });

  test('refresh adds files that appeared in the opened folder', () async {
    box.image('a.jpg');
    await model.openFolder(box.root.path);
    expect(names(model.files), ['a.jpg']);
    box.image('b.jpg');
    await model.refresh();
    expect(names(model.files), ['a.jpg', 'b.jpg']);
  });

  test('removes the selected files from the list, not from disk', () async {
    final files = box.images(['a.jpg', 'b.jpg']);
    await model.addPaths(files);
    model.selectAll();
    model.removeSelected();
    expect(model.files, isEmpty);
    expect(model.selectedCount, 0);
    expect(File(files[0]).existsSync(), isTrue);
  });

  test('a custom rename does not bring back files removed from the list', () async {
    box.images(['a.jpg', 'b.jpg']);
    await model.openFolder(box.root.path);
    final b = model.visible.firstWhere((entry) => entry.name == 'b.jpg');
    model.toggle(b, extend: false);
    model.removeSelected();
    expect(names(model.visible), ['a.jpg']);

    model.selectAll();
    final preview = await previewRename(
      model.exiftool!,
      RenameRequest.custom(
        files: [for (final entry in model.selectedEntries) entry.path],
        text: '旅行_',
      ),
    );
    final outcome = await model.run(preview.plan);
    expect(outcome!.error, isNull);
    expect(names(model.visible), ['旅行_.jpg']);
  });

  group('without ExifTool', () {
    test('it says so instead of failing somewhere unexpected', () async {
      final folder = await Sandbox.create();
      final bare = AppModel(
        store: SettingsStore(givenPath: p.join(folder.root.path, 'settings.json')),
        locator: ExifToolLocator(isWindows: true, environment: {}, probe: (_) async => null),
      );
      addTearDown(() async {
        bare.dispose();
        await folder.dispose();
      });

      await bare.load(systemLocale: 'zh_CN');
      expect(bare.exiftool, isNull);
      expect(bare.exiftoolProblem, contains('没有找到 ExifTool'));

      folder.image('a.jpg');
      await bare.openFolder(folder.root.path);
      expect(bare.files, isEmpty);
      expect(bare.takeNotices().single, contains('没有找到 ExifTool'));

      bare.settings.exiftoolPath = p.join(folder.root.path, 'nowhere.exe');
      await bare.locateExifTool();
      expect(bare.exiftoolProblem, contains('无法运行'));
    });
  });
}
