import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../browser/utils/platform_view_rendering.dart';
import '../../browser/widgets/browser_toast.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';
import 'download_start_dossier.dart';

/// Disk file entry returned by native `listDownloadedFiles`.
class DownloadedDiskFile {
  final String path;
  final String name;
  final String relativePath;
  final int sizeBytes;

  const DownloadedDiskFile({
    required this.path,
    required this.name,
    required this.relativePath,
    required this.sizeBytes,
  });

  factory DownloadedDiskFile.fromMap(Map<dynamic, dynamic> map) => DownloadedDiskFile(
        path: (map['path'] as String? ?? '').trim(),
        name: (map['name'] as String? ?? '').trim(),
        relativePath: (map['relativePath'] as String? ?? '').trim(),
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      );
}

/// Coordinates actual file sharing for completed direct downloads and multi-file
/// torrent folders. Complies with rules.md §13, §25.1, and §29.2 (< 250 lines).
class DownloadShareModal {
  DownloadShareModal._();

  static Future<void> shareTask(BuildContext context, DownloadTask task) async {
    if (task.status != DownloadStatus.completed) return;
    final service = DownloadService();
    final raw = await service.listDownloadedFiles(task.destinationPath);
    if (!context.mounted) return;
    final files = raw.map(DownloadedDiskFile.fromMap).where((f) => f.path.isNotEmpty).toList();

    if (files.isEmpty) {
      BrowserToast.show(context, message: 'No downloaded files found on disk to share yet.');
      return;
    }

    if (!task.isTorrent || files.length == 1) {
      final ok = await service.shareFiles([files.first.path], title: files.first.name);
      if (!ok && context.mounted) {
        BrowserToast.show(context, message: 'Unable to open share sheet for this file.');
      }
      return;
    }

    final selectedPaths = await TorrentShareFilesModal.show(context, files: files);
    if (!context.mounted || selectedPaths == null || selectedPaths.isEmpty) return;

    final folderTitle = task.destinationPath.split(RegExp(r'[/\\]')).lastWhere((s) => s.isNotEmpty, orElse: () => 'Share files');
    final ok = await service.shareFiles(selectedPaths, title: folderTitle);
    if (!ok && context.mounted) {
      BrowserToast.show(context, message: 'Unable to open share sheet for selected files.');
    }
  }
}

/// Checkbox modal allowing users to pick which files inside a downloaded
/// torrent folder should be staged for Android's share sheet.
class TorrentShareFilesModal extends StatefulWidget {
  final List<DownloadedDiskFile> files;

  const TorrentShareFilesModal({super.key, required this.files});

  static Future<List<String>?> show(
    BuildContext context, {
    required List<DownloadedDiskFile> files,
  }) =>
      showModalBottomSheet<List<String>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.6),
        sheetAnimationStyle: PlatformViewRendering.overlayAnimationStyle,
        builder: (_) => TorrentShareFilesModal(files: files),
      );

  @override
  State<TorrentShareFilesModal> createState() => _TorrentShareFilesModalState();
}

class _TorrentShareFilesModalState extends State<TorrentShareFilesModal> {
  late final Set<String> _selected = widget.files.map((f) => f.path).toSet();

  int get _selectedBytes => widget.files
      .where((f) => _selected.contains(f.path))
      .fold<int>(0, (sum, f) => sum + f.sizeBytes);

  bool get _allSelected =>
      widget.files.isNotEmpty && widget.files.every((f) => _selected.contains(f.path));

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(widget.files.map((f) => f.path));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = DossierPalette.of(context);
    final media = MediaQuery.of(context);
    final selectedCount = widget.files.where((f) => _selected.contains(f.path)).length;

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.82),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Material(
        color: palette.bg,
        child: Column(
          children: [
          const SizedBox(height: 10),
          DossierHandle(palette: palette),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Share files from folder', style: palette.text(size: 16, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        '$selectedCount of ${widget.files.length} staged • ${formatDossierBytes(_selectedBytes)}',
                        style: palette.text(size: 11.5, color: palette.sub),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: Icon(PhosphorIcons.x, size: 20, color: palette.sub),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),
          CheckboxListTile(
            value: _allSelected,
            onChanged: (_) => _toggleAll(),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: palette.primaryBg,
            checkColor: palette.primaryFg,
            dense: true,
            title: Text('Select all files', style: palette.text(size: 13, weight: FontWeight.w600)),
          ),
          Divider(height: 1, color: palette.border),
          Expanded(
            child: ListView.separated(
              itemCount: widget.files.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: palette.border),
              itemBuilder: (context, idx) {
                final file = widget.files[idx];
                final checked = _selected.contains(file.path);
                final showSub = file.relativePath.isNotEmpty && file.relativePath != file.name;
                return CheckboxListTile(
                  value: checked,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: palette.primaryBg,
                  checkColor: palette.primaryFg,
                  onChanged: (next) {
                    setState(() {
                      if (next == true) {
                        _selected.add(file.path);
                      } else {
                        _selected.remove(file.path);
                      }
                    });
                  },
                  title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: palette.text(size: 12.5, weight: FontWeight.w600)),
                  subtitle: showSub
                      ? Text(file.relativePath, maxLines: 1, overflow: TextOverflow.ellipsis, style: palette.text(size: 10.5, color: palette.sub))
                      : null,
                  secondary: Text(formatDossierBytes(file.sizeBytes), style: palette.text(size: 11.5, weight: FontWeight.w600, color: palette.sub)),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(color: palette.bg, border: Border(top: BorderSide(color: palette.border))),
              child: FilledButton.icon(
                key: const Key('share_staged_files_button'),
                onPressed: selectedCount == 0
                    ? null
                    : () => Navigator.of(context).pop(
                          widget.files.where((f) => _selected.contains(f.path)).map((f) => f.path).toList(),
                        ),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primaryBg,
                  foregroundColor: palette.primaryFg,
                  minimumSize: const Size(double.infinity, 46),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(PhosphorIcons.shareNetwork, size: 17),
                label: Text(
                  'Share ($selectedCount selected • ${formatDossierBytes(_selectedBytes)})',
                  style: palette.text(size: 13, weight: FontWeight.w700, color: palette.primaryFg),
                ),
              ),
            ),
          ),
          ],
        ),
      ),
    );
  }
}
