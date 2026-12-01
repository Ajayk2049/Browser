import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_spacing.dart';

/// Monochrome palette used by the download dossier sheet.
class DossierPalette {
  final bool isDark;
  final Color bg, card, cardStrong, border, fg, sub, inputBg, primaryBg, primaryFg;

  const DossierPalette({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.cardStrong,
    required this.border,
    required this.fg,
    required this.sub,
    required this.inputBg,
    required this.primaryBg,
    required this.primaryFg,
  });

  factory DossierPalette.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const DossierPalette(
        isDark: true,
        bg: Color(0xFF0F1219),
        card: Color(0xFF171C27),
        cardStrong: Color(0xFF1E2533),
        border: Color(0xFF272E3F),
        fg: Colors.white,
        sub: Color(0xFF94A3B8),
        inputBg: Color(0xFF121722),
        primaryBg: Colors.white,
        primaryFg: Color(0xFF0F172A),
      );
    }
    return const DossierPalette(
      isDark: false,
      bg: Colors.white,
      card: Color(0xFFF8FAFC),
      cardStrong: Color(0xFFF1F5F9),
      border: Color(0xFFE2E8F0),
      fg: Color(0xFF0F172A),
      sub: Color(0xFF64748B),
      inputBg: Color(0xFFF8FAFC),
      primaryBg: Color(0xFF0F172A),
      primaryFg: Colors.white,
    );
  }

  TextStyle text({
    double size = 13,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: weight,
        color: color ?? fg,
        height: height,
        letterSpacing: letterSpacing,
      );

  InputDecoration inputDecoration({String? hintText, Widget? suffixIcon}) =>
      InputDecoration(
        isDense: true,
        filled: true,
        fillColor: inputBg,
        hintText: hintText,
        hintStyle: text(size: 12.5, color: sub),
        suffixIcon: suffixIcon,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: fg.withValues(alpha: 0.55), width: 1.4),
        ),
      );
}

String formatDossierBytes(int bytes) {
  if (bytes <= 0) return '—';
  const gb = 1024 * 1024 * 1024;
  const mb = 1024 * 1024;
  const kb = 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(1)} KB';
  return '$bytes B';
}

class DossierHandle extends StatelessWidget {
  final DossierPalette palette;
  const DossierHandle({super.key, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 4,
      decoration: BoxDecoration(
        color: palette.sub.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class DossierHeader extends StatelessWidget {
  final DossierPalette palette;
  final String fileName;
  final IconData fileIcon;
  final VoidCallback onClose;

  const DossierHeader({
    super.key,
    required this.palette,
    required this.fileName,
    required this.fileIcon,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final dot = fileName.lastIndexOf('.');
    final hasExt = dot > 0 && dot < fileName.length - 1;
    final base = hasExt ? fileName.substring(0, dot) : fileName;
    final ext = hasExt ? fileName.substring(dot) : '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: palette.cardStrong,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Icon(fileIcon, size: 25, color: palette.fg),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DOWNLOAD MANAGER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: palette.text(
                  size: 9,
                  weight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: palette.sub,
                ),
              ),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: base),
                    if (ext.isNotEmpty)
                      TextSpan(
                        text: ext,
                        style: palette.text(
                          size: 15.5,
                          weight: FontWeight.w700,
                          height: 1.2,
                          color: palette.sub,
                        ),
                      ),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: palette.text(size: 15.5, weight: FontWeight.w700, height: 1.2),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 32,
          height: 32,
          child: IconButton(
            key: const Key('download_close_button'),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            tooltip: 'Cancel',
            onPressed: onClose,
            icon: Icon(PhosphorIcons.x, size: 16, color: palette.sub),
          ),
        ),
      ],
    );
  }
}

class ManifestStrip extends StatelessWidget {
  final DossierPalette palette;
  final String size, sizeSub, resume, resumeSub, type, typeSub;

  const ManifestStrip({
    super.key,
    required this.palette,
    required this.size,
    required this.sizeSub,
    required this.resume,
    required this.resumeSub,
    required this.type,
    required this.typeSub,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 5, child: _cell('SIZE', size, sizeSub)),
            _divider(),
            Expanded(flex: 4, child: _cell('RESUME', resume, resumeSub)),
            _divider(),
            Expanded(flex: 4, child: _cell('TYPE', type, typeSub)),
          ],
        ),
      ),
    );
  }

  Widget _divider() => Container(width: 1, color: palette.border);

  Widget _cell(String label, String value, String sub) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: palette.text(
              size: 8.5,
              weight: FontWeight.w800,
              letterSpacing: 0.9,
              color: palette.sub,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: palette.text(size: 13.5, weight: FontWeight.w800, height: 1.2),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: palette.text(size: 9, weight: FontWeight.w500, color: palette.sub),
          ),
        ],
      ),
    );
  }
}

class StorageMeterCard extends StatelessWidget {
  final DossierPalette palette;
  final String path;
  final int availableBytes, totalBytes;
  final bool copied;
  final VoidCallback onCopy;

  const StorageMeterCard({
    super.key,
    required this.palette,
    required this.path,
    required this.availableBytes,
    required this.totalBytes,
    required this.copied,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final hasSpace = totalBytes > 0;
    final usedFraction = hasSpace ? (1 - availableBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.cardStrong,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                ),
                child: Icon(PhosphorIcons.disc, size: 16, color: palette.fg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SAVE TO',
                      style: palette.text(
                        size: 8.5,
                        weight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: palette.sub,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      path.isEmpty ? 'Preparing download folder…' : path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: palette.text(size: 11.5, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 30,
                height: 30,
                child: IconButton(
                  key: const Key('download_copy_path'),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Copy download folder',
                  onPressed: onCopy,
                  icon: Icon(
                    copied ? PhosphorIcons.checkCircle : PhosphorIcons.copy,
                    size: 15,
                    color: copied ? palette.fg : palette.sub,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: usedFraction,
              minHeight: 4,
              backgroundColor: palette.cardStrong,
              valueColor: AlwaysStoppedAnimation<Color>(palette.fg.withValues(alpha: 0.8)),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Text(
                hasSpace ? '${formatDossierBytes(availableBytes)} free' : 'Storage ready',
                style: palette.text(size: 9.5, weight: FontWeight.w600, color: palette.sub),
              ),
              const Spacer(),
              Text(
                hasSpace ? '${(usedFraction * 100).round()}% used' : 'Waiting for disk info',
                style: palette.text(size: 9.5, weight: FontWeight.w500, color: palette.sub),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class DossierFieldLabel extends StatelessWidget {
  final DossierPalette palette;
  final String text;
  final Widget? trailing;
  const DossierFieldLabel({super.key, required this.palette, required this.text, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: palette.text(
              size: 9,
              weight: FontWeight.w800,
              letterSpacing: 1.0,
              color: palette.sub,
            ),
          ),
        ),
        if (trailing != null) TrailingBox(child: trailing!),
      ],
    );
  }
}

/// Small wrapper to keep label trailing widgets aligned without extra padding.
class TrailingBox extends StatelessWidget {
  final Widget child;
  const TrailingBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: AppSpacing.x2),
        child: child,
      );
}

class DossierDashedDivider extends StatelessWidget {
  final Color color;
  const DossierDashedDivider({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 1,
      child: CustomPaint(painter: _DashedLinePainter(color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;
  const _DashedLinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dash = 5.0;
    const gap = 5.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset((x + dash).clamp(0, size.width), 0), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) => oldDelegate.color != color;
}
