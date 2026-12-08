import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../browser/utils/platform_view_rendering.dart';
import '../models/torrent_inspection.dart';
import 'download_start_dossier.dart';

/// Clickable summary card rendered inside [AddDownloadDialog] for torrent &
/// magnet downloads so the user can open [TorrentFilePickerModal].
class TorrentFilesSummaryCard extends StatelessWidget {
  final DossierPalette palette;
  final bool isLoading;
  final List<TorrentFileEntry> files;
  final Set<int> selectedIndices;
  final VoidCallback? onTap;

  const TorrentFilesSummaryCard({
    super.key,
    required this.palette,
    required this.isLoading,
    required this.files,
    required this.selectedIndices,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final totalCount = files.length;
    final selectedCount = files.where((f) => selectedIndices.contains(f.index)).length;
    final selectedBytes = files
        .where((f) => selectedIndices.contains(f.index))
        .fold<int>(0, (sum, f) => sum + f.sizeBytes);

    final String titleText;
    final String subtitleText;
    if (isLoading && totalCount == 0) {
      titleText = 'Fetching torrent file list…';
      subtitleText = 'Connecting to peers & trackers';
    } else if (totalCount == 0) {
      titleText = 'All torrent files will be downloaded';
      subtitleText = 'Metadata resolves automatically after start';
    } else {
      titleText = selectedCount == totalCount
          ? 'All $totalCount files selected'
          : '$selectedCount of $totalCount files selected';
      subtitleText = '${formatDossierBytes(selectedBytes)} • Tap to choose files';
    }

    return InkWell(
      key: const Key('torrent_files_picker_trigger'),
      onTap: totalCount > 0 ? onTap : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: palette.cardStrong,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: isLoading && totalCount == 0
                  ? Padding(
                      padding: const EdgeInsets.all(9),
                      child: CircularProgressIndicator(strokeWidth: 1.8, color: palette.fg),
                    )
                  : Icon(PhosphorIcons.folderOpen, size: 17, color: palette.fg),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titleText, style: palette.text(size: 12.5, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitleText, style: palette.text(size: 10.5, color: palette.sub)),
                ],
              ),
            ),
            if (totalCount > 0)
              Icon(PhosphorIcons.caretRight, size: 16, color: palette.sub),
          ],
        ),
      ),
    );
  }
}

/// Modal checklist letting users include/exclude individual files from a torrent
/// or magnet folder before starting the download.
class TorrentFilePickerModal extends StatefulWidget {
  final List<TorrentFileEntry> files;
  final Set<int> initialSelected;

  const TorrentFilePickerModal({
    super.key,
    required this.files,
    required this.initialSelected,
  });

  static Future<List<int>?> show(
    BuildContext context, {
    required List<TorrentFileEntry> files,
    required Set<int> initialSelected,
  }) =>
      showModalBottomSheet<List<int>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.6),
        sheetAnimationStyle: PlatformViewRendering.overlayAnimationStyle,
        builder: (_) => TorrentFilePickerModal(files: files, initialSelected: initialSelected),
      );

  @override
  State<TorrentFilePickerModal> createState() => _TorrentFilePickerModalState();
}

class _TorrentFilePickerModalState extends State<TorrentFilePickerModal> {
  late final Set<int> _selected = Set<int>.from(widget.initialSelected);

  int get _selectedBytes => widget.files
      .where((f) => _selected.contains(f.index))
      .fold<int>(0, (sum, f) => sum + f.sizeBytes);

  bool get _allSelected =>
      widget.files.isNotEmpty && widget.files.every((f) => _selected.contains(f.index));

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(widget.files.map((f) => f.index));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = DossierPalette.of(context);
    final media = MediaQuery.of(context);
    final selectedCount = widget.files.where((f) => _selected.contains(f.index)).length;

    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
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
                      Text('Select files', style: palette.text(size: 16, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        '$selectedCount of ${widget.files.length} selected • ${formatDossierBytes(_selectedBytes)}',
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
                final checked = _selected.contains(file.index);
                final showSub = file.path.isNotEmpty && file.path != file.name;
                return CheckboxListTile(
                  value: checked,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: palette.primaryBg,
                  checkColor: palette.primaryFg,
                  onChanged: (next) {
                    setState(() {
                      if (next == true) {
                        _selected.add(file.index);
                      } else {
                        _selected.remove(file.index);
                      }
                    });
                  },
                  title: Text(
                    file.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: palette.text(size: 12.5, weight: FontWeight.w600),
                  ),
                  subtitle: showSub
                      ? Text(file.path, maxLines: 1, overflow: TextOverflow.ellipsis, style: palette.text(size: 10.5, color: palette.sub))
                      : null,
                  secondary: Text(
                    formatDossierBytes(file.sizeBytes),
                    style: palette.text(size: 11.5, weight: FontWeight.w600, color: palette.sub),
                  ),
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
              child: FilledButton(
                key: const Key('torrent_files_apply_button'),
                onPressed: selectedCount == 0
                    ? null
                    : () => Navigator.of(context).pop(_selected.toList()..sort()),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primaryBg,
                  foregroundColor: palette.primaryFg,
                  minimumSize: const Size(double.infinity, 46),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  'Apply ($selectedCount selected • ${formatDossierBytes(_selectedBytes)})',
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
