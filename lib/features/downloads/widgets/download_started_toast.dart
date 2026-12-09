import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_typography.dart';

/// Inverse-surface download feedback toast.
///
/// The filename is always clamped to two lines and the View action sits on the
/// right. Dark theme paints a white toast with a black button; light theme
/// paints a black toast with a white button.
class DownloadStartedToast {
  DownloadStartedToast._();

  static void show({
    required ScaffoldMessengerState messenger,
    required bool isDark,
    required String fileName,
    required VoidCallback onView,
    bool queued = false,
    bool autoQueued = false,
  }) {
    final toastBg = isDark ? Colors.white : const Color(0xFF0F172A);
    final toastFg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final buttonBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final buttonFg = isDark ? Colors.white : const Color(0xFF0F172A);
    final statusLabel = queued
        ? (autoQueued ? 'In queue • Waiting for open slot' : 'Added to queue')
        : 'Download started';

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: toastBg,
          elevation: 0,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: toastFg.withValues(alpha: 0.08)),
          ),
          duration: const Duration(seconds: 5),
          content: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Icon(
                  queued ? PhosphorIcons.hourglass : PhosphorIcons.downloadSimple,
                  size: 20,
                  color: toastFg.withValues(alpha: 0.85),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        statusLabel,
                        key: const Key('download_toast_status'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyXs.copyWith(
                          color: toastFg.withValues(alpha: 0.72),
                          fontWeight: FontWeight.w600,
                          fontSize: 10.5,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fileName,
                        key: const Key('download_toast_file_name'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySm.copyWith(
                          color: toastFg,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  height: 34,
                  child: FilledButton(
                    key: const Key('download_toast_view'),
                    style: FilledButton.styleFrom(
                      backgroundColor: buttonBg,
                      foregroundColor: buttonFg,
                      disabledBackgroundColor: buttonBg,
                      disabledForegroundColor: buttonFg,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                      textStyle: AppTypography.bodyXs.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    onPressed: () {
                      messenger.hideCurrentSnackBar();
                      onView();
                    },
                    child: const Text('View'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
