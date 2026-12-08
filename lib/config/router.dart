import 'package:go_router/go_router.dart';
import '../features/browser/screens/bookmarks_screen.dart';
import '../features/browser/screens/browser_screen.dart';
import '../features/browser/screens/history_screen.dart';
import '../features/downloads/downloads.dart';
import '../features/onboarding/screens/onboarding_screen.dart';
import '../features/onboarding/services/onboarding_service.dart';
import '../features/settings/screens/clear_browsing_data_screen.dart';
import '../features/settings/screens/extensions_screen.dart';
import '../features/settings/screens/homepage_settings_screen.dart';
import '../features/settings/screens/manage_search_engines_screen.dart';
import '../features/settings/screens/search_engine_settings_screen.dart';
import '../features/settings/screens/startup_settings_screen.dart';
import '../features/settings/screens/tabs_settings_screen.dart';
import '../features/settings/screens/text_size_settings_screen.dart';
import '../features/settings/screens/theme_settings_screen.dart';
import '../features/settings/settings.dart';

/// App router configuration adhering to rules.md §29.5 and §32.3.
final appRouter = GoRouter(
  initialLocation:
      OnboardingService.instance.hasCompletedOnboarding ? '/' : '/welcome',
  refreshListenable: OnboardingService.instance,
  redirect: (context, state) {
    final hasCompleted = OnboardingService.instance.hasCompletedOnboarding;
    final isOnWelcome = state.matchedLocation == '/welcome';

    if (!hasCompleted && !isOnWelcome) {
      return '/welcome';
    }
    if (hasCompleted && isOnWelcome) {
      return '/';
    }
    return null;
  },
  routes: [
    GoRoute(
      path: '/welcome',
      name: 'welcome',
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/',
      name: 'browser',
      builder: (context, state) => const BrowserScreen(),
    ),
    GoRoute(
      path: '/bookmarks',
      name: 'bookmarks',
      builder: (context, state) => const BookmarksScreen(),
    ),
    GoRoute(
      path: '/history',
      name: 'history',
      builder: (context, state) => const HistoryScreen(),
    ),
    GoRoute(
      path: '/downloads',
      name: 'downloads',
      builder: (context, state) => const DownloadsScreen(),
    ),
    GoRoute(
      path: '/settings',
      name: 'settings',
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/settings/homepage',
      name: 'homepage_settings',
      builder: (context, state) => const HomepageSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/homepage/startup',
      name: 'startup_settings',
      builder: (context, state) => const StartupSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/tabs',
      name: 'tabs_settings',
      builder: (context, state) => const TabsSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/search-engine',
      name: 'search_engine_settings',
      builder: (context, state) => const SearchEngineSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/search-engine/manage',
      name: 'manage_search_engines',
      builder: (context, state) => const ManageSearchEnginesScreen(),
    ),
    GoRoute(
      path: '/settings/app-links',
      name: 'app_links_settings',
      builder: (context, state) => const AppLinksSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/media-playback',
      name: 'media_playback_settings',
      builder: (context, state) => const MediaPlaybackSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/downloads',
      name: 'downloads_settings',
      builder: (context, state) => const DownloadsSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/extensions',
      name: 'extensions_settings',
      builder: (context, state) => const ExtensionsScreen(),
    ),
    GoRoute(
      path: '/settings/theme',
      name: 'theme_settings',
      builder: (context, state) => const ThemeSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/text-size',
      name: 'text_size_settings',
      builder: (context, state) => const TextSizeSettingsScreen(),
    ),
    GoRoute(
      path: '/settings/clear-data',
      name: 'clear_data_settings',
      builder: (context, state) => const ClearBrowsingDataScreen(),
    ),
    GoRoute(
      path: '/settings/update',
      name: 'app_update',
      builder: (context, state) => AppUpdateScreen(
        initialInfo:
            state.extra is AppVersionInfo ? state.extra as AppVersionInfo : null,
      ),
    ),
  ],
);
