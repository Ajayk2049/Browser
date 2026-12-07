import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../services/homepage_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen Startup behavior configuration for launch destination.
/// Complies with rules.md §13, §29.2 (< 300 lines).
class StartupSettingsScreen extends StatefulWidget {
  const StartupSettingsScreen({super.key});

  @override
  State<StartupSettingsScreen> createState() => _StartupSettingsScreenState();
}

class _StartupSettingsScreenState extends State<StartupSettingsScreen> {
  late final TextEditingController _customUrlController;

  @override
  void initState() {
    super.initState();
    _customUrlController = TextEditingController(
      text: HomepageSettingsService.instance.settings.customHomepageUrl,
    );
  }

  @override
  void dispose() {
    _customUrlController.dispose();
    super.dispose();
  }

  Future<void> _selectMode(StartupMode mode) async {
    await HomepageSettingsService.instance.updateSettings(
      (cur) => cur.copyWith(startupMode: mode),
    );
  }

  Future<void> _saveCustomUrl() async {
    var raw = _customUrlController.text.trim();
    if (raw.isNotEmpty && !raw.contains('://')) {
      raw = 'https://$raw';
    }
    _customUrlController.text = raw;
    await HomepageSettingsService.instance.updateSettings(
      (cur) => cur.copyWith(
        startupMode: StartupMode.custom,
        customHomepageUrl: raw,
      ),
    );
    if (mounted) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Startup URL saved'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF131722) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'On startup',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: HomepageSettingsService.instance,
        builder: (context, _) {
          final s = HomepageSettingsService.instance.settings;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('WHEN OPENING DAB BROWSER', headerColor),
              SettingsGroupCard(
                items: [
                  for (final mode in StartupMode.values)
                    SettingsRowItem(
                      icon: _iconForMode(mode),
                      title: mode.label,
                      subtitle: mode == StartupMode.custom && s.customHomepageUrl.isNotEmpty
                          ? s.customHomepageUrl
                          : mode.subtitle,
                      trailing: _buildRadio(s.startupMode == mode, isDark),
                      onTap: () => _selectMode(mode),
                    ),
                ],
              ),
              if (s.startupMode == StartupMode.custom) ...[
                const SizedBox(height: 20.0),
                _buildSectionHeader('CUSTOM STARTUP PAGE', headerColor),
                Container(
                  padding: const EdgeInsets.all(16.0),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16.0),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _customUrlController,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _saveCustomUrl(),
                        decoration: const InputDecoration(
                          labelText: 'Web address',
                          hintText: 'https://example.com',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12.0),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _saveCustomUrl,
                          child: const Text('Save'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  IconData _iconForMode(StartupMode mode) {
    switch (mode) {
      case StartupMode.homepage:
        return PhosphorIcons.house;
      case StartupMode.continueLast:
        return PhosphorIcons.clockCounterClockwise;
      case StartupMode.google:
        return PhosphorIcons.magnifyingGlass;
      case StartupMode.youtube:
        return PhosphorIcons.playCircle;
      case StartupMode.custom:
        return PhosphorIcons.globeSimple;
    }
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
