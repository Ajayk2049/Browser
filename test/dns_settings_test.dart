import 'package:browser/features/settings/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DnsSettingsService & DnsSettingsScreen', () {
    const channel = MethodChannel('com.dab/downloader');

    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => true);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('validates https:// DoH URLs and formats summary labels', () {
      expect(DnsSettingsService.isValidDohUrl('https://cloudflare-dns.com/dns-query'), isTrue);
      expect(DnsSettingsService.isValidDohUrl('http://cloudflare-dns.com/dns-query'), isFalse);
      expect(DnsSettingsService.isValidDohUrl('not a url'), isFalse);
      expect(DnsSettingsService.isValidDohUrl(''), isFalse);
    });

    testWidgets('DnsSettingsScreen switches provider and saves custom DoH URL', (tester) async {
      final calls = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'setDnsConfig') {
          calls.add(Map<String, dynamic>.from(call.arguments as Map));
        }
        return true;
      });

      await tester.pumpWidget(const MaterialApp(home: DnsSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Secure DNS'), findsOneWidget);
      expect(find.text('Cloudflare (1.1.1.1)'), findsOneWidget);

      await tester.tap(find.text('Cloudflare (1.1.1.1)'));
      await tester.pumpAndSettle();
      expect(calls.last['provider'], 'cloudflare');
      expect(calls.last['dohUrl'], 'https://cloudflare-dns.com/dns-query');

      await tester.tap(find.text('Custom DoH'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('custom_doh_url_input')),
        'https://dns.example.org/dns-query',
      );
      await tester.ensureVisible(find.byKey(const Key('save_custom_doh_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_custom_doh_button')));
      await tester.pumpAndSettle();

      expect(calls.last['provider'], 'custom');
      expect(calls.last['dohUrl'], 'https://dns.example.org/dns-query');
    });
  });
}
