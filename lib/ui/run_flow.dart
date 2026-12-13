import 'package:material_ui/material_ui.dart';

import '../core/errors.dart';
import '../i18n/i18n.dart';
import '../ops/plan.dart';
import '../state/app_model.dart';
import 'dialogs.dart';
import 'home_screen.dart';

/// Builds a plan, shows what it will do, runs it after confirmation and
/// reports how it went.
///
/// Errors while building (a date that cannot be read, a tag name ExifTool
/// does not know) become a message; nothing has been written at that point.
Future<void> launchPlan(
  BuildContext context,
  AppModel model,
  Future<OpPlan?> Function() build,
) async {
  final OpPlan? plan;
  try {
    plan = await build();
  } on Object catch (error) {
    if (context.mounted) showError(context, error);
    return;
  }
  if (plan == null || !context.mounted) return;
  await runPlan(context, model, plan);
}

/// Shows [plan] for confirmation, runs it and reports the outcome.
Future<void> runPlan(BuildContext context, AppModel model, OpPlan plan) async {
  if (!context.mounted) return;
  final executable = model.exiftool?.location.command.join(' ') ?? 'exiftool';
  if (!plan.hasWork) {
    // Nothing would be written, but the list says why each file is skipped.
    await showDialog<void>(
      context: context,
      builder: (_) => PreviewDialog(plan: plan, executable: executable),
    );
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => PreviewDialog(plan: plan, executable: executable),
  );
  if (confirmed != true) return;
  final outcome = await model.run(plan);
  if (outcome == null || !context.mounted) return;
  final quiet = outcome.problems.isEmpty && outcome.skipped.isEmpty;
  if (quiet) {
    showSnack(context, tr('完成：{summary}', {'summary': outcome.summary}));
    return;
  }
  final showLog = await showDialog<bool>(
    context: context,
    builder: (_) => ResultDialog(outcome: outcome),
  );
  if (showLog == true && context.mounted) HomeScreen.of(context)?.showLog();
}

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Puts the files of the last rename back and says how it went.
Future<void> undoRename(BuildContext context, AppModel model) async {
  final outcome = await model.undoLastRename();
  if (outcome == null || !context.mounted) return;
  if (outcome.problems.isEmpty && outcome.skipped.isEmpty) {
    showSnack(context, tr('已改回原来的名字：{summary}', {'summary': outcome.summary}));
    return;
  }
  final log = await showDialog<bool>(context: context, builder: (_) => ResultDialog(outcome: outcome));
  if (log == true && context.mounted) HomeScreen.of(context)?.showLog();
}

Future<void> showError(BuildContext context, Object error) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('无法执行')),
        content: SelectableText(describeError(error)),
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('关闭'))),
        ],
      ),
    );
