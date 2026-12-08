import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/browser/models/search_engine.dart';
import 'package:browser/features/browser/services/tab_persistence_service.dart';
import 'package:browser/features/settings/screens/homepage_settings_screen.dart';
import 'package:browser/features/settings/screens/manage_search_engines_screen.dart';
import 'package:browser/features/settings/screens/startup_settings_screen.dart';
import 'package:browser/features/settings/screens/tabs_settings_screen.dart';
import 'package:browser/features/settings/services/homepage_settings_service.dart';
import 'package:browser/features/settings/services/search_engine_settings_service.dart';
import 'package:browser/features/settings/services/tab_settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('dab_settings_fixes_test_');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathChannel,
      (call) async => tempDir.path,
    );
  });

  tearDownAll(() async {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathChannel,
      null,
    );
    if (tempDir.existsSync()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {
        // Windows may briefly hold a lock on the temp files; best-effort cleanup.
      }
    }
  });

  group('HomepageSettingsModel & StartupMode', () {
    test('migrates legacy openOnStartup: false to continueLast', () {
      final model = HomepageSettingsModel.fromJson({'openOnStartup': false});
      expect(model.startupMode, StartupMode.continueLast);
      expect(model.resolvedStartupUrl, isNull);
    });

    test('migrates legacy customHomepageUrl when startupMode absent', () {
      final model = HomepageSettingsModel.fromJson({
        'openOnStartup': true,
        'customHomepageUrl': 'https://news.ycombinator.com',
      });
      expect(model.startupMode, StartupMode.custom);
      expect(model.resolvedStartupUrl, 'https://news.ycombinator.com');
    });

    test('resolves preset URLs for Google and YouTube', () {
      const g = HomepageSettingsModel(startupMode: StartupMode.google);
      const yt = HomepageSettingsModel(startupMode: StartupMode.youtube);
      expect(g.resolvedStartupUrl, 'https://www.google.com');
      expect(yt.resolvedStartupUrl, 'https://m.youtube.com');
    });
  });

  group('TabPersistenceService auto-close pruning', () {
    test('drops tabs older than autoCloseAfterDays and updates activeTabUrl', () async {
      final now = DateTime(2026, 12, 7, 12);
      final oldMs = now.subtract(const Duration(days: 10)).millisecondsSinceEpoch;
      final freshMs = now.subtract(const Duration(days: 2)).millisecondsSinceEpoch;

      await TabPersistenceService.instance.saveSession(
        [
          TabPersistenceRecord(id: 't1', url: 'https://old.example', title: 'Old', lastAccessedAtMs: oldMs),
          TabPersistenceRecord(id: 't2', url: 'https://fresh.example', title: 'Fresh', lastAccessedAtMs: freshMs),
        ],
        activeTabUrl: 'https://old.example',
      );

      final snapshot = await TabPersistenceService.instance.loadSession(
        autoCloseAfterDays: 7,
        now: now,
      );
      expect(snapshot.tabs.length, 1);
      expect(snapshot.tabs.first.url, 'https://fresh.example');
      expect(snapshot.activeTabUrl, 'https://fresh.example');
    });
  });

  group('SearchEngineSettingsService ordering & deletion', () {
    setUp(() async {
      await SearchEngineSettingsService.instance.restoreDefaultEngines();
      await SearchEngineSettingsService.instance.updateSettings(
        (s) => s.copyWith(defaultEngine: SearchEngine.google),
      );
    });

    test('reorders engines, updates default on removal, and refuses deleting last engine', () async {
      final svc = SearchEngineSettingsService.instance;
      await svc.reorderEngines(0, 3); // move Google after Bing (duckDuckGo, bing, google, ...)
      expect(svc.settings.orderedActiveEngines.first, SearchEngine.duckDuckGo);

      await svc.removeEngine(SearchEngine.google);
      expect(svc.settings.orderedActiveEngines.contains(SearchEngine.google), isFalse);
      expect(svc.settings.defaultEngine, SearchEngine.duckDuckGo);

      // Remove remaining down to 1
      for (final e in List<SearchEngine>.from(svc.settings.orderedActiveEngines).skip(1)) {
        await svc.removeEngine(e);
      }
      expect(svc.settings.orderedActiveEngines.length, 1);
      final sole = svc.settings.orderedActiveEngines.first;
      await svc.removeEngine(sole);
      expect(svc.settings.orderedActiveEngines, [sole]);

      await svc.restoreDefaultEngines();
      expect(svc.settings.orderedActiveEngines.length, 5);
    });
  });

  group('Settings screens UI', () {
    testWidgets('TabsSettingsScreen selects single auto-close period', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: TabsSettingsScreen()));
      await tester.pumpAndSettle();

      for (final period in TabAutoClosePeriod.values) {
        expect(find.text(period.label), findsOneWidget);
      }
      await tester.tap(find.text('After 7 days'));
      await tester.pumpAndSettle();
      expect(TabSettingsService.instance.settings.autoClosePeriod, TabAutoClosePeriod.days7);
    });

    testWidgets('HomepageSettingsScreen omits removed toggles and opens StartupSettingsScreen', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomepageSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('New tab opens homepage'), findsNothing);
      expect(find.text('Show saved pages'), findsNothing);
      expect(find.text('On startup'), findsOneWidget);

      await tester.tap(find.text('On startup'));
      await tester.pumpAndSettle();
      expect(find.byType(StartupSettingsScreen), findsOneWidget);
      expect(find.text('Continue where you left off'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
      expect(find.text('YouTube'), findsOneWidget);
      expect(find.text('Custom URL'), findsOneWidget);
    });

    testWidgets('ManageSearchEnginesScreen supports deleting and restoring engines', (tester) async {
      await tester.runAsync(() => SearchEngineSettingsService.instance.restoreDefaultEngines());
      await tester.pumpWidget(const MaterialApp(home: ManageSearchEnginesScreen()));
      await tester.pumpAndSettle();

      expect(find.text('DuckDuckGo'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete DuckDuckGo'));
      await tester.pumpAndSettle();

      expect(find.text('DuckDuckGo'), findsNothing);
      expect(find.text('Restore default engines'), findsOneWidget);
    });
  });
}
