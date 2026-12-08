import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_typography.dart';
import '../services/app_version_service.dart';

enum UpdateSheetPhase { ready, downloading, installing, needsPermission, error }

String formatUpdateMb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

/// Header card inside AppUpdateSheet displaying target version and matched APK.
class UpdateSheetHeader extends StatelessWidget {
  final AppVersionInfo info;
  final bool dark;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const UpdateSheetHeader({
    super.key, required this.info, required this.dark, required this.cardBg,
    required this.border, required this.textPrimary, required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final asset = info.matchedAsset;
    final metaLine = asset == null
        ? 'Installed: ${info.installedLabel}'
        : '${asset.name} • ${asset.sizeBytes > 0 ? formatUpdateMb(asset.sizeBytes) : 'APK'}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1E2433) : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(PhosphorIcons.downloadSimple, size: 22, color: textPrimary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Update ${info.latestPatchLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600, color: textPrimary),
                ),
                const SizedBox(height: 3),
                Text(metaLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.bodyXs.copyWith(color: textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Scrollable release notes card inside AppUpdateSheet.
class UpdateReleaseNotesCard extends StatelessWidget {
  final String notes;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const UpdateReleaseNotesCard({
    super.key, required this.notes, required this.cardBg,
    required this.border, required this.textPrimary, required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 160),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("WHAT'S NEW", style: AppTypography.bodyXs.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.5, color: textSecondary)),
            const SizedBox(height: 6),
            Text(notes, style: AppTypography.bodySm.copyWith(color: textPrimary)),
          ],
        ),
      ),
    );
  }
}

/// Progress, permission guidance, and error card inside AppUpdateSheet.
class UpdateStatusCard extends StatelessWidget {
  final UpdateSheetPhase phase;
  final int received;
  final int total;
  final String? errorMessage;
  final bool dark;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const UpdateStatusCard({
    super.key, required this.phase, required this.received, required this.total,
    required this.errorMessage, required this.dark, required this.cardBg,
    required this.border, required this.textPrimary, required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final progressColor = dark ? Colors.white : const Color(0xFF0F172A);
    if (phase == UpdateSheetPhase.downloading) {
      final frac = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
      final pct = frac == null ? '' : ' ${(frac * 100).round()}%';
      final sizeTxt = total > 0 ? ' (${formatUpdateMb(received)} / ${formatUpdateMb(total)})' : '';
      return _wrap(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Downloading update$pct$sizeTxt', style: AppTypography.bodySm.copyWith(color: textPrimary, fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: frac, minHeight: 5, color: progressColor)),
        ],
      ));
    }
    if (phase == UpdateSheetPhase.installing) {
      return _wrap(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Verifying SHA-256 & opening installer…', style: AppTypography.bodySm.copyWith(color: textPrimary, fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(minHeight: 5, color: progressColor)),
        ],
      ));
    }
    final msg = phase == UpdateSheetPhase.needsPermission
        ? 'Allow Dab Browser to install updates in Android Settings, then return here to continue.'
        : (errorMessage ?? 'No matching APK asset was found for this device.');
    return _wrap(Text(msg, style: AppTypography.bodySm.copyWith(color: textSecondary)));
  }

  Widget _wrap(Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
        child: child,
      );
}

/// Bottom action buttons for AppUpdateSheet.
class UpdateSheetActions extends StatelessWidget {
  final UpdateSheetPhase phase;
  final bool hasAsset;
  final String? releasePageUrl;
  final bool dark;
  final Color border;
  final Color textPrimary;
  final VoidCallback onCancelDownload;
  final VoidCallback onStartInstall;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenRelease;

  const UpdateSheetActions({
    super.key, required this.phase, required this.hasAsset, required this.releasePageUrl,
    required this.dark, required this.border, required this.textPrimary,
    required this.onCancelDownload, required this.onStartInstall,
    required this.onOpenSettings, required this.onOpenRelease,
  });

  @override
  Widget build(BuildContext context) {
    final primaryBg = dark ? Colors.white : const Color(0xFF0F172A);
    final primaryFg = dark ? const Color(0xFF0F172A) : Colors.white;
    final secondaryBg = dark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);
    final secondaryLabel = phase == UpdateSheetPhase.downloading ? 'Cancel' : 'Later';
    final secondaryAction = phase == UpdateSheetPhase.downloading ? onCancelDownload : () => Navigator.of(context).pop();

    String? primaryLabel;
    VoidCallback? primaryAction;
    IconData primaryIcon = PhosphorIcons.downloadSimple;
    if (!hasAsset && releasePageUrl != null) {
      primaryLabel = 'Open release';
      primaryIcon = PhosphorIcons.arrowSquareOut;
      primaryAction = onOpenRelease;
    } else if (phase == UpdateSheetPhase.needsPermission) {
      primaryLabel = 'Open settings';
      primaryIcon = PhosphorIcons.gear;
      primaryAction = onOpenSettings;
    } else if (phase == UpdateSheetPhase.error && hasAsset) {
      primaryLabel = 'Retry';
      primaryAction = onStartInstall;
    } else if (phase == UpdateSheetPhase.ready && hasAsset) {
      primaryLabel = 'Download & install';
      primaryAction = onStartInstall;
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: phase == UpdateSheetPhase.installing ? null : secondaryAction,
            style: OutlinedButton.styleFrom(
              backgroundColor: secondaryBg,
              foregroundColor: textPrimary,
              side: BorderSide(color: border),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.m3Lg)),
            ),
            child: Text(secondaryLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (primaryLabel != null) ...[
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: primaryAction,
              style: FilledButton.styleFrom(
                backgroundColor: primaryBg,
                foregroundColor: primaryFg,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.m3Lg)),
              ),
              icon: Icon(primaryIcon, size: 18, color: primaryFg),
              label: Text(primaryLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ],
    );
  }
}
