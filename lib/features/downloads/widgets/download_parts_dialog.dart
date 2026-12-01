import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../services/download_preferences_service.dart';
import '../services/download_service.dart';

/// Compact parts picker matching the Download Speed sheet layout.
class DownloadPartsDialog {
  DownloadPartsDialog._();

  static Future<int?> show(BuildContext context) {
    return _showPerformanceSheet(
      context,
      _PerformanceConfig(
        icon: PhosphorIcons.arrowsDownUp,
        title: 'Download parts',
        subtitle: 'Connections used per new download',
        min: DownloadPreferencesService.minParts,
        max: DownloadPreferencesService.maxParts,
        initial: DownloadPreferencesService.instance.parts,
        presets: const [1, 2, 4, 6, 8, 10, 12, 16],
        valueLabel: (value) => value == 1 ? '1 part' : '$value parts',
        presetKey: (value) => Key('download_parts_$value'),
        applyKey: const Key('download_parts_apply'),
        onApply: DownloadPreferencesService.instance.setParts,
      ),
    );
  }
}

/// Compact concurrent-download picker matching the Download Speed sheet layout.
class DownloadConcurrencyDialog {
  DownloadConcurrencyDialog._();

  static Future<int?> show(BuildContext context) {
    return _showPerformanceSheet(
      context,
      _PerformanceConfig(
        icon: PhosphorIcons.stack,
        title: 'Concurrent downloads',
        subtitle: 'Downloads allowed to run at the same time',
        min: DownloadPreferencesService.minMaxConcurrent,
        max: DownloadPreferencesService.maxFiniteConcurrent + 1,
        initial: DownloadPreferencesService.instance.maxConcurrent > DownloadPreferencesService.maxFiniteConcurrent
            ? DownloadPreferencesService.maxFiniteConcurrent + 1
            : DownloadPreferencesService.instance.maxConcurrent.clamp(
                DownloadPreferencesService.minMaxConcurrent,
                DownloadPreferencesService.maxFiniteConcurrent,
              ),
        presets: const [1, 2, 3, 4, 6],
        valueLabel: (value) => value > DownloadPreferencesService.maxFiniteConcurrent
            ? 'Unlimited'
            : (value == 1 ? '1 download' : '$value downloads'),
        endLabel: 'Unlimited',
        presetKey: (value) => Key('download_parts_$value'),
        applyKey: const Key('download_concurrency_apply'),
        onApply: (value) async {
          final concurrency = value > DownloadPreferencesService.maxFiniteConcurrent
              ? DownloadPreferencesService.unlimitedConcurrent
              : value;
          await DownloadPreferencesService.instance.setMaxConcurrent(concurrency);
          try {
            await DownloadService().setMaxConcurrentDownloads(concurrency);
          } catch (_) {}
        },
      ),
    );
  }
}

class _PerformanceConfig {
  final IconData icon;
  final String title, subtitle;
  final int min, max, initial;
  final List<int> presets;
  final String Function(int) valueLabel;
  final String? endLabel;
  final Key Function(int) presetKey;
  final Key applyKey;
  final Future<void> Function(int) onApply;

  const _PerformanceConfig({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.min,
    required this.max,
    required this.initial,
    required this.presets,
    required this.valueLabel,
    this.endLabel,
    required this.presetKey,
    required this.applyKey,
    required this.onApply,
  });
}

Future<int?> _showPerformanceSheet(BuildContext context, _PerformanceConfig config) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _PerformanceSheet(config: config),
  );
}

class _PerformanceSheet extends StatefulWidget {
  final _PerformanceConfig config;
  const _PerformanceSheet({required this.config});

  @override
  State<_PerformanceSheet> createState() => _PerformanceSheetState();
}

class _PerformanceSheetState extends State<_PerformanceSheet> {
  late int _value;

  @override
  void initState() {
    super.initState();
    _value = widget.config.initial.clamp(widget.config.min, widget.config.max);
  }

  Future<void> _apply() async {
    await widget.config.onApply(_value);
    if (mounted) Navigator.of(context).pop(_value);
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141414) : Colors.white;
    final fg = isDark ? Colors.white : const Color(0xFF111111);
    final sub = isDark ? const Color(0xFF9A9A9A) : const Color(0xFF666666);
    final border = isDark ? const Color(0xFF282828) : const Color(0xFFE6E6E6);
    final chipBg = isDark ? const Color(0xFF1F1F1F) : const Color(0xFFF3F3F3);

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
                Icon(config.icon, size: 18, color: fg),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        config.title,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      Text(
                        config.subtitle,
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
                    config.valueLabel(_value),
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
                value: _value.toDouble(),
                min: config.min.toDouble(),
                max: config.max.toDouble(),
                divisions: config.max - config.min,
                onChanged: (value) => setState(() => _value = value.round()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${config.min}', style: TextStyle(fontSize: 11, color: sub)),
                  Text(config.endLabel ?? '${config.max}', style: TextStyle(fontSize: 11, color: sub)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: config.presets.map((value) {
                final selected = _value == value;
                return InkWell(
                  key: config.presetKey(value),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _value = value),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: selected ? fg : chipBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: selected ? fg : border),
                    ),
                    child: Text(
                      config.valueLabel(value),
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
                    key: config.applyKey,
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
