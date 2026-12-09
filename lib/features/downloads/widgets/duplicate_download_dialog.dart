import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../browser/utils/platform_view_rendering.dart';
import '../utils/duplicate_download_helper.dart';
import 'download_start_dossier.dart';

enum DuplicateDownloadAction { keepBoth, replace, cancel }

/// Monochrome confirmation sheet shown before starting a download when the
/// same link or destination file already exists.
/// Complies with rules.md §13, §25.1, §25.2, and §29.2 (< 250 lines).
class DuplicateDownloadDialog extends StatelessWidget {
  final DuplicateDownloadMatch match;

  const DuplicateDownloadDialog({super.key, required this.match});

  static Future<DuplicateDownloadAction> show(
    BuildContext context, {
    required DuplicateDownloadMatch match,
  }) async {
    final res = await showModalBottomSheet<DuplicateDownloadAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      sheetAnimationStyle: PlatformViewRendering.overlayAnimationStyle,
      builder: (_) => DuplicateDownloadDialog(match: match),
    );
    return res ?? DuplicateDownloadAction.cancel;
  }

  @override
  Widget build(BuildContext context) {
    final palette = DossierPalette.of(context);
    final title = match.hasActiveTask ? 'Download already exists' : 'File already exists';
    final description = match.hasActiveTask
        ? 'This download is already active or queued. Choose how to proceed before starting another copy.'
        : 'A file with this name or link already exists in your downloads. Choose how to proceed.';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: DossierHandle(palette: palette)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: palette.cardStrong,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: Icon(PhosphorIcons.files, size: 22, color: palette.fg),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: palette.text(size: 16, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          description,
                          style: palette.text(size: 12, color: palette.sub, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EXISTING FILE',
                      style: palette.text(
                        size: 9,
                        weight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: palette.sub,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      match.originalFileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: palette.text(size: 13, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'NEW NUMBERED NAME',
                      style: palette.text(
                        size: 9,
                        weight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: palette.sub,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      match.numberedFileName,
                      key: const Key('duplicate_numbered_name'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: palette.text(size: 13, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('duplicate_keep_both_button'),
                onPressed: () => Navigator.of(context).pop(DuplicateDownloadAction.keepBoth),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primaryBg,
                  foregroundColor: palette.primaryFg,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  textStyle: palette.text(size: 13, weight: FontWeight.w700),
                ),
                icon: const Icon(PhosphorIcons.copySimple, size: 17),
                label: Text(
                  'Keep both (${match.numberedFileName})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('duplicate_replace_button'),
                onPressed: () => Navigator.of(context).pop(DuplicateDownloadAction.replace),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.fg,
                  side: BorderSide(color: palette.border),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  textStyle: palette.text(size: 13, weight: FontWeight.w700),
                ),
                icon: const Icon(PhosphorIcons.arrowsClockwise, size: 17),
                label: const Text('Replace the file'),
              ),
              const SizedBox(height: 6),
              TextButton(
                key: const Key('duplicate_cancel_button'),
                onPressed: () => Navigator.of(context).pop(DuplicateDownloadAction.cancel),
                style: TextButton.styleFrom(
                  foregroundColor: palette.sub,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  textStyle: palette.text(size: 13, weight: FontWeight.w600),
                ),
                child: const Text('Do nothing'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
