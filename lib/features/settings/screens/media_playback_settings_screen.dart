import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../services/browser_behavior_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen settings page for background playback, lockscreen controls, and PiP.
class MediaPlaybackSettingsScreen extends StatelessWidget {
  const MediaPlaybackSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = BrowserBehaviorSettingsService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'Media & playback',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('PLAYBACK & CONTROLS', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.headphones,
                    title: 'Background & lockscreen play',
                    subtitle: 'Keep audio and video playing when minimized or locked',
                    trailing: _buildSwitch(
                      service.backgroundPlayEnabled,
                      isDark,
                      service.setBackgroundPlayEnabled,
                    ),
                    onTap: () => service.setBackgroundPlayEnabled(!service.backgroundPlayEnabled),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.playCircle,
                    title: 'Media notification controls',
                    subtitle: 'Show playback controls on lockscreen and notifications',
                    trailing: _buildSwitch(
                      service.mediaControlsEnabled,
                      isDark,
                      service.setMediaControlsEnabled,
                    ),
                    onTap: () => service.setMediaControlsEnabled(!service.mediaControlsEnabled),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.pictureInPicture,
                    title: 'Picture-in-Picture',
                    subtitle: 'Minimize fullscreen video into a floating window',
                    trailing: _buildSwitch(
                      service.pipEnabled,
                      isDark,
                      service.setPipEnabled,
                    ),
                    onTap: () => service.setPipEnabled(!service.pipEnabled),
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
