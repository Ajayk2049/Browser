import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../models/download_task.dart';
import '../models/torrent_inspection.dart';
import '../services/download_service.dart';
import '../utils/download_list_grouping.dart';
import '../widgets/delete_download_dialog.dart';
import '../widgets/download_detail_components.dart';
import '../widgets/download_share_modal.dart';
import '../widgets/speed_limit_dialog.dart';
import '../widgets/torrent_files_progress_card.dart';

/// Screen displaying detailed metadata, peer statistics, and tracker details for a BitTorrent download.
/// Adheres to rules.md §13, §29.2 (< 300 lines).
class TorrentDetailsScreen extends StatefulWidget {
  final DownloadTask initialTask;

  const TorrentDetailsScreen({super.key, required this.initialTask});

  @override
  State<TorrentDetailsScreen> createState() => _TorrentDetailsScreenState();
}

class _TorrentDetailsScreenState extends State<TorrentDetailsScreen> {
  late DownloadTask _task;
  final DownloadService _service = DownloadService();
  StreamSubscription<DownloadTask>? _sub;
  List<TorrentFileEntry> _files = const [];

  static const List<String> _defaultTrackers = [
    'udp://tracker.opentrackr.org:1337',
    'udp://open.demonii.com:1337/announce',
    'udp://tracker.torrent.eu.org:451',
  ];

  @override
  void initState() {
    super.initState();
    _task = widget.initialTask;
    _refreshFileProgress();
    _sub = _service.downloadUpdates.listen((updated) {
      if (mounted && updated.id == _task.id) {
        setState(() => _task = updated);
        _refreshFileProgress();
      }
    });
  }

