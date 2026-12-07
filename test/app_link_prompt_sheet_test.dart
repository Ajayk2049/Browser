import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/browser/models/app_link_prompt_request.dart';
import 'package:browser/features/browser/widgets/app_link_prompt_sheet.dart';

void main() {
  // Valid 1x1 transparent PNG bytes.
  final png1x1 = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  group('AppLinkPromptSheet', () {
    testWidgets('displays app name, url, icon, default checkbox, and both actions', (tester) async {
      AppLinkPromptDecision? decision;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  decision = await AppLinkPromptSheet.show(
                    context,
                    request: AppLinkPromptRequest(
                      url: 'https://m.youtube.com/watch?v=dQw4w9WgXcQ',
                      appLabel: 'YouTube',
                      packageName: 'com.google.android.youtube',
                      appIconBytes: png1x1,
                    ),
                  );
                },
                child: const Text('Prompt'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();

      expect(find.text('Open in YouTube?'), findsOneWidget);
      expect(find.text('https://m.youtube.com/watch?v=dQw4w9WgXcQ'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Make selected action default'), findsOneWidget);
      expect(find.text('Open in browser'), findsOneWidget);
      expect(find.text('Open in app'), findsOneWidget);

      await tester.tap(find.text('Make selected action default'));
      await tester.pump();
      await tester.tap(find.text('Open in app'));
      await tester.pumpAndSettle();

      expect(decision, isNotNull);
      expect(decision!.openInApp, isTrue);
      expect(decision!.makeDefault, isTrue);
    });

    testWidgets('returns openInApp: false when Open in browser is selected', (tester) async {
      AppLinkPromptDecision? decision;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  decision = await AppLinkPromptSheet.show(
                    context,
                    request: const AppLinkPromptRequest(
                      url: 'https://maps.google.com/',
                      appLabel: 'Maps',
                      packageName: 'com.google.android.apps.maps',
                    ),
                  );
                },
                child: const Text('Prompt'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open in browser'));
      await tester.pumpAndSettle();

      expect(decision, isNotNull);
      expect(decision!.openInApp, isFalse);
      expect(decision!.makeDefault, isFalse);
    });
  });
}
