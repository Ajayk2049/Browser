import 'package:flutter/material.dart';
import '../screens/app_links_settings_screen.dart';
import '../screens/app_update_screen.dart';
import '../screens/clear_browsing_data_screen.dart';
import '../screens/dns_settings_screen.dart';
import '../screens/downloads_settings_screen.dart';
import '../screens/extensions_screen.dart';
import '../screens/homepage_settings_screen.dart';
import '../screens/manage_search_engines_screen.dart';
import '../screens/media_playback_settings_screen.dart';
import '../screens/search_engine_settings_screen.dart';
import '../screens/startup_settings_screen.dart';
import '../screens/tabs_settings_screen.dart';
import '../screens/text_size_settings_screen.dart';
import '../screens/theme_settings_screen.dart';

/// Right-hand detail pane for 2-pane Settings on landscape tablets.
/// Uses a nested [Navigator] so 2-level sub-routes (e.g. startup, manage
/// search engines) push and pop inside the right pane.
class SettingsDetailPane extends StatefulWidget {
  final String route;

  const SettingsDetailPane({super.key, required this.route});

  @override
  State<SettingsDetailPane> createState() => _SettingsDetailPaneState();
}

class _SettingsDetailPaneState extends State<SettingsDetailPane> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void didUpdateWidget(covariant SettingsDetailPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route != widget.route) {
      _navKey.currentState?.pushNamedAndRemoveUntil(widget.route, (_) => false);
    }
  }

  Widget _buildRoute(String? name) {
    switch (name) {
      case '/settings/homepage':
        return const HomepageSettingsScreen();
      case '/settings/homepage/startup':
        return const StartupSettingsScreen();
      case '/settings/tabs':
        return const TabsSettingsScreen();
      case '/settings/search-engine':
        return const SearchEngineSettingsScreen();
      case '/settings/search-engine/manage':
        return const ManageSearchEnginesScreen();
      case '/settings/app-links':
        return const AppLinksSettingsScreen();
      case '/settings/media-playback':
        return const MediaPlaybackSettingsScreen();
      case '/settings/downloads':
        return const DownloadsSettingsScreen();
      case '/settings/dns':
        return const DnsSettingsScreen();
      case '/settings/extensions':
        return const ExtensionsScreen();
      case '/settings/theme':
        return const ThemeSettingsScreen();
      case '/settings/text-size':
        return const TextSizeSettingsScreen();
      case '/settings/clear-data':
        return const ClearBrowsingDataScreen();
      case '/settings/update':
        return const AppUpdateScreen();
      default:
        return const HomepageSettingsScreen();
    }
  }

  Route<void> _buildPageRoute(RouteSettings settings) {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => _buildRoute(settings.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: _navKey,
      initialRoute: widget.route,
      // Navigator expands a leading-slash route ('/settings/theme') into
      // '/', '/settings' and '/settings/theme' by default, stacking duplicate
      // detail screens and exposing a bogus back arrow. The detail pane only
      // ever needs one initial page.
      onGenerateInitialRoutes: (_, initialRoute) => [
        _buildPageRoute(RouteSettings(name: initialRoute)),
      ],
      onGenerateRoute: _buildPageRoute,
    );
  }
}
