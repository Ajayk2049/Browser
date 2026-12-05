import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../services/browser_behavior_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen settings page for external app link handling behavior.
class AppLinksSettingsScreen extends StatelessWidget {
  const AppLinksSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = BrowserBehaviorSettingsService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'App links',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final currentMode = service.appLinksMode;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('EXTERNAL APP LINKS', headerColor),
              SettingsGroupCard(
                items: [
                  for (final mode in AppLinksMode.values)
                    SettingsRowItem(
                      icon: _iconForMode(mode),
                      title: mode.label,
                      subtitle: mode.description,
                      trailing: _buildRadio(currentMode == mode, isDark),
                      onTap: () => service.setAppLinksMode(mode),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  IconData _iconForMode(AppLinksMode mode) {
    return switch (mode) {
      AppLinksMode.prompt => PhosphorIcons.question,
      AppLinksMode.always => PhosphorIcons.arrowSquareOut,
      AppLinksMode.browser => PhosphorIcons.globeSimple,
    };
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

  Widget _buildRadio(bool isSelected, bool isDark) {
    if (isSelected) {
      return Container(
        width: 22.0,
        height: 22.0,
        decoration: BoxDecoration(
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Container(
          width: 8.0,
          height: 8.0,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : Colors.white,
            shape: BoxShape.circle,
          ),
        ),
      );
    }
    return Container(
      width: 22.0,
      height: 22.0,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
          width: 1.5,
        ),
      ),
    );
  }
}
