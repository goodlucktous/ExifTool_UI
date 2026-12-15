import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/dates.dart';
import '../core/model/file_entry.dart';
import '../i18n/i18n.dart';
import 'app_theme.dart';
import 'dialogs.dart' show commandStyle;

/// A titled group of controls.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.command,
    this.trailing,
    this.icon,
  });

  final String title;

  /// One line under the title that says what the group does.
  final String? subtitle;

  /// The ExifTool command the group stands for, in a monospaced line under
  /// the subtitle: for anyone who knows the tool by its commands.
  final String? command;
  final Widget child;

  /// Something at the right edge of the title line.
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caption = subtitle;
    final line = command;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      if (caption != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(caption, style: theme.textTheme.bodySmall?.apply(color: theme.colorScheme.onSurfaceVariant)),
                        ),
                      if (line != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(line, style: commandStyle, overflow: TextOverflow.visible),
                        ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

/// The scrollable body of an operation page.
///
/// Everything on the page is built at once, as on a paper form, so it is all
/// there however small the window is. A scrollbar is shown for as long as the
/// content does not fit: without it nothing would say that there is more
/// below the edge.
class ActionPage extends StatefulWidget {
  const ActionPage({super.key, required this.children});

  final List<Widget> children;

  @override
  State<ActionPage> createState() => _ActionPageState();
}

class _ActionPageState extends State<ActionPage> {
  final _scroll = ScrollController();
  var _overflows = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Comes when the content or the window changes size, and once after the
  // first layout.
  bool _metricsChanged(ScrollMetricsNotification notification) {
    final overflows = notification.metrics.maxScrollExtent > 0;
    if (overflows != _overflows) {
      // Still inside layout here, and the scrollbar takes part in it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && overflows != _overflows) setState(() => _overflows = overflows);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
        onNotification: _metricsChanged,
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: _overflows,
          child: SingleChildScrollView(
            controller: _scroll,
            // A little more on the right: that is where the scrollbar lies,
            // so that it does not cover the edge of a card.
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
          ),
        ),
      );
}

/// A scrollable area whose scrollbar can be dragged.
///
/// A scrollable of its own has no controller for a scrollbar to hold on to.
/// [builder] gets one, for both the scrollable and its scrollbar.
class ScrollArea extends StatefulWidget {
  const ScrollArea({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController scroll) builder;

  @override
  State<ScrollArea> createState() => _ScrollAreaState();
}

class _ScrollAreaState extends State<ScrollArea> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _scroll);
}

/// A text field with its label on the left, as on a desktop form.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.width = 170,
    this.labelWidth = 74,
  });

  final String label;
  final Widget child;
  final double width;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        SizedBox(width: width, child: child),
      ],
    );
  }
}

/// A line of help text under some control.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key, this.warn = false});

  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.apply(
        color: warn ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// A small number field; [controller] belongs to the form.
class NumberField extends StatelessWidget {
  const NumberField({super.key, required this.label, required this.controller, this.width = 86, this.hint});

  final String label;
  final TextEditingController controller;
  final double width;
  final String? hint;

  /// The number typed, or null when the field is empty or not a number.
  int? get value => int.tryParse(controller.text.trim());

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontFeatures: tabularFigures),
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );
}

/// A field to type a date and a time into, with a picker for anyone who
/// prefers the mouse.
///
/// [controller] belongs to the form, which reads the text when the time
/// comes. What is accepted is what [tryParseUserDate] accepts:
/// `2024-01-15 10:30:00`, `2024:01:15 10:30`, or only a date or a time.
class DateTimeField extends StatelessWidget {
  const DateTimeField({
    super.key,
    required this.controller,
    this.label,
    this.width = 208,
  });

  final TextEditingController controller;
  final String? label;
  final double width;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final text = controller.text.trim();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: width,
              child: TextField(
                controller: controller,
                style: const TextStyle(fontFeatures: tabularFigures),
                decoration: InputDecoration(
                  labelText: label ?? tr('日期时间'),
                  hintText: '2024-01-15 10:30:00',
                  errorText: text.isNotEmpty && tryParseUserDate(text) == null ? tr('认不出这个日期') : null,
                ),
              ),
            ),
            IconButton(
              tooltip: tr('从日历选择'),
              onPressed: () => _pick(context),
              icon: const Icon(Icons.event_outlined),
            ),
          ],
        );
      },
    );
  }

  Future<void> _pick(BuildContext context) async {
    // The picker dialog needs a day within its range.
    final now = DateTime.now();
    var day = tryParseUserDate(controller.text) ?? now;
    if (day.year < 1900) day = now;
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (picked == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(day),
    );
    if (!context.mounted) return;
    controller.text = formatDisplayDate(
      DateTime(picked.year, picked.month, picked.day, time?.hour ?? day.hour, time?.minute ?? day.minute, day.second),
    );
  }
}

/// Opens a file or folder with whatever the system uses for it.
Future<void> openInSystem(String path) async {
  try {
    if (Platform.isWindows) {
      unawaited(Process.start('explorer.exe', [p.normalize(path)], mode: ProcessStartMode.detached));
    } else if (Platform.isMacOS) {
      unawaited(Process.start('open', [path], mode: ProcessStartMode.detached));
    } else {
      unawaited(Process.start('xdg-open', [path], mode: ProcessStartMode.detached));
    }
  } on ProcessException {
    // nothing registered for this kind of file: nothing to open
  }
}

/// Shows the file in its folder, selected where the system can do that.
Future<void> showInFolder(FileEntry entry) async {
  try {
    if (Platform.isWindows) {
      // `explorer /select,name` needs the arguments as one string, which
      // Process.start only produces in a shell-like mode.
      unawaited(Process.run('explorer.exe', ['/select,', p.normalize(entry.path)]));
    } else {
      await openInSystem(p.dirname(entry.path));
    }
  } on ProcessException {
    // no file manager at hand
  }
}

/// The name of a file's folder, or the whole path for a root.
String folderLabel(String folder) {
  final name = p.basename(folder);
  return name.isEmpty ? folder : name;
}

/// Says that something went into the clipboard.
void showCopied(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('已复制到剪贴板')), width: 260, duration: const Duration(seconds: 1)),
    );
