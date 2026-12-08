import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../downloads/services/download_preferences_service.dart';
import '../../downloads/widgets/download_parts_dialog.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen settings page for download confirmation and transfer engine tuning.
/// Complies with rules.md §13, §25.1, and §29.2 (< 150 lines).
class DownloadsSettingsScreen extends StatefulWidget {
  const DownloadsSettingsScreen({super.key});

  @override
  State<DownloadsSettingsScreen> createState() => _DownloadsSettingsScreenState();
}

class _DownloadsSettingsScreenState extends State<DownloadsSettingsScreen> {
  @override
  void initState() {
    super.initState();
    DownloadPreferencesService.instance.init();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = DownloadPreferencesService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'Downloads',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: prefs,
        builder: (context, _) {
          final confirmDirect = prefs.confirmBeforeDownload;
          final confirmTorrent = prefs.confirmBeforeTorrent;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('CONFIRMATION', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.downloadSimple,
                    title: 'Direct download confirmation',
                    subtitle: confirmDirect
                        ? 'Ask before starting files, videos & direct links'
                        : 'Start direct downloads automatically without asking',
                    trailing: _buildSwitch(confirmDirect, isDark, prefs.setConfirmBeforeDownload),
                    onTap: () => prefs.setConfirmBeforeDownload(!confirmDirect),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.magnet,
                    title: 'Torrent & magnet confirmation',
                    subtitle: confirmTorrent
                        ? 'Ask to review torrent folder & pick files before starting'
                        : 'Start magnet links & .torrent files automatically',
                    trailing: _buildSwitch(confirmTorrent, isDark, prefs.setConfirmBeforeTorrent),
                    onTap: () => prefs.setConfirmBeforeTorrent(!confirmTorrent),
                  ),
                ],
              ),
              const SizedBox(height: 20.0),
              _buildSectionHeader('TRANSFER ENGINE', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.arrowsDownUp,
                    title: 'Download parts',
                    subtitle: 'Parallel connections per file (${prefs.parts})',
                    trailing: _buildChevron(isDark),
                    onTap: () => DownloadPartsDialog.show(context),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.stack,
                    title: 'Concurrent downloads',
                    subtitle: 'Active downloads allowed at once (${prefs.maxConcurrentLabel})',
                    trailing: _buildChevron(isDark),
                    onTap: () => DownloadConcurrencyDialog.show(context),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color) => Padding(
        padding: const EdgeInsets.only(left: 4.0, bottom: 8.0),
        child: Text(
          title,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: color,
          ),
        ),
      );

  Widget _buildChevron(bool isDark) => Icon(
        PhosphorIcons.caretRight,
        size: 18.0,
        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
      );

  Widget _buildSwitch(bool value, bool isDark, ValueChanged<bool> onChanged) {
    return SizedBox(
      height: 24.0,
      child: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: isDark ? Colors.white : const Color(0xFF0F172A),
        activeTrackColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        inactiveThumbColor: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        inactiveTrackColor: isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
