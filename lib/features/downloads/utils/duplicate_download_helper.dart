import 'dart:io';
import 'package:flutter/services.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';

/// Result of checking whether a proposed download collides with an existing
/// file on disk or an existing task in [DownloadService].
class DuplicateDownloadMatch {
  final String originalPath;
  final String originalFileName;
  final String numberedPath;
  final String numberedFileName;
  final List<DownloadTask> matchingTasks;
  final bool existsOnDisk;

  const DuplicateDownloadMatch({
    required this.originalPath,
    required this.originalFileName,
    required this.numberedPath,
    required this.numberedFileName,
    required this.matchingTasks,
    required this.existsOnDisk,
  });

  bool get hasActiveTask => matchingTasks.any(
        (t) =>
            t.status == DownloadStatus.downloading ||
            t.status == DownloadStatus.connecting ||
            t.status == DownloadStatus.queued ||
            t.status == DownloadStatus.paused ||
            t.status == DownloadStatus.linkExpired,
      );
}

/// Detects duplicate links / existing destination files, generates `(1)`-style
/// unique filenames, and cleans up replaced tasks/files before restart.
/// Complies with rules.md §13 and §29.2 (< 200 lines).
class DuplicateDownloadHelper {
  DuplicateDownloadHelper._();

  static const MethodChannel _channel = MethodChannel('com.dab/downloader');
  static int _taskSeq = 0;

  static String nextTaskId() =>
      '${DateTime.now().millisecondsSinceEpoch}_${_taskSeq++}';

  static String normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.toLowerCase().startsWith('magnet:')) {
      final xt = Uri.tryParse(trimmed)?.queryParameters['xt']?.trim().toLowerCase();
      if (xt != null && xt.isNotEmpty) return 'magnet:$xt';
      return trimmed.toLowerCase();
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return trimmed.toLowerCase();
    var path = uri.path;
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return uri
        .replace(
          scheme: uri.scheme.toLowerCase(),
          host: uri.host.toLowerCase(),
          path: path,
          fragment: '',
        )
        .toString();
  }

  static String _normalizePath(String path) => path.replaceAll('\\', '/').toLowerCase();

  static bool _pathMatches(String a, String b) =>
      a.isNotEmpty && b.isNotEmpty && _normalizePath(a) == _normalizePath(b);

  static String _baseName(String path) {
    final parts = path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? path : parts.last;
  }

  static bool _existsAt(String path) {
    try {
      return File(path).existsSync() ||
          Directory(path).existsSync() ||
          File('$path.part').existsSync() ||
          File('$path.audio.part').existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Resolves the next non-colliding numbered path (e.g. `movie (1).mp4`).
  static String resolveUniquePath(
    String desiredPath, {
    Iterable<DownloadTask> existingTasks = const [],
    bool Function(String path)? existsCheck,
  }) {
    final sep = desiredPath.contains('\\') && !desiredPath.contains('/') ? '\\' : '/';
    final lastSep = desiredPath.lastIndexOf(RegExp(r'[/\\]'));
    final dir = lastSep >= 0 ? desiredPath.substring(0, lastSep) : '';
    final name = lastSep >= 0 ? desiredPath.substring(lastSep + 1) : desiredPath;

    final dot = name.lastIndexOf('.');
    final hasExt = dot > 0 && dot < name.length - 1;
    final rawStem = hasExt ? name.substring(0, dot) : name;
    final ext = hasExt ? name.substring(dot) : '';

    final suffixMatch = RegExp(r'^(.*?)\s*\(\d+\)$').firstMatch(rawStem);
    final baseStem = (suffixMatch != null && (suffixMatch.group(1)?.trim().isNotEmpty ?? false))
        ? suffixMatch.group(1)!.trimRight()
        : rawStem;

    final taskPaths = existingTasks
        .where((t) => t.status != DownloadStatus.canceled && t.destinationPath.isNotEmpty)
        .map((t) => _normalizePath(t.destinationPath))
        .toSet();
    final checkDisk = existsCheck ?? _existsAt;

    var index = 1;
    while (true) {
      final candidateName = '$baseStem ($index)$ext';
      final candidatePath = dir.isNotEmpty ? '$dir$sep$candidateName' : candidateName;
      if (!checkDisk(candidatePath) && !taskPaths.contains(_normalizePath(candidatePath))) {
        return candidatePath;
      }
      index++;
    }
  }

  /// Checks whether [destinationPath] or [url] collides with an existing
  /// download task or file on disk. Returns `null` when clear to start.
  static Future<DuplicateDownloadMatch?> check({
    required String destinationPath,
    required String url,
    Iterable<DownloadTask>? activeTasksOverride,
    bool Function(String path)? existsCheck,
  }) async {
    final tasks = (activeTasksOverride ?? await DownloadService().getActiveTasks())
        .where((t) => t.status != DownloadStatus.canceled)
        .toList();
    final normUrl = normalizeUrl(url);

    final matchingTasks = tasks.where((t) {
      if (_pathMatches(t.destinationPath, destinationPath)) return true;
      if (normUrl.isEmpty) return false;
      if (normalizeUrl(t.url) == normUrl) return true;
      if (t.finalUrl != null && normalizeUrl(t.finalUrl!) == normUrl) return true;
      return false;
    }).toList();

    final checkDisk = existsCheck ?? _existsAt;
    final existsOnDisk = checkDisk(destinationPath);
    if (matchingTasks.isEmpty && !existsOnDisk) return null;

    final numberedPath = resolveUniquePath(destinationPath, existingTasks: tasks, existsCheck: checkDisk);
    return DuplicateDownloadMatch(
      originalPath: destinationPath,
      originalFileName: _baseName(destinationPath),
      numberedPath: numberedPath,
      numberedFileName: _baseName(numberedPath),
      matchingTasks: matchingTasks,
      existsOnDisk: existsOnDisk,
    );
  }

  /// Removes conflicting tasks and deletes existing disk files/parts prior to
  /// starting a replacement download.
  static Future<void> prepareReplace(DuplicateDownloadMatch match) async {
    for (final task in match.matchingTasks) {
      try {
        await DownloadService().deleteDownload(task.id, deleteFile: true);
      } catch (_) {}
    }
    for (final path in [
      match.originalPath,
      '${match.originalPath}.part',
      '${match.originalPath}.audio.part',
    ]) {
      await _deletePath(path);
    }
    if (match.hasActiveTask) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  static Future<void> _deletePath(String path) async {
    if (path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
      final d = Directory(path);
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
    try {
      await _channel.invokeMethod<bool>('deleteFileIfExists', {'path': path});
    } catch (_) {}
  }
}
