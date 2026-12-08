import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/downloads/services/download_preferences_service.dart';
import 'package:browser/features/settings/screens/downloads_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('dab_downloads_settings_test_');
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
      await tempDir.delete(recursive: true);
    }
  });

  group('DownloadsSettingsScreen & DownloadPreferencesService', () {
    testWidgets('defaults to disabled and toggles Download confirmation preference', (tester) async {
      final prefs = DownloadPreferencesService.instance;
      await prefs.init();

      expect(prefs.confirmBeforeDownload, isFalse);

      await tester.pumpWidget(
        const MaterialApp(home: DownloadsSettingsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Downloads'), findsOneWidget);
      expect(find.text('CONFIRMATION'), findsOneWidget);
      expect(find.text('Download confirmation'), findsOneWidget);
      expect(find.text('Start downloads automatically without asking'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(prefs.confirmBeforeDownload, isTrue);
      expect(find.textContaining('Ask before starting downloads'), findsOneWidget);

      // Restore default for other tests.
      await prefs.setConfirmBeforeDownload(false);
    });
  });
}
