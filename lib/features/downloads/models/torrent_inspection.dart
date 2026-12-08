/// Single file entry inside a BitTorrent / magnet payload.
class TorrentFileEntry {
  final int index;
  final String name;
  final String path;
  final int sizeBytes;

  const TorrentFileEntry({
    required this.index,
    required this.name,
    required this.path,
    required this.sizeBytes,
  });

  factory TorrentFileEntry.fromMap(Map<dynamic, dynamic> map) {
    return TorrentFileEntry(
      index: (map['index'] as num?)?.toInt() ?? 0,
      name: (map['name'] as String? ?? '').trim(),
      path: (map['path'] as String? ?? '').trim(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Metadata + file inventory returned by native [TorrentMetadataHelper].
class TorrentInspection {
  final String name;
  final String infoHash;
  final int totalBytes;
  final String? cachedPath;
  final List<TorrentFileEntry> files;

  const TorrentInspection({
    required this.name,
    required this.infoHash,
    required this.totalBytes,
    this.cachedPath,
    this.files = const [],
  });

  factory TorrentInspection.fromMap(Map<dynamic, dynamic> map) {
    final rawFiles = map['files'] as List<dynamic>? ?? const [];
    final files = rawFiles
        .whereType<Map<dynamic, dynamic>>()
        .map(TorrentFileEntry.fromMap)
        .toList();
    return TorrentInspection(
      name: (map['name'] as String? ?? 'Torrent Download').trim(),
      infoHash: (map['infoHash'] as String? ?? '').trim(),
      totalBytes: (map['totalBytes'] as num?)?.toInt() ?? 0,
      cachedPath: map['cachedPath'] as String?,
      files: files,
    );
  }
}
