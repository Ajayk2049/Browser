import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../models/download_task.dart';

/// Shared image-extension detection for download file-type icons.
const Set<String> imageFileExtensions = {
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'bmp',
  'heic',
  'heif',
  'svg',
  'avif',
  'tif',
  'tiff',
};

/// True for a full file name (`photo.jpg`) or a bare extension (`jpg`).
bool isImageFileName(String name) {
  final lower = name.toLowerCase();
  final dot = lower.lastIndexOf('.');
  final ext = dot >= 0 ? lower.substring(dot + 1) : lower;
  return imageFileExtensions.contains(ext);
}

bool isVideoFileName(String lower) =>
    lower.endsWith('.mp4') ||
    lower.endsWith('.mkv') ||
    lower.endsWith('.webm') ||
    lower.endsWith('.avi') ||
    lower.endsWith('.mov') ||
    lower.endsWith('.m4v') ||
    lower.endsWith('.ts') ||
    lower.endsWith('.m3u8') ||
    lower.endsWith('.mpd');

bool isYouTubeDownloadTask(DownloadTask task) {
  final haystack = '${task.url} ${task.referer ?? ''} ${task.audioUrl ?? ''}'.toLowerCase();
  return haystack.contains('youtube.com') ||
      haystack.contains('youtu.be') ||
      haystack.contains('googlevideo.com');
}

/// Extracts a clean filename from a URL (ignoring query/fragment).
String _extractUrlFileName(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) return '';
  final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segs.isNotEmpty) return segs.last;
  return uri.queryParameters['filename'] ??
      uri.queryParameters['file'] ??
      uri.queryParameters['name'] ??
      '';
}

/// Sanitizes [rawName] while preserving a real file extension (never chopping
/// `.mkv` / `.mp4` / `.zip` off filenames longer than [maxLength]).
String sanitizeDownloadFileName(
  String rawName,
  String preferredExt, {
  int maxLength = 120,
}) {
  var name = rawName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  if (name.isEmpty) name = 'download_${DateTime.now().millisecondsSinceEpoch}';

  String extFromName(String value) {
    final dot = value.lastIndexOf('.');
    if (dot <= 0 || dot >= value.length - 1) return '';
    final ext = value.substring(dot + 1).trim();
    if (ext.length > 6 || !RegExp(r'^[a-zA-Z0-9]+$').hasMatch(ext)) return '';
    return ext;
  }

  final nameExt = extFromName(name);
  final pref = preferredExt.replaceAll('.', '').trim();
  final cleanExt = (pref.isNotEmpty && pref.toLowerCase() != 'bin')
      ? pref
      : (nameExt.isNotEmpty ? nameExt : pref);

  if (cleanExt.isEmpty) {
    return name.length > maxLength ? name.substring(0, maxLength).trim() : name;
  }

  final suffix = '.${cleanExt.toLowerCase()}';
  var stem = name.toLowerCase().endsWith(suffix)
      ? name.substring(0, name.length - suffix.length).trimRight()
      : (nameExt.isNotEmpty && name.length > maxLength
          ? name.substring(0, name.length - nameExt.length - 1).trimRight()
          : name);
  final maxStem = (maxLength - cleanExt.length - 1).clamp(16, maxLength);
  if (stem.length > maxStem) stem = stem.substring(0, maxStem).trimRight();
  return '$stem.$cleanExt';
}

IconData _resolveIconFromName(DownloadTask task, String name) {
  if (task.isTorrent || task.url.startsWith('magnet:?')) return PhosphorIcons.magnet;
  final lower = name.toLowerCase();
  if (lower.endsWith('.torrent')) return PhosphorIcons.magnet;
  if (lower.endsWith('.iso') || lower.endsWith('.img') || lower.endsWith('.dmg')) return PhosphorIcons.disc;
  if (lower.endsWith('.flac') || lower.endsWith('.mp3') || lower.endsWith('.wav') || lower.endsWith('.m4a')) {
    return PhosphorIcons.musicNote;
  }
  if (lower.endsWith('.pdf')) return PhosphorIcons.filePdf;
  if (lower.endsWith('.doc') || lower.endsWith('.docx') || lower.endsWith('.txt')) return PhosphorIcons.fileText;
  if (isImageFileName(lower)) return PhosphorIcons.image;
  if (isVideoFileName(lower)) {
    return isYouTubeDownloadTask(task) ? PhosphorIcons.youtubeLogo : PhosphorIcons.video;
  }
  if (lower.endsWith('.zip')) return PhosphorIcons.fileZip;
  if (lower.endsWith('.rar')) return PhosphorIcons.fileArchive;
  if (lower.endsWith('.7z') || lower.endsWith('.tar')) return PhosphorIcons.archive;
  return PhosphorIcons.file;
}

/// Resolves the Phosphor icon representing a download task's file type.
IconData resolveDownloadFileIcon(DownloadTask task, String name) {
  final primary = _resolveIconFromName(task, name);
  if (primary != PhosphorIcons.file) return primary;
  final fallbackSource = (task.finalUrl?.isNotEmpty == true ? task.finalUrl! : task.url);
  if (fallbackSource.isNotEmpty) {
    final urlName = _extractUrlFileName(fallbackSource);
    if (urlName.isNotEmpty) {
      final secondary = _resolveIconFromName(task, urlName);
      if (secondary != PhosphorIcons.file) return secondary;
    }
  }
  return primary;
}
