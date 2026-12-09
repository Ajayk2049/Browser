enum DownloadStatus {
  pending, queued, connecting, downloading, paused, completed, failed, canceled, linkExpired;

  static DownloadStatus fromString(String? value) {
    final v = value?.toLowerCase();
    if (v == 'link_expired') return DownloadStatus.linkExpired;
    return DownloadStatus.values.firstWhere((e) => e.name.toLowerCase() == v, orElse: () => DownloadStatus.pending);
  }
}

/// Represents the immutable state of a segmented download task.
/// Complies with rules.md §29.1 and §29.2 (< 200 lines).
class DownloadTask {
  final String id, url, destinationPath;
  final int segmentsCount, totalBytes, downloadedBytes, speedBytesPerSec, speedLimitBytesPerSec, uploadSpeedBytesPerSec, uploadLimitBytesPerSec, etaSeconds, elapsedSeconds, seeders, leechers, audioBytes, createdAtMs;
  final double progress;
  final DownloadStatus status;
  final String? errorMessage, dateLabel, finalUrl, audioUrl, referer;
  final bool isTorrent;
  final bool? supportsRanges;
  final List<double>? segmentProgresses;

  const DownloadTask({
    required this.id,
    required this.url,
    required this.destinationPath,
    this.segmentsCount = 8,
    this.totalBytes = -1,
    this.downloadedBytes = 0,
    this.speedBytesPerSec = 0,
    this.speedLimitBytesPerSec = 0,
    this.uploadSpeedBytesPerSec = 0,
    this.uploadLimitBytesPerSec = 0,
    this.audioBytes = 0,
    this.createdAtMs = 0,
    this.progress = 0.0,
    this.etaSeconds = 0,
    this.elapsedSeconds = 0,
    this.status = DownloadStatus.pending,
    this.errorMessage,
    this.isTorrent = false,
    this.seeders = 0,
    this.leechers = 0,
    this.dateLabel,
    this.finalUrl,
    this.audioUrl,
    this.referer,
    this.segmentProgresses,
    this.supportsRanges,
  });

  static String formatSpeed(int bps) {
    if (bps >= 1024 * 1024) return '${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    if (bps >= 1024) return '${(bps / 1024).toStringAsFixed(1)} KB/s';
    return '$bps B/s';
  }

  static String formatDuration(int sec) {
    if (sec <= 0) return '--';
    if (sec >= 3600) return '${sec ~/ 3600}h ${(sec % 3600) ~/ 60}m';
    if (sec >= 60) return '${sec ~/ 60}m ${sec % 60}s';
    return '${sec}s';
  }

  String get speedFormatted => formatSpeed(speedBytesPerSec);
  String get uploadSpeedFormatted => formatSpeed(uploadSpeedBytesPerSec);
  String get etaFormatted => formatDuration(etaSeconds);
  String get elapsedFormatted => formatDuration(elapsedSeconds);
  String get avgSpeedFormatted {
    final bytes = downloadedBytes > 0 ? downloadedBytes : (totalBytes > 0 ? totalBytes : 0);
    return (elapsedSeconds <= 0 || bytes <= 0) ? '--' : formatSpeed(bytes ~/ elapsedSeconds);
  }

