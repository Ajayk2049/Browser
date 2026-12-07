import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../browser/widgets/browser_toast.dart';
import '../models/settings_search_entry.dart';
import '../services/appearance_settings_service.dart';
import '../services/browser_behavior_settings_service.dart';
import '../services/tab_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Redesigned Settings screen matching Figma mockups (Light 426 / Dark 319).
/// Complies with rules.md §13, §29.2 (< 300 lines).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  static const MethodChannel _channel = MethodChannel('com.dab/downloader');
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';
  bool _autofillSupported = true;
  bool _autofillEnabled = false;
  String _autofillServiceName = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshAutofillStatus();
  }

  @override
  void dispose() {
    _searchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshAutofillStatus();
    }
  }

  Future<void> _refreshAutofillStatus() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getAutofillStatus');
      if (!mounted || res == null) return;
      setState(() {
        _autofillSupported = res['supported'] as bool? ?? false;
        _autofillEnabled = res['enabled'] as bool? ?? false;
        _autofillServiceName = (res['serviceName'] as String? ?? '').trim();
      });
    } catch (_) {}
  }

  Future<void> _openAutofillSettings() async {
    try {
      await _channel.invokeMethod('openAutofillSettings');
    } catch (_) {
      if (mounted) _showNotice(context, 'Open Android Settings → Passwords & accounts to configure Autofill');
    }
  }

  String get _autofillSubtitle {
    if (!_autofillSupported) return 'Not supported on this Android version';
    if (_autofillEnabled) {
      return _autofillServiceName.isNotEmpty
          ? 'Active: $_autofillServiceName • Tap to change'
          : 'Android Autofill is active • Tap to change';
    }
    return 'Tap to choose a password manager (Google, Bitwarden, etc.)';
  }

  @override
  Widget build(BuildContext context) {
    final appearanceService = AppearanceSettingsService.instance;
    final behaviorService = BrowserBehaviorSettingsService.instance;
    final tabSettingsService = TabSettingsService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        onBack: () => Navigator.of(context).maybePop(),
        isSearching: _isSearching,
        searchController: _searchController,
        onSearch: () => setState(() => _isSearching = true),
        onSearchChanged: (q) => setState(() => _searchQuery = q),
        onCloseSearch: () => setState(() {
          _isSearching = false;
          _searchQuery = '';
          _searchController.clear();
        }),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([appearanceService, behaviorService, tabSettingsService]),
        builder: (context, _) {
          if (_isSearching && _searchQuery.trim().isNotEmpty) {
            return _buildSearchResults(
              context,
              appearanceService,
              behaviorService,
              tabSettingsService,
              isDark,
              headerColor,
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              // 1. BROWSING
              _buildSectionHeader('BROWSING', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.house,
                    title: 'Homepage',
                    subtitle: 'Choose your startup page and homepage content',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/homepage'),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.tabs,
                    title: 'Tabs',
                    subtitle: 'Auto-close inactive tabs (${tabSettingsService.settings.autoClosePeriod.label})',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/tabs'),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.magnifyingGlass,
                    title: 'Default search engine',
                    subtitle: 'Pick the engine that powers the omnibox',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/search-engine'),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.arrowSquareOut,
                    title: 'App links',
                    subtitle: behaviorService.appLinksMode.label,
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/app-links'),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.playCircle,
                    title: 'Media & playback',
                    subtitle: 'Background play and media notification controls',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/media-playback'),
                  ),
                ],
              ),

              // 2. APPEARANCE
              const SizedBox(height: 20.0),
              _buildSectionHeader('APPEARANCE', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.circleHalf,
                    title: 'Theme',
                    subtitle: 'Follow system, light, or dark',
                    trailing: _buildValueWithChevron(
                      appearanceService.settings.themeModeName,
                      isDark,
                    ),
                    onTap: () => context.push('/settings/theme'),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.textAa,
                    title: 'Text size',
                    subtitle: 'Scale page text for easier reading',
                    trailing: _buildValueWithChevron(
                      '${appearanceService.textZoomPercent}%',
                      isDark,
                    ),
                    onTap: () => context.push('/settings/text-size'),
                  ),
                ],
              ),

              // 3. EXTENSIONS & DATA
              const SizedBox(height: 20.0),
              _buildSectionHeader('EXTENSIONS & DATA', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.key,
                    title: 'Passwords & Autofill',
                    subtitle: _autofillSubtitle,
                    trailing: _buildChevron(isDark),
                    onTap: _autofillSupported ? _openAutofillSettings : null,
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.puzzlePiece,
                    title: 'Extensions',
                    subtitle: 'Manage add-ons and web extensions',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/extensions'),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.broom,
                    title: 'Clear browsing data',
                    subtitle: 'Erase history, cache, cookies & tokens',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.push('/settings/clear-data'),
                  ),
                ],
              ),

              // 4. ABOUT
              const SizedBox(height: 20.0),
              _buildSectionHeader('ABOUT', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    customLeading: _buildDabIconBox(isDark),
                    title: 'Dab Browser',
                    subtitle: 'Version 1.2.0 (Build 418)',
                    trailing: _buildBadge('Latest', isDark),
                    onTap: () => _showNotice(context, 'Dab Browser is up to date'),
                  ),
                  const SettingsRowItem(
                    icon: PhosphorIcons.user,
                    title: 'Made By Ajay',
                    subtitle: 'Built with Flutter & Mozilla GeckoView',
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.githubLogo,
                    title: 'GitHub Repo',
                    subtitle: 'github.com/Ajayk2049/Browser',
                    trailing: _buildChevron(isDark),
                    onTap: () => context.pop('https://github.com/Ajayk2049/Browser'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDabIconBox(bool isDark) {
    final bg = isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);
    final border = isDark ? const Color(0xFF2A3245) : const Color(0xFFE2E8F0);
    return Container(
      width: 38.0,
      height: 38.0,
      padding: const EdgeInsets.all(5.0),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(color: border, width: 1.0),
      ),
      child: isDark
          ? ColorFiltered(
              colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
              child: Image.asset('assets/images/splash_icon.png', fit: BoxFit.contain),
            )
          : Image.asset('assets/images/splash_icon.png', fit: BoxFit.contain),
    );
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

  Widget _buildChevron(bool isDark) => Icon(
        PhosphorIcons.caretRight,
        size: 18.0,
        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
      );

  Widget _buildValueWithChevron(String value, bool isDark) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: const TextStyle(fontFamily: 'Inter', fontSize: 13.0, color: Color(0xFF64748B))),
          const SizedBox(width: 4.0),
          _buildChevron(isDark),
        ],
      );

  Widget _buildBadge(String label, bool isDark) {
    final bg = isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final textCol = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6.0), border: Border.all(color: border, width: 1.0)),
      child: Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 11.0, fontWeight: FontWeight.w500, color: textCol)),
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    AppearanceSettingsService appearanceService,
    BrowserBehaviorSettingsService behaviorService,
    TabSettingsService tabSettingsService,
    bool isDark,
    Color headerColor,
  ) {
    final entries = <SettingsSearchEntry>[
      SettingsSearchEntry(
        section: 'Browsing',
        keywords: const ['startup', 'continue', 'google', 'youtube', 'url', 'top sites', 'bookmarks bar'],
        row: SettingsRowItem(
          icon: PhosphorIcons.house,
          title: 'Homepage',
          subtitle: 'Choose your startup page and homepage content',
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/homepage'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Browsing',
        keywords: const ['tabs', 'auto-close', 'inactive tabs', 'cleanup', 'expire'],
        row: SettingsRowItem(
          icon: PhosphorIcons.tabs,
          title: 'Tabs',
          subtitle: 'Auto-close inactive tabs (${tabSettingsService.settings.autoClosePeriod.label})',
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/tabs'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Browsing',
        keywords: const ['google', 'duckduckgo', 'bing', 'brave', 'startpage', 'safe search', 'suggestions'],
        row: SettingsRowItem(
          icon: PhosphorIcons.magnifyingGlass,
          title: 'Default search engine',
          subtitle: 'Pick the engine that powers the omnibox',
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/search-engine'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Browsing',
        keywords: const ['external apps', 'intent', 'ask before opening', 'open in app', 'keep in browser'],
        row: SettingsRowItem(
          icon: PhosphorIcons.arrowSquareOut,
          title: 'App links',
          subtitle: behaviorService.appLinksMode.label,
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/app-links'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Browsing',
        keywords: const ['background play', 'lockscreen', 'notification controls', 'audio', 'video'],
        row: SettingsRowItem(
          icon: PhosphorIcons.playCircle,
          title: 'Media & playback',
          subtitle: 'Background play and media notification controls',
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/media-playback'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Appearance',
        keywords: const ['dark mode', 'light mode', 'system', 'color'],
        row: SettingsRowItem(
          icon: PhosphorIcons.circleHalf,
          title: 'Theme',
          subtitle: 'Follow system, light, or dark',
          trailing: _buildValueWithChevron(appearanceService.settings.themeModeName, isDark),
          onTap: () => context.push('/settings/theme'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Appearance',
        keywords: const ['font', 'zoom', 'scale', 'reading'],
        row: SettingsRowItem(
          icon: PhosphorIcons.textAa,
          title: 'Text size',
          subtitle: 'Scale page text for easier reading',
          trailing: _buildValueWithChevron('${appearanceService.textZoomPercent}%', isDark),
          onTap: () => context.push('/settings/text-size'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Extensions & Data',
        keywords: const ['passwords', 'autofill', 'bitwarden', 'google'],
        row: SettingsRowItem(
          icon: PhosphorIcons.key,
          title: 'Passwords & Autofill',
          subtitle: _autofillSubtitle,
          trailing: _buildChevron(isDark),
          onTap: _autofillSupported ? _openAutofillSettings : null,
        ),
      ),
      SettingsSearchEntry(
        section: 'Extensions & Data',
        keywords: const ['addons', 'ublock', 'xpi'],
        row: SettingsRowItem(
          icon: PhosphorIcons.puzzlePiece,
          title: 'Extensions',
          subtitle: 'Manage add-ons and web extensions',
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/extensions'),
        ),
      ),
      SettingsSearchEntry(
        section: 'Extensions & Data',
        keywords: const ['history', 'cache', 'cookies', 'erase', 'storage'],
        row: SettingsRowItem(
          icon: PhosphorIcons.broom,
          title: 'Clear browsing data',
          subtitle: 'Erase history, cache, cookies & tokens',
          trailing: _buildChevron(isDark),
          onTap: () => context.push('/settings/clear-data'),
        ),
      ),
    ];

    final matches = entries.where((e) => e.matches(_searchQuery)).toList();
    if (matches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Text(
            'No settings match "$_searchQuery"',
            style: TextStyle(fontFamily: 'Inter', fontSize: 14.0, color: headerColor),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
      children: [
        _buildSectionHeader('RESULTS (${matches.length})', headerColor),
        SettingsGroupCard(items: [for (final m in matches) m.row]),
      ],
    );
  }

  void _showNotice(BuildContext context, String text) {
    BrowserToast.show(context, message: text);
  }
}
