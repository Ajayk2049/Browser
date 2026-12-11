import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:browser/features/settings/screens/app_links_settings_screen.dart';
import 'package:browser/features/settings/screens/media_playback_settings_screen.dart';
import 'package:browser/features/settings/screens/settings_screen.dart';
import 'package:browser/features/settings/services/browser_behavior_settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BrowserBehaviorSettingsService & Settings sub-pages', () {
    late List<MethodCall> calls;

    setUp(() {
      calls = <MethodCall>[];
      const channel = MethodChannel('com.dab/downloader');
      bool notificationsGranted = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async {
          calls.add(call);
          if (call.method == 'getAutofillStatus') {
            return {'supported': true, 'enabled': false, 'serviceName': ''};
          }
          if (call.method == 'getMediaPermissionsStatus') {
            return {
              'notifications': notificationsGranted,
            };
          }
          if (call.method == 'requestNotificationPermission') {
            notificationsGranted = true;
            return true;
          }
          return true;
        },
      );
      BrowserBehaviorSettingsService.instance.setForTesting(
        appLinksMode: AppLinksMode.prompt,
        backgroundPlayEnabled: false,
        mediaControlsEnabled: true,
        notificationsGranted: true,
      );
    });

    tearDown(() {
      const channel = MethodChannel('com.dab/downloader');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('updates defaults and syncs browser behavior to native channel', () async {
      final svc = BrowserBehaviorSettingsService.instance;
      await svc.setBackgroundPlayEnabled(true);
      await svc.setMediaControlsEnabled(false);
      await svc.setAppLinksMode(AppLinksMode.always);

      final syncCalls = calls.where((c) => c.method == 'syncBrowserBehavior').toList();
      expect(syncCalls.length, 3);
      final latest = Map<dynamic, dynamic>.from(syncCalls.last.arguments as Map);
      expect(latest['appLinksMode'], 'always');
      expect(latest['backgroundPlayEnabled'], isTrue);
      expect(latest['mediaControlsEnabled'], isFalse);
      expect(latest['pipEnabled'], isFalse);
    });

    testWidgets('SettingsScreen navigates to full App links and Media & playback sub-pages', (tester) async {
      // Keep this test on the phone single-pane navigation path. The default
      // 800x600 test view counts as a tablet and would open a detail pane
      // instead of pushing a route.
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
          GoRoute(path: '/settings/app-links', builder: (context, state) => const AppLinksSettingsScreen()),
          GoRoute(path: '/settings/media-playback', builder: (context, state) => const MediaPlaybackSettingsScreen()),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      // SettingsScreen shows compact navigation rows instead of inline media toggles.
      expect(find.text('App links'), findsOneWidget);
      expect(find.text('Ask before opening'), findsOneWidget);
      expect(find.text('Media & playback'), findsOneWidget);
      expect(find.text('Background & lockscreen play'), findsNothing);

      // Navigate to full-screen App links settings page.
      await tester.tap(find.text('App links'));
      await tester.pumpAndSettle();
      expect(find.byType(AppLinksSettingsScreen), findsOneWidget);
      expect(find.text('EXTERNAL APP LINKS'), findsOneWidget);
      expect(find.text('Open in app directly'), findsOneWidget);
      expect(find.text('Always keep in browser'), findsOneWidget);

      await tester.tap(find.text('Always keep in browser'));
      await tester.pumpAndSettle();
      expect(BrowserBehaviorSettingsService.instance.appLinksMode, AppLinksMode.browser);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Always keep in browser'), findsOneWidget);

      // Navigate to full-screen Media & playback settings page.
      await tester.tap(find.text('Media & playback'));
      await tester.pumpAndSettle();
      expect(find.byType(MediaPlaybackSettingsScreen), findsOneWidget);
      expect(find.text('PLAYBACK & CONTROLS'), findsOneWidget);
      expect(find.text('Background & lockscreen play'), findsOneWidget);
      expect(find.text('Media notification controls'), findsOneWidget);
      expect(find.text('Picture-in-Picture'), findsNothing);

      await tester.tap(find.text('Background & lockscreen play'));
      await tester.pumpAndSettle();
      expect(BrowserBehaviorSettingsService.instance.backgroundPlayEnabled, isTrue);

      router.pop();
      await tester.pumpAndSettle();

      // Open inline search in Settings and filter by sub-page keyword ("background play").
      await tester.tap(find.byType(IconButton).last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'background play');
      await tester.pumpAndSettle();
      expect(find.text('Media & playback'), findsOneWidget);
      expect(find.text('Homepage'), findsNothing);
    });
  });
}