  String get fileSizeFormatted {
    final bytes = totalBytes > 0 ? totalBytes : downloadedBytes;
    if (bytes >= 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  String get downloadedSizeFormatted {
    if (downloadedBytes >= 1024 * 1024 * 1024) return '${(downloadedBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    if (downloadedBytes >= 1024 * 1024) return '${(downloadedBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    if (downloadedBytes >= 1024) return '${(downloadedBytes / 1024).toStringAsFixed(1)} KB';
    return '$downloadedBytes B';
  }

  DateTime? get createdAt {
    if (createdAtMs > 0) return DateTime.fromMillisecondsSinceEpoch(createdAtMs);
    final idx = id.indexOf('_');
    final head = idx > 0 ? id.substring(0, idx) : id;
    final parsed = int.tryParse(head);
    if (parsed != null && parsed >= 1500000000000) {
      return DateTime.fromMillisecondsSinceEpoch(parsed);
    }
    return null;
  }

  String get progressPercentage => '${(progress * 100).toStringAsFixed(1)}%';

  List<double> getChunks([int fallbackCount = 8]) {
    final count = segmentsCount > 0 ? segmentsCount : fallbackCount;
    if (segmentProgresses != null && segmentProgresses!.length >= count) {
      return segmentProgresses!
          .sublist(0, count)
          .map((v) => v.clamp(0.0, 1.0))
          .toList()
        ..sort((a, b) => b.compareTo(a));
    }
    final span = 1.0 / count;
    return List.generate(count, (i) {
      final start = i * span;
      if (progress <= start) return 0.0;
      if (progress >= start + span) return 1.0;
      return ((progress - start) / span).clamp(0.0, 1.0);
    });
  }

  factory DownloadTask.fromMap(Map<dynamic, dynamic> map) {
    return DownloadTask(
      id: map['id'] as String? ?? '',
      url: map['url'] as String? ?? '',
      destinationPath: map['destinationPath'] as String? ?? '',
      segmentsCount: (map['segmentsCount'] as num?)?.toInt() ?? 8,
      totalBytes: (map['totalBytes'] as num?)?.toInt() ?? -1,
      downloadedBytes: (map['downloadedBytes'] as num?)?.toInt() ?? 0,
      speedBytesPerSec: (map['speedBytesPerSec'] as num?)?.toInt() ?? 0,
      speedLimitBytesPerSec: (map['speedLimitBytesPerSec'] as num?)?.toInt() ?? 0,
      uploadSpeedBytesPerSec: (map['uploadSpeedBytesPerSec'] as num?)?.toInt() ?? 0,
      uploadLimitBytesPerSec: (map['uploadLimitBytesPerSec'] as num?)?.toInt() ?? 0,
      progress: (map['progress'] as num?)?.toDouble() ?? 0.0,
      etaSeconds: (map['etaSeconds'] as num?)?.toInt() ?? 0,
      elapsedSeconds: (map['elapsedSeconds'] as num?)?.toInt() ?? 0,
      status: DownloadStatus.fromString(map['status'] as String?),
      errorMessage: map['errorMessage'] as String?,
      isTorrent: map['isTorrent'] as bool? ?? false,
      seeders: (map['seeders'] as num?)?.toInt() ?? 0,
      leechers: (map['leechers'] as num?)?.toInt() ?? 0,
      dateLabel: map['dateLabel'] as String?,
      finalUrl: map['finalUrl'] as String?,
      audioUrl: map['audioUrl'] as String?,
      referer: map['referer'] as String?,
      audioBytes: (map['audioBytes'] as num?)?.toInt() ?? 0,
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
      supportsRanges: map['supportsRanges'] as bool?,
      segmentProgresses: (map['segmentProgresses'] as List<dynamic>?)?.map((e) => (e as num).toDouble()).toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'url': url,
        'destinationPath': destinationPath,
        'segmentsCount': segmentsCount,
        'totalBytes': totalBytes,
        'downloadedBytes': downloadedBytes,
        'speedBytesPerSec': speedBytesPerSec,
        'speedLimitBytesPerSec': speedLimitBytesPerSec,
        'uploadSpeedBytesPerSec': uploadSpeedBytesPerSec,
        'uploadLimitBytesPerSec': uploadLimitBytesPerSec,
        'audioBytes': audioBytes,
        'createdAtMs': createdAtMs,
        'progress': progress,
        'etaSeconds': etaSeconds,
        'elapsedSeconds': elapsedSeconds,
        'status': status.name,
        'errorMessage': errorMessage,
        'isTorrent': isTorrent,
        'seeders': seeders,
        'leechers': leechers,
        'dateLabel': dateLabel,
        'finalUrl': finalUrl,
        'audioUrl': audioUrl,
        'referer': referer,
        'supportsRanges': supportsRanges,
        'segmentProgresses': segmentProgresses,
      };

  DownloadTask copyWith({
    String? id,
    String? url,
    String? destinationPath,
    int? segmentsCount,
    int? totalBytes,
    int? downloadedBytes,
    int? speedBytesPerSec,
    int? speedLimitBytesPerSec,
    int? uploadSpeedBytesPerSec,
    int? uploadLimitBytesPerSec,
    int? audioBytes,
    int? createdAtMs,
    double? progress,
    int? etaSeconds,
    int? elapsedSeconds,
    DownloadStatus? status,
    String? errorMessage,
    bool? isTorrent,
    int? seeders,
    int? leechers,
    String? dateLabel,
    String? finalUrl,
    String? audioUrl,
    String? referer,
    bool? supportsRanges,
    List<double>? segmentProgresses,
  }) {
    final dBytes = downloadedBytes ?? this.downloadedBytes;
    final tBytes = totalBytes ?? this.totalBytes;
    final prog = progress ?? (tBytes > 0 ? (dBytes / tBytes).clamp(0.0, 1.0) : this.progress);
    return DownloadTask(
      id: id ?? this.id,
      url: url ?? this.url,
      destinationPath: destinationPath ?? this.destinationPath,
      segmentsCount: segmentsCount ?? this.segmentsCount,
      totalBytes: tBytes,
      downloadedBytes: dBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      speedLimitBytesPerSec: speedLimitBytesPerSec ?? this.speedLimitBytesPerSec,
      uploadSpeedBytesPerSec: uploadSpeedBytesPerSec ?? this.uploadSpeedBytesPerSec,
      uploadLimitBytesPerSec: uploadLimitBytesPerSec ?? this.uploadLimitBytesPerSec,
      audioBytes: audioBytes ?? this.audioBytes,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      progress: prog,
      etaSeconds: etaSeconds ?? this.etaSeconds,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      isTorrent: isTorrent ?? this.isTorrent,
      seeders: seeders ?? this.seeders,
      leechers: leechers ?? this.leechers,
      dateLabel: dateLabel ?? this.dateLabel,
      finalUrl: finalUrl ?? this.finalUrl,
      audioUrl: audioUrl ?? this.audioUrl,
      referer: referer ?? this.referer,
      supportsRanges: supportsRanges ?? this.supportsRanges,
      segmentProgresses: segmentProgresses ?? this.segmentProgresses,
    );
  }
}
