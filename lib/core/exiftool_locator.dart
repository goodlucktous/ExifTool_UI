import 'dart:io';

import 'package:path/path.dart' as p;

import '../i18n/i18n.dart';
import 'process_runner.dart';

/// How the located ExifTool has to be started.
enum ExifToolKind { windowsExecutable, executable, perlScript }

/// An ExifTool that is known to start and to answer `-ver`.
class ExifToolLocation {
  const ExifToolLocation({
    required this.command,
    required this.kind,
    required this.description,
    required this.version,
  });

  /// The executable plus fixed leading arguments, e.g. `perl` and a script.
  final List<String> command;
  final ExifToolKind kind;

  /// Where it was found, for the status bar and the settings page.
  final String description;

  /// The answer to `-ver`, e.g. "13.68".
  final String version;
}

/// Runs `-ver` for a candidate and returns its answer, or null if the
/// candidate is not a usable ExifTool.
typedef VersionProbe = Future<String?> Function(List<String> command);

/// Finds ExifTool.
///
/// Order: the path from the settings, then copies shipped next to the app
/// (searched in the given roots and their parent folders), then the PATH.
/// Every candidate is started once with `-ver`; only one that answers with a
/// version number is accepted.
class ExifToolLocator {
  ExifToolLocator({
    bool? isWindows,
    Map<String, String>? environment,
    VersionProbe? probe,
  }) : _isWindows = isWindows ?? Platform.isWindows,
       _environment = environment ?? Platform.environment,
       _probe = probe ?? probeVersion;

  final bool _isWindows;
  final Map<String, String> _environment;
  final VersionProbe _probe;

  Future<ExifToolLocation?> locate({
    String? configuredPath,
    List<String> searchRoots = const [],
  }) async {
    final candidates = <_Candidate>[];
    final seen = <String>{};

    void add(List<String> command, ExifToolKind kind, String description) {
      var identity = '${kind.name} ${command.join('|')}';
      if (_isWindows) identity = identity.toLowerCase();
      if (seen.add(identity)) {
        candidates.add(_Candidate(command, kind, description));
      }
    }

    final configured = configuredPath?.trim() ?? '';
    if (configured.isNotEmpty) {
      for (final candidate in _candidatesForFile(configured)) {
        add(candidate.command, candidate.kind,
            tr('设置中指定的路径：{path}', {'path': p.normalize(p.absolute(configured))}));
      }
    }

    for (final root in searchRoots) {
      if (root.trim().isEmpty) continue;
      var directory = p.normalize(p.absolute(root));
      for (var depth = 0; depth < 8; depth++) {
        if (_isWindows) {
          final nested = p.join(directory, 'exiftool', 'exiftool.exe');
          if (File(nested).existsSync()) {
            add([nested], ExifToolKind.windowsExecutable, tr('程序目录随附：{path}', {'path': nested}));
          }
          final loose = p.join(directory, 'exiftool.exe');
          if (File(loose).existsSync()) {
            add([loose], ExifToolKind.windowsExecutable, tr('程序目录随附：{path}', {'path': loose}));
          }
        }
        final perl = _findOnPath('perl');
        if (perl != null) {
          for (final script in _bundledScripts(directory)) {
            add([perl, script], ExifToolKind.perlScript,
                tr('程序目录随附的源码（通过 Perl 运行）：{path}', {'path': script}));
          }
        }
        final parent = p.dirname(directory);
        if (parent == directory) break;
        directory = parent;
      }
    }

    final names = _isWindows ? ['exiftool.exe', 'exiftool'] : ['exiftool'];
    for (final name in names) {
      final found = _findOnPath(name);
      if (found == null) continue;
      add(
        [found],
        _isWindows ? ExifToolKind.windowsExecutable : ExifToolKind.executable,
        tr('系统 PATH 中的 ExifTool：{path}', {'path': found}),
      );
      // A copy installed from the source archive is a Perl script; without a
      // perl interpreter on PATH it can't run.
      final perl = _findOnPath('perl');
      if (perl != null && !RegExp(r'\.(exe|bat|cmd)$', caseSensitive: false).hasMatch(found)) {
        add([perl, found], ExifToolKind.perlScript,
            tr('系统 PATH 中的 ExifTool（通过 Perl 运行）：{path}', {'path': found}));
      }
    }

    for (final candidate in candidates) {
      final answer = (await _probe(candidate.command))?.trim();
      if (answer == null) continue;
      final version = _versionPattern.firstMatch(answer)?.group(0);
      // Anything may answer when a wrong program is started, or an old
      // exiftool.exe that is only the Perl library.
      if (version != null) {
        return ExifToolLocation(
          command: candidate.command,
          kind: candidate.kind,
          description: candidate.description,
          version: version,
        );
      }
    }
    return null;
  }

