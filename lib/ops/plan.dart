import '../core/command.dart';

/// One line of the "what will change" table shown before an operation runs.
class ChangeRow {
  const ChangeRow({
    required this.file,
    required this.field,
    required this.before,
    required this.after,
    this.problem = false,
  });

  final String file;
  final String field;
  final String before;

  /// The new value, or for a skipped file the reason it is skipped.
  final String after;

  /// True when the file is skipped and will not be touched.
  final bool problem;
}

/// Everything an operation will do, worked out before anything is written.
///
/// Building a plan touches no file. The window shows [changes] and asks for
/// confirmation; only then are [commands] run one after another and
/// [expected] checked against what ExifTool reads back.
class OpPlan {
  OpPlan({
    required this.title,
    required this.commands,
    required this.files,
    Iterable<String>? targets,
    this.changes = const [],
    this.expected = const {},
    this.note,
    this.renamedTo = const {},
    this.fileTimesChanged = false,
    this.expectBackupsGone = false,
    this.extracted,
    this.cleanup,
    this.repair,
  }) : targets = targets?.toList() ?? List.of(files);

  final String title;

  /// Run in this order, each in its own ExifTool process.
  final List<ExifCommand> commands;

  /// Every file the operation reports on, including the skipped ones. A file
  /// that only serves as a source (the reference of a copy) is not among them.
  final List<String> files;

  /// The files ExifTool is actually asked to change (a skipped file is not
  /// among them, and neither is a file that only serves as a source).
  final List<String> targets;
  final List<ChangeRow> changes;

  /// What must be true afterwards: path → tag name → value the tag must
  /// have. A null value means the tag must be gone.
  final Map<String, Map<String, Object?>> expected;

  /// Old path → new path for files that are renamed.
  final Map<String, String> renamedTo;

  /// Set when the operation writes file system dates; the option that
  /// preserves the modification time must then be switched off.
  final bool fileTimesChanged;

  /// Afterwards no target may still have a `<name>_original` backup.
  final bool expectBackupsGone;

  /// For an extraction: where the images were written and with which name
  /// suffix, so that the check can tell which files had an image.
  final ({String directory, String suffix})? extracted;

  /// An extra warning for the confirmation dialog.
  final String? note;

  /// Removes helper files once the plan has run.
  final void Function()? cleanup;

  /// The commands to run for the files that ExifTool refused to write because
  /// their embedded thumbnail cannot be read ("Error reading ThumbnailImage
  /// data in IFD1"). Such a thumbnail is broken anyway; the commands leave it
  /// out and do the same write again.
  final List<ExifCommand> Function(Iterable<String> paths)? repair;

  bool get hasWork => commands.isNotEmpty && targets.isNotEmpty;

  /// The files whose outcome is reported and whose list row is refreshed.
  Set<String> get reportedFiles => {...files, ...renamedTo.values};
}
