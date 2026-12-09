import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../services/dns_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen settings page for in-browser Secure DNS (DNS-over-HTTPS).
/// Complies with rules.md §13, §25.1, §25.2, and §29.2 (< 250 lines).
class DnsSettingsScreen extends StatefulWidget {
  const DnsSettingsScreen({super.key});

  @override
  State<DnsSettingsScreen> createState() => _DnsSettingsScreenState();
}

class _DnsSettingsScreenState extends State<DnsSettingsScreen> {
  final TextEditingController _customCtrl = TextEditingController();
  String? _customError;

  @override
  void initState() {
    super.initState();
    _customCtrl.text = DnsSettingsService.instance.customDohUrl;
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  void _saveCustomUrl() {
    final raw = _customCtrl.text.trim();
    if (!DnsSettingsService.isValidDohUrl(raw)) {
      setState(() => _customError = 'Enter a valid https:// DoH URL');
      return;
    }
    setState(() => _customError = null);
    DnsSettingsService.instance.setCustomDohUrl(raw);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final service = DnsSettingsService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'Secure DNS',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final current = service.provider;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('DNS-OVER-HTTPS PROVIDER', headerColor),
              SettingsGroupCard(
                items: [
                  for (final provider in DnsProvider.values)
                    SettingsRowItem(
                      icon: provider == DnsProvider.quad9 ? null : _iconForProvider(provider),
                      customLeading: provider == DnsProvider.quad9 ? _buildQuad9Leading(isDark) : null,
                      title: provider.label,
                      subtitle: provider.description,
                      trailing: _buildRadio(current == provider, isDark),
                      onTap: () => service.setProvider(provider),
                    ),
                ],
              ),
              if (current == DnsProvider.custom) ...[
                const SizedBox(height: 16.0),
                _buildSectionHeader('CUSTOM DOH ENDPOINT', headerColor),
                _buildCustomCard(isDark),
              ],
              const SizedBox(height: 16.0),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4.0),
                child: Text(
                  'Applies only to Dab Browser (browsing and downloads). Other apps on your device are not affected.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.0,
                    height: 1.4,
                    color: headerColor,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCustomCard(bool isDark) {
    final cardBg = isDark ? const Color(0xFF131722) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5);
    final fg = isDark ? Colors.white : const Color(0xFF0F172A);
    final sub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('custom_doh_url_input'),
            controller: _customCtrl,
            keyboardType: TextInputType.url,
            style: TextStyle(fontFamily: 'Inter', fontSize: 13.5, color: fg),
            decoration: InputDecoration(
              hintText: 'https://dns.example.com/dns-query',
              hintStyle: TextStyle(color: sub, fontSize: 13.0),
              errorText: _customError,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10.0),
                borderSide: BorderSide(color: borderColor),
              ),
            ),
            onSubmitted: (_) => _saveCustomUrl(),
          ),
          const SizedBox(height: 10.0),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('save_custom_doh_button'),
              onPressed: _saveCustomUrl,
              style: FilledButton.styleFrom(
                backgroundColor: fg,
                foregroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
              ),
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuad9Leading(bool isDark) {
    final bg = isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);
    final border = isDark ? const Color(0xFF2A3245) : const Color(0xFFE2E8F0);
    final fg = isDark ? Colors.white : const Color(0xFF0F172A);
    return Container(
      width: 38.0,
      height: 38.0,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11.0),
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: Text(
        '9',
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 16.0,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  IconData _iconForProvider(DnsProvider provider) => switch (provider) {
        DnsProvider.system => PhosphorIcons.deviceMobile,
        DnsProvider.cloudflare => PhosphorIcons.cloudCheck,
        DnsProvider.google => PhosphorIcons.googleLogo,
        DnsProvider.quad9 => PhosphorIcons.numberCircleNine,
        DnsProvider.adguard => PhosphorIcons.shieldCheck,
        DnsProvider.custom => PhosphorIcons.slidersHorizontal,
      };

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
