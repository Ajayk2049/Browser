import '../models/download_task.dart';
import '../services/download_preferences_service.dart';

enum DownloadFilter { all, completed, pending, media, documents, archives }

/// Filters [tasks] by the active [filter] chip.
List<DownloadTask> filterDownloadTasks(Iterable<DownloadTask> tasks, DownloadFilter filter) {
  final list = tasks.toList();
  bool matchExt(DownloadTask t, List<String> exts) {
    final l = (t.destinationPath.isNotEmpty ? t.destinationPath : t.url).toLowerCase();
    return exts.any(l.endsWith);
  }
  switch (filter) {
    case DownloadFilter.all:
      return list;
    case DownloadFilter.completed:
      return list.where((t) => t.status == DownloadStatus.completed).toList();
    case DownloadFilter.pending:
      return list.where((t) => t.status != DownloadStatus.completed && t.status != DownloadStatus.canceled).toList();
    case DownloadFilter.media:
      return list.where((t) => matchExt(t, const ['.mp3', '.flac', '.wav', '.mp4', '.mkv'])).toList();
    case DownloadFilter.documents:
      return list.where((t) => matchExt(t, const ['.pdf', '.doc', '.docx', '.txt'])).toList();
    case DownloadFilter.archives:
      return list.where((t) => matchExt(t, const ['.iso', '.zip', '.rar', '.tar'])).toList();
  }
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

sealed class DownloadListEntry {
  const DownloadListEntry();
}

class DownloadDateHeader extends DownloadListEntry {
  final String label;
  final int count;

  const DownloadDateHeader(this.label, this.count);
}

class DownloadTaskEntry extends DownloadListEntry {
  final DownloadTask task;

  const DownloadTaskEntry(this.task);
}

/// Extracts a human-readable filename from [task]'s path or URL.
String extractDownloadFileName(DownloadTask task) {
  final raw = task.destinationPath.isNotEmpty ? task.destinationPath : task.url;
  if (task.destinationPath.isNotEmpty) {
    final parts = raw.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.last;
  }
  final parsed = Uri.tryParse(task.url)?.pathSegments.where((s) => s.isNotEmpty).toList();
  if (parsed != null && parsed.isNotEmpty) return parsed.last;
  return 'download_${task.id}';
}

/// Effective size in bytes used for sorting (falls back to downloaded bytes when total is unknown).
int effectiveDownloadSize(DownloadTask task) =>
    task.totalBytes > 0 ? task.totalBytes : task.downloadedBytes;

String formatDownloadDayHeader(DateTime day, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final target = DateTime(day.year, day.month, day.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) return 'TODAY';
  if (diff == 1) return 'YESTERDAY';
  return '${_months[target.month - 1].toUpperCase()} ${target.day}, ${target.year}';
}

String formatDownloadTaskDateLabel(DownloadTask task, {DateTime? now}) {
  final explicit = task.dateLabel;
  if (explicit != null && explicit.isNotEmpty) return explicit;
  final dt = task.createdAt;
  if (dt == null) return 'Earlier';
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  if (diff == 0) return 'Today, $hour12:$min $period';
  if (diff == 1) return 'Yesterday, $hour12:$min $period';
  return '${_months[dt.month - 1]} ${dt.day}, ${dt.year}';
}

int _taskTimestampMs(DownloadTask task) =>
    task.createdAt?.millisecondsSinceEpoch ?? task.createdAtMs;

int _compareTasks(DownloadTask a, DownloadTask b, DownloadSortBy sortBy) {
  switch (sortBy) {
    case DownloadSortBy.date:
      final byDate = _taskTimestampMs(b).compareTo(_taskTimestampMs(a));
      if (byDate != 0) return byDate;
      return extractDownloadFileName(a).toLowerCase().compareTo(extractDownloadFileName(b).toLowerCase());
    case DownloadSortBy.name:
      final byName = extractDownloadFileName(a).toLowerCase().compareTo(extractDownloadFileName(b).toLowerCase());
      if (byName != 0) return byName;
      return _taskTimestampMs(b).compareTo(_taskTimestampMs(a));
    case DownloadSortBy.size:
      final bySize = effectiveDownloadSize(b).compareTo(effectiveDownloadSize(a));
      if (bySize != 0) return bySize;
      return extractDownloadFileName(a).toLowerCase().compareTo(extractDownloadFileName(b).toLowerCase());
  }
}

/// Groups [tasks] by calendar day (newest day first) and sorts items within each date group.
List<DownloadListEntry> buildGroupedDownloadEntries(
  List<DownloadTask> tasks, {
  required DownloadSortBy sortBy,
  DateTime? now,
}) {
  final dated = <DateTime, List<DownloadTask>>{};
  final undated = <DownloadTask>[];

  for (final task in tasks) {
    final dt = task.createdAt;
    if (dt == null) {
      undated.add(task);
    } else {
      final day = DateTime(dt.year, dt.month, dt.day);
      dated.putIfAbsent(day, () => <DownloadTask>[]).add(task);
    }
  }

  final sortedDays = dated.keys.toList()..sort((a, b) => b.compareTo(a));
  final entries = <DownloadListEntry>[];

  for (final day in sortedDays) {
    final group = dated[day]!..sort((a, b) => _compareTasks(a, b, sortBy));
    entries.add(DownloadDateHeader(formatDownloadDayHeader(day, now: now), group.length));
    for (final task in group) {
      entries.add(DownloadTaskEntry(task));
    }
  }

  if (undated.isNotEmpty) {
    undated.sort((a, b) => _compareTasks(a, b, sortBy));
    entries.add(DownloadDateHeader('EARLIER', undated.length));
    for (final task in undated) {
      entries.add(DownloadTaskEntry(task));
    }
  }

  return entries;
}

/// Computes 1-based FIFO queue positions for tasks in [DownloadStatus.queued].
Map<String, int> buildQueuedTaskPositions(Iterable<DownloadTask> tasks) {
  final queued = tasks.where((t) => t.status == DownloadStatus.queued).toList()
    ..sort((a, b) => _taskTimestampMs(a).compareTo(_taskTimestampMs(b)));
  return <String, int>{
    for (var i = 0; i < queued.length; i++) queued[i].id: i + 1,
  };
}
