import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../models/app_link_prompt_request.dart';
import '../utils/platform_view_rendering.dart';

/// Custom slide-up bottom sheet for App Links prompt matching BrowserTabsSheet.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 250 lines).
class AppLinkPromptSheet extends StatefulWidget {
  final AppLinkPromptRequest request;

  const AppLinkPromptSheet({super.key, required this.request});

  static Future<AppLinkPromptDecision?> show(
    BuildContext context, {
    required AppLinkPromptRequest request,
  }) {
    return showModalBottomSheet<AppLinkPromptDecision>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: PlatformViewRendering.overlayAnimationStyle,
      builder: (_) => AppLinkPromptSheet(request: request),
    );
  }

  @override
  State<AppLinkPromptSheet> createState() => _AppLinkPromptSheetState();
}

class _AppLinkPromptSheetState extends State<AppLinkPromptSheet> {
  bool _makeDefault = false;

  void _submit(bool openInApp) {
    Navigator.of(context).pop(
      AppLinkPromptDecision(openInApp: openInApp, makeDefault: _makeDefault),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF131620) : const Color(0xFFFFFFFF);
    final cardBg = dark ? const Color(0xFF181C29) : const Color(0xFFF8FAFC);
    final border = dark ? const Color(0xFF1E2433) : const Color(0xFFE2E8F0);
    final handle = dark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final textPrimary = dark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final textSecondary = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: border)),
      ),
      padding: const EdgeInsets.fromLTRB(AppSpacing.x4, 12, AppSpacing.x4, AppSpacing.x4),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: handle, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            _buildTargetHeader(dark, cardBg, border, textPrimary, textSecondary),
            const SizedBox(height: AppSpacing.x3),
            _buildDefaultCheckbox(dark, cardBg, border, textPrimary, textSecondary),
            const SizedBox(height: AppSpacing.x4),
            _buildActions(dark, border, textPrimary),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetHeader(bool dark, Color cardBg, Color border, Color textPrimary, Color textSecondary) {
    final iconBytes = widget.request.appIconBytes;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: iconBytes != null && iconBytes.isNotEmpty
                ? Image.memory(iconBytes, width: 44, height: 44, fit: BoxFit.cover)
                : Container(
                    width: 44,
                    height: 44,
                    color: dark ? const Color(0xFF1E2433) : const Color(0xFFE2E8F0),
                    alignment: Alignment.center,
                    child: Icon(PhosphorIcons.arrowSquareOut, size: 22, color: textPrimary),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Open in ${widget.request.appLabel}?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMd.copyWith(
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.request.url,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyXs.copyWith(color: textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultCheckbox(bool dark, Color cardBg, Color border, Color textPrimary, Color textSecondary) {
    final checkActiveBg = dark ? Colors.white : const Color(0xFF0F172A);
    final checkActiveFg = dark ? const Color(0xFF0F172A) : Colors.white;
    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _makeDefault = !_makeDefault),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _makeDefault ? checkActiveBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _makeDefault ? checkActiveBg : textSecondary,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: _makeDefault
                    ? Icon(PhosphorIcons.check, size: 13, color: checkActiveFg)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Make selected action default',
                      style: AppTypography.bodySm.copyWith(
                        fontWeight: FontWeight.w500,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      'Never ask again (editable in Settings → App links)',
                      style: AppTypography.bodyXs.copyWith(color: textSecondary),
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

  Widget _buildActions(bool dark, Color border, Color textPrimary) {
    final primaryBg = dark ? Colors.white : const Color(0xFF0F172A);
    final primaryFg = dark ? const Color(0xFF0F172A) : Colors.white;
    final secondaryBg = dark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _submit(false),
            style: OutlinedButton.styleFrom(
              backgroundColor: secondaryBg,
              foregroundColor: textPrimary,
              side: BorderSide(color: border),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.m3Lg)),
            ),
            icon: Icon(PhosphorIcons.globeSimple, size: 18, color: textPrimary),
            label: const Text(
              'Open in browser',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: () => _submit(true),
            style: FilledButton.styleFrom(
              backgroundColor: primaryBg,
              foregroundColor: primaryFg,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.m3Lg)),
            ),
            icon: Icon(PhosphorIcons.arrowSquareOut, size: 18, color: primaryFg),
            label: const Text(
              'Open in app',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}
