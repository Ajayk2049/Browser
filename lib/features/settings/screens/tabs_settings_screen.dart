import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../services/tab_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen Tabs management settings for automatic tab cleanup.
/// Complies with rules.md §13, §29.2 (< 300 lines).
class TabsSettingsScreen extends StatelessWidget {
  const TabsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'Tabs',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: TabSettingsService.instance,
        builder: (context, _) {
          final current = TabSettingsService.instance.settings.autoClosePeriod;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('AUTO-CLOSE INACTIVE TABS', headerColor),
              SettingsGroupCard(
                items: [
                  for (final period in TabAutoClosePeriod.values)
                    SettingsRowItem(
                      icon: period == TabAutoClosePeriod.never
                          ? PhosphorIcons.tabs
                          : PhosphorIcons.clockCounterClockwise,
                      title: period.label,
                      subtitle: _subtitleFor(period),
                      trailing: _buildRadio(current == period, isDark),
                      onTap: () => TabSettingsService.instance.updateSettings(
                        (s) => s.copyWith(autoClosePeriod: period),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  String _subtitleFor(TabAutoClosePeriod period) {
    if (period == TabAutoClosePeriod.never) {
      return 'Keep open tabs until you close them';
    }
    return 'Automatically close tabs inactive for ${period.days} days';
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Padding(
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
  }

  Widget _buildRadio(bool selected, bool isDark) {
    final activeColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final inactiveColor = isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);

    return Container(
      width: 20.0,
      height: 20.0,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? activeColor : inactiveColor,
          width: selected ? 6.0 : 1.5,
        ),
        color: isDark && selected ? const Color(0xFF0C0E14) : Colors.transparent,
      ),
    );
  }
}
