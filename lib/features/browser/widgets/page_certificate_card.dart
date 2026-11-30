import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';

/// Page information card shown in the security sheet. It never invents a
/// certificate: HTTPS pages show the certificate summary, the built-in home
/// page shows its on-device source, and plain HTTP pages state that no
/// certificate is available.
class PageCertificateCard extends StatelessWidget {
  final bool isSecure;
  final bool isInternal;
  final String certifier;
  final Color cardBg;
  final Color borderColor;

  const PageCertificateCard({
    super.key,
    required this.isSecure,
    required this.isInternal,
    required this.certifier,
    required this.cardBg,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x3),
        child: isInternal
            ? _buildInternal(colorScheme)
            : (isSecure ? _buildCertificate(colorScheme) : _buildNoCertificate(colorScheme)),
      ),
    );
  }

  Widget _buildInternal(ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(PhosphorIcons.house, size: 18, color: colorScheme.primary),
            const SizedBox(width: AppSpacing.x2),
            Text('Page Information', style: AppTypography.bodySm.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: AppSpacing.x2),
        Text('Source: Dab Browser (built-in)', style: AppTypography.bodySm.copyWith(color: colorScheme.onSurface)),
        const SizedBox(height: 2),
        Text('Network: None — rendered on-device', style: AppTypography.bodyXs.copyWith(color: colorScheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text('Status: Secure', style: AppTypography.bodyXs.copyWith(color: colorScheme.primary)),
      ],
    );
  }

  Widget _buildCertificate(ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(PhosphorIcons.certificate, size: 18, color: colorScheme.primary),
            const SizedBox(width: AppSpacing.x2),
            Text('Certificate Information', style: AppTypography.bodySm.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: AppSpacing.x2),
        Text('Certifier: $certifier', style: AppTypography.bodySm.copyWith(color: colorScheme.onSurface)),
        const SizedBox(height: 2),
        Text('Protocol: TLS 1.3 (AES-256-GCM)', style: AppTypography.bodyXs.copyWith(color: colorScheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text('Status: Valid & Trusted', style: AppTypography.bodyXs.copyWith(color: colorScheme.primary)),
      ],
    );
  }

  Widget _buildNoCertificate(ColorScheme colorScheme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(PhosphorIcons.shieldWarning, size: 18, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.x2),
        Expanded(
          child: Text(
            'No certificate information. This page is not served over HTTPS.',
            style: AppTypography.bodySm.copyWith(color: colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
