import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';

/// Monochrome bottom sheet for setting per-task or universal download/upload speed limits.
class SpeedLimitDialog extends StatefulWidget {
  final String? taskId;
  final int currentLimitBytes;
  final bool isUpload;

  const SpeedLimitDialog({
    super.key,
    this.taskId,
    required this.currentLimitBytes,
    this.isUpload = false,
  });

  static Future<void> show(
    BuildContext context, {
    String? taskId,
    int currentLimitBytes = 0,
    bool isUpload = false,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SpeedLimitDialog(
        taskId: taskId,
        currentLimitBytes: currentLimitBytes,
        isUpload: isUpload,
      ),
    );
  }

  @override
  State<SpeedLimitDialog> createState() => _SpeedLimitDialogState();
}

class _SpeedLimitDialogState extends State<SpeedLimitDialog> {
  static final List<int> _stops = [
    0,
    for (int kb = 64; kb <= 1024; kb += 64) kb * 1024,
    for (int halfMb = 3; halfMb <= 20; halfMb++) halfMb * 512 * 1024,
    for (int mb = 15; mb <= 50; mb += 5) mb * 1024 * 1024,
  ];

  static const List<({String label, int bytes})> _presets = [
    (label: 'Unlimited', bytes: 0),
    (label: '256 KB/s', bytes: 256 * 1024),
    (label: '512 KB/s', bytes: 512 * 1024),
    (label: '1 MB/s', bytes: 1024 * 1024),
    (label: '2.5 MB/s', bytes: 2621440),
    (label: '5 MB/s', bytes: 5 * 1024 * 1024),
    (label: '10 MB/s', bytes: 10 * 1024 * 1024),
  ];

  late int _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.currentLimitBytes < 0 ? 0 : widget.currentLimitBytes;
  }

  int _nearestStopIndex(int bytes) {
    if (bytes <= 0) return 0;
    int bestIdx = 0;
    int bestDiff = (bytes - _stops[0]).abs();
    for (int i = 1; i < _stops.length; i++) {
      final diff = (bytes - _stops[i]).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  String _formatLimit(int bytes) =>
      bytes <= 0 ? 'Unlimited' : DownloadTask.formatSpeed(bytes);

  void _apply() {
    DownloadService().setSpeedLimit(
      taskId: widget.taskId,
      bytesPerSecond: _bytes,
      isUpload: widget.isUpload,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141414) : Colors.white;
    final fg = isDark ? Colors.white : const Color(0xFF111111);
    final sub = isDark ? const Color(0xFF9A9A9A) : const Color(0xFF666666);
    final border = isDark ? const Color(0xFF282828) : const Color(0xFFE6E6E6);
    final chipBg = isDark ? const Color(0xFF1F1F1F) : const Color(0xFFF3F3F3);
    final title = widget.isUpload ? 'Upload speed limit' : 'Download speed limit';
    final subtitle = widget.taskId == null
        ? 'Universal limit for all downloads'
        : (widget.isUpload ? 'Applies to this torrent' : 'Applies to this download');
    final sliderIdx = _nearestStopIndex(_bytes);

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Icon(
                  widget.isUpload ? PhosphorIcons.arrowUp : PhosphorIcons.gauge,
                  size: 18,
                  color: fg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: sub,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: border),
                  ),
                  child: Text(
                    _formatLimit(_bytes),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: fg,
                inactiveTrackColor: border,
                thumbColor: fg,
                overlayColor: fg.withValues(alpha: 0.12),
                trackHeight: 4,
              ),
              child: Slider(
                value: sliderIdx.toDouble(),
                min: 0,
                max: (_stops.length - 1).toDouble(),
                divisions: _stops.length - 1,
                onChanged: (val) {
                  setState(() => _bytes = _stops[val.round()]);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Unlimited', style: TextStyle(fontSize: 11, color: sub)),
                  Text('50 MB/s', style: TextStyle(fontSize: 11, color: sub)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((p) {
                final selected = _bytes == p.bytes;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _bytes = p.bytes),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: selected ? fg : chipBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: selected ? fg : border),
                    ),
                    child: Text(
                      p.label,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? bg : fg,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: fg,
                      side: BorderSide(color: border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _apply,
                    style: FilledButton.styleFrom(
                      backgroundColor: fg,
                      foregroundColor: bg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
