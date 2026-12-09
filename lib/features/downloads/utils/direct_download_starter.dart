import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import '../services/download_preferences_service.dart';
import '../services/download_service.dart';
import '../widgets/download_started_toast.dart';
import '../widgets/duplicate_download_dialog.dart';
import 'download_category_helper.dart';
import 'download_file_icons.dart';
import 'duplicate_download_helper.dart';
import 'url_metadata_helper.dart';

/// Starts a download immediately without showing the confirmation sheet when
/// [DownloadPreferencesService.confirmBeforeDownload] is disabled.
/// Complies with rules.md §13, §25.1, and §29.2 (< 150 lines).
class DirectDownloadStarter {
  DirectDownloadStarter._();

  static Future<bool> start(
    BuildContext context, {
    required String url,
    String? audioUrl,
    int? audioBytes,
    String? suggestedFileName,
    int? totalBytes,
    String? referer,
    String? videoId,
    String? videoItag,
    String? audioItag,
    String? mediaType,
    Map<String, String>? headers,
    VoidCallback? onViewDownloads,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final router = GoRouter.maybeOf(context);
    final onView = onViewDownloads ??
        () {
          if (router != null && router.state.uri.path != '/downloads') {
            router.push('/downloads');
          }
        };

    final uri = Uri.tryParse(trimmed);
    final isGv = uri?.host.contains('googlevideo.com') == true;
    final defaultRef = isGv
        ? 'https://www.youtube.com/'
        : (uri?.host.isNotEmpty == true ? '${uri!.scheme}://${uri.host}' : '');
    final effectiveRef = (referer != null && referer.trim().isNotEmpty) ? referer.trim() : defaultRef;

    await DownloadService().requestStoragePermission();
    final publicDir = await DownloadService().getPublicDownloadDirectory();
    final storagePath = publicDir ?? (await getApplicationDocumentsDirectory()).path;
    if (storagePath.isEmpty) return false;

    var finalUrl = trimmed;
    var resolvedBytes = totalBytes ?? -1;
    var supportsResume = true;
    var fileName = (suggestedFileName ?? '').trim();
    var ext = '';

    final lower = trimmed.toLowerCase();
    final isMag = lower.startsWith('magnet:');

    if (fileName.isNotEmpty && fileName.contains('.')) {
      ext = fileName.substring(fileName.lastIndexOf('.') + 1);
      fileName = fileName.substring(0, fileName.lastIndexOf('.'));
    }

    if (fileName.isEmpty || (resolvedBytes <= 0 && !isMag)) {
      try {
        final meta = await UrlMetadataHelper.resolve(
          trimmed,
          referer: effectiveRef,
          headers: headers,
        ).timeout(const Duration(seconds: 6));
        if (meta.finalUrl.isNotEmpty && meta.finalUrl.startsWith('http')) {
          finalUrl = meta.finalUrl;
        }
        if (resolvedBytes <= 0 && meta.totalBytes > 0) {
          resolvedBytes = meta.totalBytes;
        }
        if (fileName.isEmpty) {
          fileName = meta.fileName;
          ext = meta.fileExtension;
        }
        supportsResume = meta.supportsResume;
      } catch (_) {}
    }

    if (fileName.isEmpty) {
      try {
        fileName = UrlMetadataHelper.extractCandidateName(finalUrl);
      } catch (_) {}
    }
    if (fileName.isEmpty) {
      fileName = 'download_${DateTime.now().millisecondsSinceEpoch}';
    }
    if (ext.isEmpty) {
      ext = isMag ? 'torrent' : UrlMetadataHelper.extractExtension(fileName);
    }

    fileName = sanitizeDownloadFileName(fileName, ext);
    final cleanExt = UrlMetadataHelper.extractExtension(fileName);

    final targetDir = DownloadCategoryHelper.ensureCategoryDir(
      storagePath,
      extension: cleanExt,
      url: finalUrl,
      mediaType: mediaType,
    );
    var dest = '$targetDir${Platform.pathSeparator}$fileName';
    final dupMatch = await DuplicateDownloadHelper.check(
      destinationPath: dest,
      url: finalUrl,
    );
    if (dupMatch != null) {
      if (!context.mounted) return false;
      final action = await DuplicateDownloadDialog.show(context, match: dupMatch);
      if (action == DuplicateDownloadAction.cancel) return false;
      if (action == DuplicateDownloadAction.keepBoth) {
        dest = dupMatch.numberedPath;
        fileName = dupMatch.numberedFileName;
      } else if (action == DuplicateDownloadAction.replace) {
        await DuplicateDownloadHelper.prepareReplace(dupMatch);
      }
    }

    final taskId = DuplicateDownloadHelper.nextTaskId();
    final ok = await DownloadService().startDownload(
      taskId: taskId,
      url: finalUrl,
      destinationPath: dest,
      segmentsCount: supportsResume ? DownloadPreferencesService.instance.parts : 1,
      startNow: true,
      referer: effectiveRef.isNotEmpty ? effectiveRef : null,
      totalBytes: resolvedBytes > 0 ? resolvedBytes : null,
      audioUrl: audioUrl,
      audioBytes: audioBytes,
      videoId: videoId,
      videoItag: videoItag,
      audioItag: audioItag,
      audioOnly: mediaType == 'audio',
      headers: headers,
    );

    if (ok && messenger != null) {
      final autoQueued = await DownloadService().isTaskQueued(taskId, startNow: true);
      DownloadStartedToast.show(
        messenger: messenger,
        isDark: isDark,
        fileName: fileName,
        onView: onView,
        queued: autoQueued,
        autoQueued: autoQueued,
      );
    }
    return ok;
  }
}
