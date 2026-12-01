import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../services/download_preferences_service.dart';
import '../services/download_service.dart';
import 'download_start_dossier.dart';

/// Bottom sheet for choosing how many parallel connections a new download may use.
class DownloadPartsDialog {
  DownloadPartsDialog._();

  static Future<int?> show(BuildContext context) {
    return _showPerformanceSheet(
      context,
      icon: PhosphorIcons.arrowsDownUp,
      title: 'Parallel download parts',
      subtitle: 'Choose how many connections new downloads may use (1–16).',
      options: const [1, 2, 4, 6, 8, 12, 16],
      selected: DownloadPreferencesService.instance.parts,
      titleFor: (parts) => parts == 1 ? '1 part' : '$parts parts',
      subtitleFor: (parts) {
        if (parts == 1) return 'Single connection — maximum server compatibility';
        if (parts == 2) return 'Light parallel download';
        if (parts == 4) return 'Recommended for most files';
        if (parts == 6) return 'High parallel download';
        if (parts == 8) return 'Faster parallel download';
        if (parts == 12) return 'Aggressive parallel download';
        return 'Maximum parallel connections — may be throttled';
      },
      note: 'YouTube videos, files under 5 MB and servers without range support always use 1 part. Torrents use their own engine. Existing tasks keep their current part layout.',
      onSelected: DownloadPreferencesService.instance.setParts,
    );
  }
}

/// Bottom sheet for limiting how many download tasks run simultaneously.
class DownloadConcurrencyDialog {
  DownloadConcurrencyDialog._();

  static Future<int?> show(BuildContext context) {
    return _showPerformanceSheet(
      context,
      icon: PhosphorIcons.stack,
      title: 'Concurrent downloads',
      subtitle: 'How many downloads can run at the same time.',
      options: const [1, 2, 3, 4, 6],
      selected: DownloadPreferencesService.instance.maxConcurrent,
      titleFor: (value) => value == 1 ? '1 download' : '$value downloads',
      subtitleFor: (value) {
        if (value == 1) return 'One task at a time — lowest server pressure';
        if (value == 2) return 'Two tasks at a time';
        if (value == 3) return 'Balanced for most connections';
        if (value == 4) return 'Faster total throughput';
        return 'Maximum concurrent tasks — may be throttled';
      },
      note: 'Each download still uses its own part count. Raise this for maximum total throughput; lower it if your network or server starts throttling.',
      onSelected: (value) async {
        await DownloadPreferencesService.instance.setMaxConcurrent(value);
        try {
          await DownloadService().setMaxConcurrentDownloads(value);
        } catch (_) {}
      },
    );
  }
}

Future<int?> _showPerformanceSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
  required List<int> options,
  required int selected,
  required String Function(int) titleFor,
  required String Function(int) subtitleFor,
  required String note,
  required Future<void> Function(int) onSelected,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PerformanceSheet(
      icon: icon,
      title: title,
      subtitle: subtitle,
      options: options,
      selected: selected,
      titleFor: titleFor,
      subtitleFor: subtitleFor,
      note: note,
      onSelected: onSelected,
    ),
  );
}

class _PerformanceSheet extends StatelessWidget {
  final IconData icon;
  final String title, subtitle, note;
  final List<int> options;
  final int selected;
  final String Function(int) titleFor;
  final String Function(int) subtitleFor;
  final Future<void> Function(int) onSelected;

  const _PerformanceSheet({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.options,
    required this.selected,
    required this.titleFor,
    required this.subtitleFor,
    required this.note,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = DossierPalette.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.x4, 10, AppSpacing.x4, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: DossierHandle(palette: palette)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(icon, size: 20, color: palette.fg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: palette.text(size: 17, weight: FontWeight.w800, height: 1.2),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(PhosphorIcons.x, size: 16, color: palette.sub),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: palette.text(size: 11.5, weight: FontWeight.w500, color: palette.sub, height: 1.35),
              ),
              const SizedBox(height: 14),
              for (final value in options) ...[
                _PerformanceOption(
                  palette: palette,
                  value: value,
                  selected: selected == value,
                  title: titleFor(value),
                  subtitle: subtitleFor(value),
                  onTap: () async {
                    await onSelected(value);
                    if (context.mounted) Navigator.of(context).pop(value);
                  },
                ),
                if (value != options.last) const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(PhosphorIcons.info, size: 15, color: palette.sub),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        note,
                        style: palette.text(size: 10, weight: FontWeight.w500, color: palette.sub, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PerformanceOption extends StatelessWidget {
  final DossierPalette palette;
  final int value;
  final bool selected;
  final String title, subtitle;
  final VoidCallback onTap;

  const _PerformanceOption({
    required this.palette,
    required this.value,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('download_parts_$value'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.cardStrong : palette.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? palette.fg : palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? palette.primaryBg : palette.cardStrong,
                shape: BoxShape.circle,
                border: Border.all(color: selected ? palette.primaryBg : palette.border),
              ),
              child: Text(
                '$value',
                style: palette.text(
                  size: 12,
                  weight: FontWeight.w800,
                  color: selected ? palette.primaryFg : palette.fg,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: palette.text(size: 12.5, weight: FontWeight.w700, height: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: palette.text(size: 10, weight: FontWeight.w500, color: palette.sub),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected ? PhosphorIcons.checkCircle : PhosphorIcons.circle,
              size: 18,
              color: selected ? palette.fg : palette.sub.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}