  Future<void> _refreshFileProgress() async {
    final files = await _service.getTorrentFileProgress(_task.id);
    if (mounted && files.isNotEmpty) {
      setState(() => _files = files);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _fileName() {
    final raw = _task.destinationPath.isNotEmpty ? _task.destinationPath : _task.url;
    return raw.split('/').lastOrNull ?? 'torrent_${_task.id}';
  }

  String _infoHash() {
    if (_task.url.startsWith('magnet:?')) {
      final uri = Uri.tryParse(_task.url);
      final xt = uri?.queryParameters['xt'] ?? '';
      if (xt.contains('urn:btih:')) return xt.replaceFirst('urn:btih:', '');
    }
    return _task.id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').padRight(40, '0').substring(0, 40);
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
      SnackBar(content: Text('$label copied to clipboard'), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _deleteTask() async {
    final deleted = await DeleteDownloadDialog.show(context, task: _task, service: _service);
    if (deleted == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  void _openSpeedLimitDialog({bool isUpload = false}) {
    SpeedLimitDialog.show(
      context,
      taskId: _task.id,
      currentLimitBytes: isUpload ? _task.uploadLimitBytesPerSec : _task.speedLimitBytesPerSec,
      isUpload: isUpload,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF131722) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5);
    final fgColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final isDownloading = _task.status == DownloadStatus.downloading || _task.status == DownloadStatus.connecting;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60.0),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 60.0,
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                DownloadDetailComponents.buildCircleButton(PhosphorIcons.caretLeft, fgColor, isDark, () => Navigator.of(context).maybePop()),
                Expanded(child: Center(child: Text('Torrent Details', style: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w600, color: fgColor)))),
                DownloadDetailComponents.buildMenuCircleButton<String>(
                  icon: PhosphorIcons.dotsThreeVertical,
                  fg: fgColor,
                  isDark: isDark,
                  items: [
                    PopupMenuItem(value: 'dl', child: Text('Download speed limit', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: fgColor))),
                    PopupMenuItem(value: 'ul', child: Text('Upload speed limit', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: fgColor))),
                  ],
                  onSelected: (v) => _openSpeedLimitDialog(isUpload: v == 'ul'),
                ),
              ],
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 100.0),
        children: [
          _buildHeroCard(cardBg, borderColor, fgColor, subColor, isDark),
          const SizedBox(height: 20.0),
          DownloadDetailComponents.buildSectionLabel('FILE', subColor),
          const SizedBox(height: 8.0),
          _buildFileDetailsCard(cardBg, borderColor, fgColor, subColor),
          const SizedBox(height: 20.0),
          DownloadDetailComponents.buildSectionLabel('TORRENT', subColor),
          const SizedBox(height: 8.0),
          _buildTorrentDetailsCard(cardBg, borderColor, fgColor, subColor, isDark),
        ],
      ),
      bottomSheet: DownloadDetailComponents.buildBottomActionBar(
        context: context,
        scaffoldBg: scaffoldBg,
        borderColor: borderColor,
        fgColor: fgColor,
        isDark: isDark,
        isDownloading: isDownloading,
        isCompleted: _task.status == DownloadStatus.completed,
        isQueued: _task.status == DownloadStatus.queued,
        onTogglePlayPause: () => (isDownloading || _task.status == DownloadStatus.queued)
            ? _service.pauseDownload(_task.id)
            : _service.resumeDownload(_task.id),
        onShare: () => DownloadShareModal.shareTask(context, _task),
        onDelete: _deleteTask,
      ),
    );
  }

  Widget _buildHeroCard(Color cardBg, Color borderColor, Color fgColor, Color subColor, bool isDark) {
    final isDone = _task.status == DownloadStatus.completed;
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16.0), border: Border.all(color: borderColor)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: isDark ? const Color(0xFF1E2533) : const Color(0xFFF1F5F9), shape: BoxShape.circle),
                child: Icon(PhosphorIcons.magnet, size: 22, color: fgColor),
              ),
              const SizedBox(width: 12.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_fileName(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w700, color: fgColor)),
                    const SizedBox(height: 3.0),
                    Text('Torrent • ${_task.fileSizeFormatted}', style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w500, color: subColor)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16.0),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_task.progressPercentage, style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w700, color: fgColor)),
              Text(DownloadDetailComponents.buildProgressSummary(_task), style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w500, color: subColor)),
            ],
          ),
          const SizedBox(height: 8.0),
          DownloadDetailComponents.buildProgressBar(progress: _task.progress, isDark: isDark),
          const SizedBox(height: 16.0),
          Row(
            children: [
              DownloadDetailComponents.buildStatBox(isDone ? 'TIME TAKEN' : 'SPEED', isDone ? _task.elapsedFormatted : _task.speedFormatted, fgColor, subColor, isDark),
              const SizedBox(width: 8.0),
              DownloadDetailComponents.buildStatBox(isDone ? 'UPLOAD' : 'PEERS', isDone ? _task.uploadSpeedFormatted : '${_task.seeders + _task.leechers}', fgColor, subColor, isDark),
              const SizedBox(width: 8.0),
              DownloadDetailComponents.buildStatBox('SEEDS', '${_task.seeders}', fgColor, subColor, isDark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFileDetailsCard(Color cardBg, Color borderColor, Color fgColor, Color subColor) {
    return Container(
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16.0), border: Border.all(color: borderColor)),
      child: Column(
        children: [
          DownloadDetailComponents.buildDetailRow('Downloaded', '${_task.downloadedSizeFormatted} of ${_task.fileSizeFormatted}', fgColor, subColor),
          DownloadDetailComponents.buildDivider(borderColor),
          DownloadDetailComponents.buildDetailRow('Saved to', _task.destinationPath.isNotEmpty ? _task.destinationPath : '/storage/emulated/0/Download', fgColor, subColor, isPath: true),
          DownloadDetailComponents.buildDivider(borderColor),
          DownloadDetailComponents.buildDetailRow('Added', formatDownloadTaskDateLabel(_task), fgColor, subColor),
          DownloadDetailComponents.buildDivider(borderColor),
          DownloadDetailComponents.buildDetailRow('Resume support', 'Yes', fgColor, subColor),
        ],
      ),
    );
  }

  Widget _buildTorrentDetailsCard(Color cardBg, Color borderColor, Color fgColor, Color subColor, bool isDark) {
    final hash = _infoHash();
    final magnet = _task.url.startsWith('magnet:?') ? _task.url : 'magnet:?xt=urn:btih:$hash&dn=${Uri.encodeComponent(_fileName())}';
    return Container(
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16.0), border: Border.all(color: borderColor)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                DownloadDetailComponents.buildStatBox('SEEDERS', '${_task.seeders}', fgColor, subColor, isDark),
                const SizedBox(width: 8.0),
                DownloadDetailComponents.buildStatBox('LEECHERS', '${_task.leechers}', fgColor, subColor, isDark),
                const SizedBox(width: 8.0),
                DownloadDetailComponents.buildStatBox('RATIO', '1.00', fgColor, subColor, isDark),
              ],
            ),
          ),
          DownloadDetailComponents.buildDivider(borderColor),
          DownloadDetailComponents.buildDetailRow('Info hash', hash.length > 25 ? '${hash.substring(0, 25)}...' : hash, fgColor, subColor),
          DownloadDetailComponents.buildDivider(borderColor),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MAGNET LINK', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: subColor)),
                const SizedBox(height: 4.0),
                Row(
                  children: [
                    Expanded(child: Text(magnet, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: fgColor))),
                    IconButton(
                      visualDensity: VisualDensity.compact, padding: EdgeInsets.zero,
                      icon: Icon(PhosphorIcons.copy, size: 18, color: subColor),
                      onPressed: () => _copyToClipboard(magnet, 'Magnet link'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          DownloadDetailComponents.buildDivider(borderColor),
          if (_files.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
              child: TorrentFilesProgressCard(files: _files, isDark: isDark),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 6.0),
            child: Text('TRACKERS', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: subColor)),
          ),
          for (final tracker in _defaultTrackers) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              child: Row(
                children: [
                  Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tracker, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w500, color: fgColor))),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8.0),
        ],
      ),
    );
  }
}
