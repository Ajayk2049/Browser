import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/browser/widgets/browser_address_bar.dart';
import 'package:browser/features/settings/models/web_extension_item.dart';
import 'package:browser/features/settings/services/web_extension_service.dart';
import 'package:browser/features/settings/widgets/extension_row_tile.dart';

void main() {
  group('Curated extensions & ExtensionRowTile', () {
    test('curatedMarketplace excludes Video Background Play Fix since bgplay is native', () {
      final hasBgPlay = WebExtensionService.curatedMarketplace.any(
        (item) =>
            item.id == 'video-bg-play@janh.de' ||
            item.name.toLowerCase().contains('background play'),
      );
      expect(hasBgPlay, isFalse);
    });

    testWidgets('ExtensionRowTile renders full multi-line name for installed and curated items', (tester) async {
      const longName = 'Very Long Extension Name That Should Wrap Across Multiple Rows Cleanly';
      const installedItem = WebExtensionItem(
        id: 'test-installed',
        name: longName,
        version: '1.2.3',
        isEnabled: true,
      );
      const curatedItem = WebExtensionItem(
        id: 'test-curated',
        name: longName,
        version: '2.0.0',
        category: 'Privacy',
        rating: 4.9,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ExtensionRowTile(item: installedItem, isMarketplace: false),
                ExtensionRowTile(item: curatedItem, isMarketplace: true),
              ],
            ),
          ),
        ),
      );

      final nameTexts = tester.widgetList<Text>(find.text(longName)).toList();
      expect(nameTexts.length, 2);
      for (final widget in nameTexts) {
        expect(widget.maxLines, isNull);
        expect(widget.overflow, isNot(TextOverflow.ellipsis));
      }
    });
  });

  group('BrowserAddressBar URL selection toolbar', () {
    testWidgets('tapping URL bar on webpage selects full URL and opens Copy/Cut toolbar', (tester) async {
      final controller = TextEditingController(text: 'https://example.com/some/path');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrowserAddressBar(
              controller: controller,
              isHome: false,
              onSubmitted: (_) {},
              onReload: () {},
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();

      expect(controller.selection.baseOffset, 0);
      expect(controller.selection.extentOffset, controller.text.length);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Cut'), findsOneWidget);
    });
  });
}
