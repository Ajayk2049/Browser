import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../models/torrent_inspection.dart';
import '../services/download_preferences_service.dart';
import '../services/download_service.dart';
import '../utils/direct_download_starter.dart';
import '../utils/download_category_helper.dart';
import '../utils/download_file_icons.dart';
import '../utils/duplicate_download_helper.dart';
import '../utils/url_metadata_helper.dart';
import '../../browser/utils/platform_view_rendering.dart';
import 'download_start_dossier.dart';
import 'download_started_toast.dart';
import 'duplicate_download_dialog.dart';
import 'torrent_file_picker_modal.dart';

/// "Download dossier" start sheet.
///
/// Replaces the old 1DM+-style form with a ticket-like review surface: a file
/// identity header, a three-cell manifest strip, a real storage-headroom meter
/// and a split Queue / Start action bar. Every field and control from the old
/// dialog is preserved (source URL, referer, save-as name, extension, size,
/// storage path, resume support, queue vs start).
class AddDownloadDialog extends StatefulWidget {
  final String? initialUrl, audioUrl, suggestedFileName, referer, videoId, videoItag, audioItag, mediaType;
  final int? totalBytes, audioBytes;
  final Map<String, String>? headers;
  final VoidCallback? onViewDownloads;

  const AddDownloadDialog({
    super.key,
    this.initialUrl,
    this.audioUrl,
    this.audioBytes,
    this.suggestedFileName,
    this.totalBytes,
    this.referer,
    this.videoId,
    this.videoItag,
    this.audioItag,
    this.mediaType,
    this.headers,
    this.onViewDownloads,
  });

  static Future<bool?> show(
    BuildContext context, {
    String? initialUrl,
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
    final prefs = DownloadPreferencesService.instance;
    if (!prefs.isInitialized) {
      await prefs.init();
      if (!context.mounted) return null;
    }
    final trimmedUrl = initialUrl?.trim() ?? '';
    if (trimmedUrl.isNotEmpty && !prefs.shouldConfirmDownload(trimmedUrl)) {
      return DirectDownloadStarter.start(
        context,
        url: trimmedUrl,
        audioUrl: audioUrl,
        audioBytes: audioBytes,
        suggestedFileName: suggestedFileName,
        totalBytes: totalBytes,
        referer: referer,
        videoId: videoId,
        videoItag: videoItag,
        audioItag: audioItag,
        mediaType: mediaType,
        headers: headers,
        onViewDownloads: onViewDownloads,
      );
    }
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      sheetAnimationStyle: PlatformViewRendering.overlayAnimationStyle,
      builder: (_) => AddDownloadDialog(
        initialUrl: initialUrl,
        audioUrl: audioUrl,
        audioBytes: audioBytes,
        suggestedFileName: suggestedFileName,
        totalBytes: totalBytes,
        referer: referer,
        videoId: videoId,
        videoItag: videoItag,
        audioItag: audioItag,
        mediaType: mediaType,
        headers: headers,
        onViewDownloads: onViewDownloads,
      ),
    );
  }

  @override
  State<AddDownloadDialog> createState() => _AddDownloadDialogState();
}

class _AddDownloadDialogState extends State<AddDownloadDialog> {
  late final TextEditingController _urlCtrl, _refCtrl, _nameCtrl;
  Timer? _debounceTimer, _copiedTimer;
  late Future<void> _storageFuture;

  String _ext = 'bin';
  String _sizeText = 'Resolving file info...';
  String _storagePath = '';
  int _resolvedTotalBytes = -1;
  int _availableBytes = 0, _totalBytes = 0;
  bool _supportsResume = true;
  bool _isProbing = false;
  bool _isSubmitting = false;
  bool _advancedOpen = false;
  bool _pathCopied = false;
  bool _suppressUrlProbe = false;
  bool _isProbingTorrent = false;
  String? _errorText;
  List<TorrentFileEntry> _torrentFiles = const [];
  Set<int> _selectedFileIndices = <int>{};