  static final _versionPattern = RegExp(r'\d+(\.\d+)+');

  /// The ways a file the user pointed at could be ExifTool: run directly,
  /// and (if it looks like the Perl script) run through perl.
  List<_Candidate> _candidatesForFile(String path) {
    final file = p.normalize(p.absolute(path));
    if (!File(file).existsSync()) return const [];
    final candidates = <_Candidate>[];
    final extension = p.extension(file).toLowerCase();
    final isPerlScript = extension.isEmpty || extension == '.pl' || extension == '.exiftool';
    if (!isPerlScript || !_isWindows) {
      candidates.add(_Candidate([file], _isWindows ? ExifToolKind.windowsExecutable : ExifToolKind.executable, file));
    }
    final perl = _findOnPath('perl');
    if (perl != null) candidates.add(_Candidate([perl, file], ExifToolKind.perlScript, file));
    return candidates;
  }

  /// ExifTool source trees extracted under `<dir>/exiftool-src/`.
  List<String> _bundledScripts(String directory) {
    final base = Directory(p.join(directory, 'exiftool-src'));
    if (!base.existsSync()) return const [];
    final scripts = <String>[];
    final direct = p.join(base.path, 'exiftool');
    if (File(direct).existsSync()) scripts.add(direct);
    try {
      for (final entity in base.listSync(followLinks: false)) {
        if (entity is! Directory) continue;
        final script = p.join(entity.path, 'exiftool');
        if (File(script).existsSync()) scripts.add(script);
      }
    } on FileSystemException {
      // unreadable folder: nothing to add
    }
    return scripts..sort();
  }

  /// Full path of [name] on the PATH, or null.
  String? _findOnPath(String name) {
    final searchPath = _environment['PATH'] ?? _environment['Path'] ?? '';
    final separator = _isWindows ? ';' : ':';
    final executableSuffixes = _isWindows ? const ['', '.exe', '.bat', '.cmd'] : const [''];
    for (final rawEntry in searchPath.split(separator)) {
      var entry = rawEntry.trim();
      if (entry.length >= 2 && entry.startsWith('"') && entry.endsWith('"')) {
        entry = entry.substring(1, entry.length - 1);
      }
      if (entry.isEmpty) continue;
      for (final suffix in executableSuffixes) {
        final candidate = p.join(entry, '$name$suffix');
        if (File(candidate).existsSync()) return candidate;
      }
    }
    return null;
  }

  /// Starts [command] with `-ver` and returns what it answers, or null when
  /// it could not be started.
  static Future<String?> probeVersion(List<String> command) async {
    final RunResult result;
    try {
      result = await const ProcessRunner(timeout: Duration(seconds: 30)).run(command, ['-ver']);
    } on Object {
      return null;
    }
    if (result.startFailed) return null;
    return result.stdout.trim();
  }
}

class _Candidate {
  const _Candidate(this.command, this.kind, this.description);

  final List<String> command;
  final ExifToolKind kind;
  final String description;
}
