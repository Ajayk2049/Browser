import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_typography.dart';
import '../services/app_version_service.dart';
import 'app_update_sheet_parts.dart';

/// Top showcase card displaying app identity, new version number, and asset size.
/// Complies with rules.md §13, §25.1, and §29.2 (< 250 lines).
class AppUpdateShowcaseCard extends StatelessWidget {
  final AppVersionInfo info;
  final bool isDark;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const AppUpdateShowcaseCard({
    super.key,
    required this.info,
    required this.isDark,
    required this.cardBg,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final asset = info.matchedAsset;
    final sizeLabel = (asset != null && asset.sizeBytes > 0) ? ' • ${formatUpdateMb(asset.sizeBytes)}' : '';
    final iconBg = isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
            child: isDark
                ? ColorFiltered(colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn), child: Image.asset('assets/images/splash_icon.png', fit: BoxFit.contain))
                : Image.asset('assets/images/splash_icon.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dab Browser', style: AppTypography.displaySm.copyWith(fontWeight: FontWeight.w600, color: textPrimary)),
                const SizedBox(height: 4),
                Text(
                  'Version ${info.shortLatestLabel}$sizeLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySm.copyWith(color: textSecondary, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Independently scrollable changelog card so long release notes never push
/// the fixed Update CTA off-screen.
class AppUpdateChangelogCard extends StatelessWidget {
  final String? releaseNotes;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const AppUpdateChangelogCard({
    super.key,
    required this.releaseNotes,
    required this.cardBg,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final text = (releaseNotes != null && releaseNotes!.trim().isNotEmpty)
        ? releaseNotes!.trim()
        : 'Bug fixes and performance improvements.';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CHANGELOG', style: AppTypography.bodyXs.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6, color: textSecondary)),
              const SizedBox(height: 10),
              Text(text, style: AppTypography.bodyMd.copyWith(color: textPrimary, height: 1.55)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fixed full-width bottom bar for [AppUpdateScreen]; turns into a themed
/// progress bar while downloading or verifying SHA-256.
class AppUpdateBottomBar extends StatelessWidget {
  final AppVersionInfo info;
  final UpdateSheetPhase phase;
  final int receivedBytes;
  final int totalBytes;
  final String? errorMessage;
  final bool isDark;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onStartUpdate;
  final VoidCallback onCancelDownload;
  final VoidCallback onOpenPermissionSettings;
  final VoidCallback onOpenReleasePage;

  const AppUpdateBottomBar({
    super.key,
    required this.info,
    required this.phase,
    required this.receivedBytes,
    required this.totalBytes,
    required this.errorMessage,
    required this.isDark,
    required this.cardBg,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.onStartUpdate,
    required this.onCancelDownload,
    required this.onOpenPermissionSettings,
    required this.onOpenReleasePage,
  });

  @override
  Widget build(BuildContext context) {
    final primaryBg = isDark ? Colors.white : const Color(0xFF0F172A);
    final primaryFg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final trackBg = isDark ? const Color(0xFF1E2433) : const Color(0xFFE2E8F0);
    final hasAsset = info.matchedAsset != null;

    final Widget content;
    if (phase == UpdateSheetPhase.downloading || phase == UpdateSheetPhase.installing) {
      final isDl = phase == UpdateSheetPhase.downloading;
      final frac = isDl && totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;
      final pct = frac == null ? '' : ' ${(frac * 100).round()}%';
      final sizeTxt = isDl && totalBytes > 0 ? ' (${formatUpdateMb(receivedBytes)} / ${formatUpdateMb(totalBytes)})' : '';
      final statusTxt = isDl ? 'Downloading update$pct$sizeTxt' : 'Verifying SHA-256 & opening installer…';
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(AppRadius.m3Lg), border: Border.all(color: border)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(statusTxt, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.bodySm.copyWith(color: textPrimary, fontWeight: FontWeight.w500))),
                if (isDl) GestureDetector(onTap: onCancelDownload, child: Padding(padding: const EdgeInsets.only(left: 8), child: Icon(PhosphorIcons.x, size: 18, color: textSecondary))),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: frac, minHeight: 6, color: primaryBg, backgroundColor: trackBg)),
          ],
        ),
      );
    } else {
      late final String label;
      late final VoidCallback onPressed;
      String? noteText;
      if (phase == UpdateSheetPhase.needsPermission) {
        noteText = 'Allow Dab Browser to install updates in Android Settings, then return here.';
        label = 'Allow app installs';
        onPressed = onOpenPermissionSettings;
      } else if (phase == UpdateSheetPhase.error && hasAsset) {
        noteText = errorMessage;
        label = 'Retry update';
        onPressed = onStartUpdate;
      } else if (!hasAsset && info.releasePageUrl != null) {
        noteText = 'No matching APK asset found for this device.';
        label = 'Open release page';
        onPressed = onOpenReleasePage;
      } else {
        label = 'Update';
        onPressed = onStartUpdate;
      }

      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (noteText != null) ...[
            Text(noteText, textAlign: TextAlign.center, style: AppTypography.bodyXs.copyWith(color: textSecondary)),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 52,
            width: double.infinity,
            child: FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: primaryBg,
                foregroundColor: primaryFg,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.m3Lg)),
              ),
              child: Text(label, style: AppTypography.bodyLg.copyWith(fontWeight: FontWeight.w600, color: primaryFg)),
            ),
          ),
        ],
      );
    }

    return SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), child: content),
    );
  }
}