  @override
  void initState() {
    super.initState();
    final url = widget.initialUrl ?? '';
    _urlCtrl = TextEditingController(text: url);

    final uri = Uri.tryParse(url);
    final isGv = uri?.host.contains('googlevideo.com') == true;
    final defaultRef = isGv
        ? 'https://www.youtube.com/'
        : (uri?.host.isNotEmpty == true ? '${uri!.scheme}://${uri.host}' : '');
    _refCtrl = TextEditingController(
      text: widget.referer?.isNotEmpty == true ? widget.referer! : defaultRef,
    );

    final isMag = url.toLowerCase().startsWith('magnet:');
    final isTor = DownloadPreferencesService.isTorrentOrMagnet(url);
    String cand = widget.suggestedFileName ?? '';
    if (cand.isNotEmpty && cand.contains('.')) {
      _ext = cand.substring(cand.lastIndexOf('.') + 1);
      cand = cand.substring(0, cand.lastIndexOf('.'));
    } else if (cand.isEmpty && url.isNotEmpty) {
      try {
        cand = UrlMetadataHelper.extractCandidateName(url);
      } catch (_) {}
      if (isTor) {
        cand = cand.replaceFirst(RegExp(r'^\d{10,}_'), '');
        if (cand.toLowerCase().endsWith('.torrent')) {
          cand = cand.substring(0, cand.length - '.torrent'.length);
        }
        _ext = 'torrent';
      } else {
        _ext = UrlMetadataHelper.extractExtension(cand);
      }
    }
    _nameCtrl = TextEditingController(text: cand);
    _nameCtrl.addListener(_syncExtensionFromName);
    _urlCtrl.addListener(_onUrlChanged);

    if (widget.totalBytes != null && widget.totalBytes! > 0) {
      _resolvedTotalBytes = widget.totalBytes!;
      _sizeText = formatDossierBytes(_resolvedTotalBytes);
    } else if (url.isNotEmpty) {
      _isProbing = true;
      _isProbingTorrent = isTor;
      _sizeText = isMag ? 'Connecting to trackers...' : 'Resolving file info...';
    }
    _storageFuture = _initStorage();
    if (url.isNotEmpty && (widget.totalBytes == null || isTor)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _probe(url);
      });
    }
  }

  void _syncExtensionFromName() {
    if (!mounted) return;
    final ext = _extensionOf(_nameCtrl.text);
    if (ext != null && ext != _ext) setState(() => _ext = ext);
  }

  String? _extensionOf(String name) {
    final trimmed = name.trim();
    final dot = trimmed.lastIndexOf('.');
    if (dot <= 0 || dot >= trimmed.length - 1) return null;
    final ext = trimmed.substring(dot + 1).toLowerCase();
    if (ext.length > 6 || !RegExp(r'^[a-z0-9]+$').hasMatch(ext)) return null;
    return ext;
  }

  void _onUrlChanged() {
    if (_suppressUrlProbe) return;
    final url = _urlCtrl.text.trim();
    final lower = url.toLowerCase();
    final isTor = DownloadPreferencesService.isTorrentOrMagnet(url);
    if (url.isEmpty ||
        !(lower.startsWith('http://') ||
            lower.startsWith('https://') ||
            lower.startsWith('magnet:') ||
            lower.startsWith('file://') ||
            lower.endsWith('.torrent'))) {
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty && _refCtrl.text.isEmpty) {
      _refCtrl.text = uri.host.contains('googlevideo.com') ? '' : '${uri.scheme}://${uri.host}';
    }
    final cand = UrlMetadataHelper.extractCandidateName(url);
    setState(() {
      if (_nameCtrl.text.isEmpty ||
          _nameCtrl.text.startsWith('download_') ||
          _nameCtrl.text == 'Resolving title...') {
        _nameCtrl.text = cand;
      }
      _ext = isTor && !_nameCtrl.text.contains('.')
          ? 'torrent'
          : UrlMetadataHelper.extractExtension(_nameCtrl.text.isNotEmpty ? _nameCtrl.text : cand);
      _torrentFiles = const [];
      _selectedFileIndices = <int>{};
      if (_errorText != null) _errorText = null;
    });
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _probe(url);
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _copiedTimer?.cancel();
    _urlCtrl.dispose();
    _refCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _initStorage() async {
    try {
      await DownloadService().requestStoragePermission();
      final publicDir = await DownloadService().getPublicDownloadDirectory();
      _storagePath = publicDir ?? (await getApplicationDocumentsDirectory()).path;
      final space = await DownloadService().getDiskSpace(_storagePath);
      final a = space['available'] ?? 0, t = space['total'] ?? 0;
      if (mounted) {
        setState(() {
          _availableBytes = a;
          _totalBytes = t;
        });
      }
    } catch (_) {}
  }

  Future<void> _probe(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    final isMag = trimmed.toLowerCase().startsWith('magnet:');
    final isTor = DownloadPreferencesService.isTorrentOrMagnet(trimmed);
    if (mounted) {
      setState(() {
        _isProbing = true;
        _isProbingTorrent = isTor;
        _sizeText = isMag ? 'Connecting to trackers...' : 'Resolving file info...';
      });
    }
    if (isTor) {
      try {
        final inspection = await DownloadService().inspectTorrent(
          trimmed,
          referer: _refCtrl.text.trim(),
          headers: widget.headers,
        );
        if (!mounted || trimmed != _urlCtrl.text.trim()) return;
        if (inspection != null && inspection.files.isNotEmpty) {
          final allIndices = inspection.files.map((f) => f.index).toSet();
          final total = inspection.files.fold<int>(0, (s, f) => s + f.sizeBytes);
          setState(() {
            _torrentFiles = inspection.files;
            _selectedFileIndices = allIndices;
            _resolvedTotalBytes = total > 0 ? total : inspection.totalBytes;
            _sizeText = formatDossierBytes(_resolvedTotalBytes);
            if ((widget.suggestedFileName == null || widget.suggestedFileName!.isEmpty) &&
                inspection.name.isNotEmpty) {
              _nameCtrl.text = inspection.name;
              _ext = 'torrent';
            }
            _supportsResume = true;
          });
          return;
        }
      } catch (_) {
      } finally {
        if (mounted) setState(() => _isProbingTorrent = false);
      }
    }
    if (isMag) await Future<void>.delayed(const Duration(milliseconds: 600));
    try {
      final meta = await UrlMetadataHelper.resolve(trimmed, referer: _refCtrl.text.trim(), headers: widget.headers);
      if (!mounted || trimmed != _urlCtrl.text.trim()) return;
      setState(() {
        if (_resolvedTotalBytes <= 0 && meta.totalBytes > 0) {
          _resolvedTotalBytes = meta.totalBytes;
          _sizeText = formatDossierBytes(meta.totalBytes);
        }
        if (widget.suggestedFileName == null || widget.suggestedFileName!.isEmpty) {
          _nameCtrl.text = meta.fileName;
          if (meta.fileExtension != 'bin' || _ext.isEmpty || _ext == 'bin') {
            _ext = meta.fileExtension;
          }
          _sizeText = meta.totalBytes > 0
              ? formatDossierBytes(meta.totalBytes)
              : 'Stream (size resolved while downloading)';
        } else if (meta.totalBytes <= 0) {
          _sizeText = 'Stream (size resolved while downloading)';
        }
        _supportsResume = meta.supportsResume;
        if (meta.finalUrl.isNotEmpty && meta.finalUrl != trimmed && meta.finalUrl.startsWith('http')) {
          _suppressUrlProbe = true;
          _refCtrl.text = trimmed;
          _urlCtrl.text = meta.finalUrl;
          _suppressUrlProbe = false;
        }
      });
    } catch (_) {
      if (mounted && trimmed == _urlCtrl.text.trim()) setState(() => _sizeText = 'Unknown size');
    } finally {
      if (mounted) setState(() => _isProbing = false);
    }
  }

  Future<void> _submit({required bool startNow}) async {
    if (_isSubmitting) return;
    final rawUrl = _urlCtrl.text.trim();
    if (rawUrl.isEmpty) {
      setState(() => _errorText = 'Paste a download link to continue.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    if (_storagePath.isEmpty) await _storageFuture;
    if (!mounted) return;
    if (_storagePath.isEmpty) {
      setState(() {
        _isSubmitting = false;
        _errorText = 'The download folder is not ready yet. Try again in a moment.';
      });
      return;
    }

    var fileName = _nameCtrl.text.trim();
    if (fileName.isEmpty) {
      fileName = widget.suggestedFileName ?? UrlMetadataHelper.extractCandidateName(rawUrl);
    }
    fileName = sanitizeDownloadFileName(fileName, _ext);
    final cleanExt = UrlMetadataHelper.extractExtension(fileName);
    final targetDir = DownloadCategoryHelper.ensureCategoryDir(
      _storagePath,
      extension: cleanExt,
      url: rawUrl,
      mediaType: widget.mediaType,
    );
    var dest = '$targetDir${Platform.pathSeparator}$fileName';
    final ref = _refCtrl.text.trim();

    final dupMatch = await DuplicateDownloadHelper.check(
      destinationPath: dest,
      url: rawUrl,
    );
    if (!mounted) return;
    if (dupMatch != null) {
      final action = await DuplicateDownloadDialog.show(context, match: dupMatch);
      if (!mounted) return;
      if (action == DuplicateDownloadAction.cancel) {
        setState(() => _isSubmitting = false);
        return;
      }
      if (action == DuplicateDownloadAction.keepBoth) {
        dest = dupMatch.numberedPath;
        fileName = dupMatch.numberedFileName;
      } else if (action == DuplicateDownloadAction.replace) {
        await DuplicateDownloadHelper.prepareReplace(dupMatch);
        if (!mounted) return;
      }
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final router = GoRouter.maybeOf(context);
    final onView = widget.onViewDownloads ??
        () {
          if (router != null && router.state.uri.path != '/downloads') {
            router.push('/downloads');
          }
        };

    final taskId = DuplicateDownloadHelper.nextTaskId();
    final ok = await DownloadService().startDownload(
      taskId: taskId,
      url: rawUrl,
      destinationPath: dest,
      segmentsCount: _supportsResume ? DownloadPreferencesService.instance.parts : 1,
      startNow: startNow,
      referer: ref.isNotEmpty ? ref : null,
      totalBytes: _resolvedTotalBytes > 0 ? _resolvedTotalBytes : null,
      audioUrl: widget.audioUrl,
      audioBytes: widget.audioBytes,
      videoId: widget.videoId,
      videoItag: widget.videoItag,
      audioItag: widget.audioItag,
      audioOnly: widget.mediaType == 'audio',
      headers: widget.headers,
      selectedFileIndices: (_isTorrent && _torrentFiles.isNotEmpty)
          ? (_selectedFileIndices.toList()..sort())
          : null,
    );

    if (!mounted) return;
    if (!ok) {
      setState(() {
        _isSubmitting = false;
        _errorText = 'Could not start the download. Check the link or storage access.';
      });
      return;
    }

    final autoQueued = startNow ? await DownloadService().isTaskQueued(taskId, startNow: true) : false;
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    navigator.pop(true);
    DownloadStartedToast.show(
      messenger: messenger,
      isDark: isDark,
      fileName: fileName,
      onView: onView,
      queued: !startNow || autoQueued,
      autoQueued: autoQueued,
    );
  }

  void _cancel() {
    if (_isSubmitting) return;
    Navigator.of(context).pop(false);
  }

  String get _resolvedStoragePath => DownloadCategoryHelper.categoryPath(
        _storagePath,
        extension: _ext,
        url: _urlCtrl.text,
        mediaType: widget.mediaType,
      );

  Future<void> _copyPath() async {
    final path = _resolvedStoragePath;
    if (path.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    setState(() => _pathCopied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _pathCopied = false);
    });
  }

  Future<void> _openTorrentFilePicker() async {
    if (_torrentFiles.isEmpty) return;
    final next = await TorrentFilePickerModal.show(
      context,
      files: _torrentFiles,
      initialSelected: _selectedFileIndices,
    );
    if (!mounted || next == null) return;
    setState(() {
      _selectedFileIndices = next.toSet();
      _resolvedTotalBytes = _torrentFiles
          .where((f) => _selectedFileIndices.contains(f.index))
          .fold<int>(0, (sum, f) => sum + f.sizeBytes);
      _sizeText = formatDossierBytes(_resolvedTotalBytes);
    });
  }

  bool get _isMagnet => _urlCtrl.text.trim().toLowerCase().startsWith('magnet:');
  bool get _isTorrent => DownloadPreferencesService.isTorrentOrMagnet(_urlCtrl.text);

  bool get _isYouTube {
    if (widget.videoId != null) return true;
    final haystack = '${_urlCtrl.text} ${widget.referer ?? ''} ${widget.audioUrl ?? ''}'.toLowerCase();
    return haystack.contains('youtube.com') ||
        haystack.contains('youtu.be') ||
        haystack.contains('googlevideo.com');
  }

  bool get _isVideoType {
    const videoExts = ['mp4', 'mkv', 'webm', 'avi', 'mov', 'm4v', 'ts', 'm3u8', 'mpd'];
    if (videoExts.contains(_ext.toLowerCase())) return true;
    return widget.mediaType == 'video' || widget.mediaType == 'stream';
  }

  bool get _isStreamType {
    final url = _urlCtrl.text.toLowerCase();
    return widget.mediaType == 'stream' ||
        ['m3u8', 'mpd'].contains(_ext) ||
        url.contains('.m3u8') ||
        url.contains('.mpd');
  }

  String get _sizeValue {
    if (_resolvedTotalBytes > 0) return formatDossierBytes(_resolvedTotalBytes);
    if (_isProbing) return 'Checking…';
    if (_isStreamType) return 'Stream';
    if (_sizeText == 'Unknown size' ||
        _sizeText.toLowerCase().contains('stream') ||
        _sizeText.startsWith('Resolving')) {
      return 'Unknown';
    }
    return '—';
  }

  String get _sizeSub {
    if (_resolvedTotalBytes > 0) return '$_resolvedTotalBytes bytes';
    if (_isProbing) return _isMagnet ? 'Reading trackers' : 'Reading server headers';
    if (_isStreamType) return 'Size while downloading';
    return 'Size not provided';
  }

  String get _typeSub {
    if (_isMagnet) return 'MAGNET';
    if (_isTorrent) return 'TORRENT';
    final media = widget.mediaType?.trim().toUpperCase();
    if (media != null && media.isNotEmpty) return media;
    return 'DIRECT';
  }

  IconData get _fileIcon {
    if (_isTorrent) return PhosphorIcons.magnet;
    if (_isVideoType) return _isYouTube ? PhosphorIcons.youtubeLogo : PhosphorIcons.video;
    if (isImageFileName(_ext)) return PhosphorIcons.image;
    switch (_ext.toLowerCase()) {
      case 'mp3':
      case 'm4a':
      case 'aac':
      case 'flac':
      case 'wav':
      case 'ogg':
      case 'opus':
        return PhosphorIcons.musicNotes;
      case 'zip':
        return PhosphorIcons.fileZip;
      case 'rar':
        return PhosphorIcons.fileArchive;
      case '7z':
      case 'tar':
      case 'gz':
        return PhosphorIcons.archive;
      case 'pdf':
        return PhosphorIcons.filePdf;
      case 'doc':
      case 'docx':
      case 'txt':
      case 'epub':
        return PhosphorIcons.fileText;
      case 'iso':
      case 'dmg':
        return PhosphorIcons.disc;
      case 'apk':
      case 'bin':
        return PhosphorIcons.package;
      default:
        return PhosphorIcons.fileArrowDown;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = DossierPalette.of(context);
    final media = MediaQuery.of(context);
    final maxHeight = (media.size.height * 0.92 - media.viewInsets.bottom)
        .clamp(260.0, media.size.height * 0.92);

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).shortestSide >= 600 ? 560 : double.infinity,
        maxHeight: maxHeight,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            DossierHandle(palette: palette),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _nameCtrl,
                      builder: (context, value, _) {
                        final name = value.text.trim();
                        return DossierHeader(
                          palette: palette,
                          fileName: name.isEmpty ? (widget.suggestedFileName ?? 'Untitled download') : name,
                          fileIcon: _fileIcon,
                          onClose: _cancel,
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    DossierDashedDivider(color: palette.border),
                    const SizedBox(height: 14),
                    ManifestStrip(
                      palette: palette,
                      size: _sizeValue,
                      sizeSub: _sizeSub,
                      resume: _supportsResume ? 'Yes' : 'No',
                      resumeSub: _supportsResume ? 'HTTP ranges' : 'Single stream',
                      type: _isTorrent ? 'TORRENT' : _ext.toUpperCase(),
                      typeSub: _typeSub,
                    ),
                    const SizedBox(height: 16),
                    DossierFieldLabel(
                      palette: palette,
                      text: 'SOURCE LINK',
                      trailing: Icon(
                        _isMagnet ? PhosphorIcons.magnet : PhosphorIcons.linkSimple,
                        size: 13,
                        color: palette.sub,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('download_source_url'),
                      controller: _urlCtrl,
                      maxLines: 1,
                      style: palette.text(size: 12.5, weight: FontWeight.w500),
                      textInputAction: TextInputAction.next,
                      onSubmitted: _probe,
                      decoration: palette.inputDecoration(
                        hintText: 'https://… or magnet:?xt=…',
                        suffixIcon: IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Copy link',
                          icon: Icon(PhosphorIcons.copy, size: 15, color: palette.sub),
                          onPressed: () => Clipboard.setData(ClipboardData(text: _urlCtrl.text)),
                        ),
                      ),
                    ),
                    if (widget.headers?.isNotEmpty == true) ...[
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Icon(PhosphorIcons.lockSimple, size: 11, color: palette.sub),
                          const SizedBox(width: 5),
                          Text(
                            '${widget.headers!.length} request header(s) attached',
                            style: palette.text(size: 9.5, weight: FontWeight.w600, color: palette.sub),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    DossierFieldLabel(
                      palette: palette,
                      text: 'SAVE AS',
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: palette.cardStrong,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: palette.border),
                        ),
                        child: Text(
                          _ext.toLowerCase(),
                          key: const Key('download_extension'),
                          style: palette.text(size: 9, weight: FontWeight.w800, letterSpacing: 0.6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('download_file_name'),
                      controller: _nameCtrl,
                      maxLines: 1,
                      style: palette.text(size: 12.5, weight: FontWeight.w500),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(startNow: true),
                      decoration: palette.inputDecoration(hintText: 'File name'),
                    ),
                    const SizedBox(height: 14),
                    StorageMeterCard(
                      palette: palette,
                      path: _resolvedStoragePath,
                      availableBytes: _availableBytes,
                      totalBytes: _totalBytes,
                      copied: _pathCopied,
                      onCopy: _copyPath,
                    ),
                    if (_isTorrent) ...[
                      const SizedBox(height: 12),
                      DossierFieldLabel(palette: palette, text: 'FILES TO DOWNLOAD'),
                      const SizedBox(height: 6),
                      TorrentFilesSummaryCard(
                        palette: palette,
                        isLoading: _isProbingTorrent,
                        files: _torrentFiles,
                        selectedIndices: _selectedFileIndices,
                        onTap: _openTorrentFilePicker,
                      ),
                    ],
                    const SizedBox(height: 6),
                    _buildAdvanced(palette),
                    if (_errorText != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          children: [
                            Icon(PhosphorIcons.warningCircle, size: 16, color: palette.fg),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorText!,
                                style: palette.text(size: 11, weight: FontWeight.w600, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(top: false, child: _buildActions(palette)),
          ],
        ),
      ),
    );
  }

  Widget _buildAdvanced(DossierPalette palette) {
    return Column(
      children: [
        InkWell(
          key: const Key('download_advanced_toggle'),
          onTap: () => setState(() => _advancedOpen = !_advancedOpen),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            child: Row(
              children: [
                Icon(PhosphorIcons.slidersHorizontal, size: 14, color: palette.sub),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Referer & request details',
                    style: palette.text(size: 11, weight: FontWeight.w600, color: palette.sub),
                  ),
                ),
                Icon(
                  _advancedOpen ? PhosphorIcons.caretUp : PhosphorIcons.caretDown,
                  size: 12,
                  color: palette.sub,
                ),
              ],
            ),
          ),
        ),
        if (_advancedOpen) ...[
          const SizedBox(height: 4),
          DossierFieldLabel(palette: palette, text: 'REFERER (OPTIONAL)'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('download_referer'),
            controller: _refCtrl,
            maxLines: 1,
            style: palette.text(size: 12.5, weight: FontWeight.w500),
            decoration: palette.inputDecoration(hintText: 'Page or player URL'),
          ),
        ],
      ],
    );
  }

  Widget _buildActions(DossierPalette palette) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: palette.bg,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          TextButton(
            key: const Key('download_cancel_button'),
            onPressed: _isSubmitting ? null : _cancel,
            style: TextButton.styleFrom(
              foregroundColor: palette.sub,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: palette.text(size: 12, weight: FontWeight.w700),
            ),
            child: const Text('Cancel'),
          ),
          const Spacer(),
          OutlinedButton.icon(
            key: const Key('download_queue_button'),
            onPressed: _isSubmitting ? null : () => _submit(startNow: false),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.fg,
              side: BorderSide(color: palette.border),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              textStyle: palette.text(size: 11.5, weight: FontWeight.w700),
            ),
            icon: const Icon(PhosphorIcons.queue, size: 14),
            label: const Text('Queue'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('download_start_button'),
            onPressed: _isSubmitting ? null : () => _submit(startNow: true),
            style: FilledButton.styleFrom(
              backgroundColor: palette.primaryBg,
              foregroundColor: palette.primaryFg,
              disabledBackgroundColor: palette.primaryBg.withValues(alpha: 0.7),
              disabledForegroundColor: palette.primaryFg,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              textStyle: palette.text(size: 11.5, weight: FontWeight.w800),
            ),
            icon: _isSubmitting
                ? SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 1.7, color: palette.primaryFg),
                  )
                : const Icon(PhosphorIcons.downloadSimple, size: 15),
            label: Text(_isSubmitting ? 'Starting' : 'Start'),
          ),
        ],
      ),
    );
  }
}
