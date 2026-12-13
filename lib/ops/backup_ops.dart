import '../core/command.dart';
import '../core/model/file_entry.dart';
import '../i18n/i18n.dart';
import 'plan.dart';

/// Puts the `<name>_original` backups back, replacing the edited files.
OpPlan restoreBackups(Iterable<FileEntry> files) {
  final withBackup = [for (final file in files) if (file.hasBackup) file.path];
  final without = [for (final file in files) if (!file.hasBackup) file.path];
  return OpPlan(
    title: tr('恢复备份'),
    commands: [
      ExifCommand(
        title: tr('恢复备份'),
        args: ['-restore_original', ...withBackup],
        display: ['-restore_original', summarizeFiles(withBackup)],
      ),
    ],
    files: [for (final file in files) file.path],
    targets: withBackup,
    changes: [
      for (final path in withBackup)
        ChangeRow(
          file: path,
          field: tr('备份'),
          before: tr('有备份'),
          after: tr('用备份替换当前文件'),
        ),
      for (final path in without)
        ChangeRow(
          file: path,
          field: tr('备份'),
          before: tr('没有备份'),
          after: tr('跳过：这个文件没有 _original 备份'),
          problem: true,
        ),
    ],
    expectBackupsGone: true,
    note: tr('恢复后，文件会回到第一次被修改之前的状态，之后做的所有修改都会丢失。'),
  );
}

/// Deletes the `<name>_original` backups. The `!` keeps ExifTool from asking
/// for confirmation on the console, where nobody could answer.
OpPlan deleteBackups(Iterable<FileEntry> files) {
  final withBackup = [for (final file in files) if (file.hasBackup) file.path];
  final without = [for (final file in files) if (!file.hasBackup) file.path];
  return OpPlan(
    title: tr('删除备份'),
    commands: [
      ExifCommand(
        title: tr('删除备份'),
        args: ['-delete_original!', ...withBackup],
        display: ['-delete_original!', summarizeFiles(withBackup)],
      ),
    ],
    files: [for (final file in files) file.path],
    targets: withBackup,
    changes: [
      for (final path in withBackup)
        ChangeRow(
          file: path,
          field: tr('备份'),
          before: tr('有备份'),
          after: tr('删除备份文件'),
        ),
      for (final path in without)
        ChangeRow(
          file: path,
          field: tr('备份'),
          before: tr('没有备份'),
          after: tr('跳过：这个文件没有 _original 备份'),
          problem: true,
        ),
    ],
    expectBackupsGone: true,
    note: tr('删除备份后，之前的修改就无法再撤销了。'),
  );
}
