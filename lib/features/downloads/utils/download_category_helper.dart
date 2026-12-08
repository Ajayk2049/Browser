import 'dart:io';
import '../services/download_preferences_service.dart';

/// Maps downloads to categorized folders inside `Download/Dab Browser/`.
/// Complies with rules.md §13 and §29.2 (< 100 lines).
class DownloadCategoryHelper {
  DownloadCategoryHelper._();

  static const List<String> folders = [
    'Videos',
    'Audio',
    'Documents',
    'Images',
    'Torrents',
    'Others',
  ];

  static const Set<String> _videoExts = {
    'mp4', 'mkv', 'webm', 'avi', 'mov', 'm4v', 'flv', 'ts', '3gp', 'wmv', 'm3u8', 'mpd',
  };

  static const Set<String> _audioExts = {
    'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus', 'wma', 'amr', 'mid',
  };

  static const Set<String> _imageExts = {
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg', 'heic', 'heif', 'ico', 'tiff',
  };

  static const Set<String> _documentExts = {
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'rtf', 'csv', 'odt', 'epub', 'md', 'json', 'xml',
  };

  static String resolveCategory({
    required String extension,
    String? url,
    String? mediaType,
  }) {
    final ext = extension.replaceAll('.', '').trim().toLowerCase();
    if ((url != null && DownloadPreferencesService.isTorrentOrMagnet(url)) || ext == 'torrent') {
      return 'Torrents';
    }
    final mt = mediaType?.trim().toLowerCase();
    if (_videoExts.contains(ext) || mt == 'video' || mt == 'stream') return 'Videos';
    if (_audioExts.contains(ext) || mt == 'audio') return 'Audio';
    if (_imageExts.contains(ext)) return 'Images';
    if (_documentExts.contains(ext)) return 'Documents';
    return 'Others';
  }

  static void ensureFoldersExist(String baseDir) {
    if (baseDir.isEmpty) return;
    for (final folder in folders) {
      try {
        Directory('$baseDir${Platform.pathSeparator}$folder').createSync(recursive: true);
      } catch (_) {}
    }
  }

  static String categoryPath(
    String baseDir, {
    required String extension,
    String? url,
    String? mediaType,
  }) {
    if (baseDir.isEmpty) return baseDir;
    final category = resolveCategory(extension: extension, url: url, mediaType: mediaType);
    return '$baseDir${Platform.pathSeparator}$category';
  }

  static String ensureCategoryDir(
    String baseDir, {
    required String extension,
    String? url,
    String? mediaType,
  }) {
    ensureFoldersExist(baseDir);
    final dirPath = categoryPath(baseDir, extension: extension, url: url, mediaType: mediaType);
    if (dirPath.isNotEmpty) {
      try {
        Directory(dirPath).createSync(recursive: true);
      } catch (_) {}
    }
    return dirPath;
  }
}
