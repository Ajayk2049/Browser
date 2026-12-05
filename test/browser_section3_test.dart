import 'package:browser/features/browser/models/browser_page_error.dart';
import 'package:browser/features/browser/models/browser_tab.dart';
import 'package:browser/features/browser/widgets/browser_error_view.dart';
import 'package:browser/features/browser/widgets/browser_tabs_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BrowserErrorView triggers reload on pull-to-refresh', (tester) async {
    var reloaded = 0;
    const error = BrowserPageError(
      uri: 'https://example.com',
      errorKey: 'OFFLINE',
      categoryName: 'NETWORK',
      code: -1,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrowserErrorView(
            error: error,
            onReload: () => reloaded++,
            onGoHome: () {},
          ),
        ),
      ),
    );

    await tester.fling(find.byType(SingleChildScrollView), const Offset(0, 350), 800);
    await tester.pumpAndSettle();

    expect(reloaded, 1);
  });

  testWidgets('BrowserTabsSheet displays and reopens recently closed normal tabs', (tester) async {
    RecentlyClosedTab? reopened;
    const closedTab = RecentlyClosedTab(
      url: 'https://example.org/docs',
      title: 'Example Docs',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrowserTabsSheet(
            normalTabs: const [],
            privateTabs: const [],
            recentlyClosedTabs: const [closedTab],
            onSelect: (_, _) {},
            onClose: (_, _) {},
            onNewTab: (_) {},
            onReopenClosed: (tab) => reopened = tab,
          ),
        ),
      ),
    );

    expect(find.text('RECENTLY CLOSED'), findsOneWidget);
    expect(find.text('Example Docs'), findsOneWidget);

    await tester.tap(find.text('Example Docs'));
    await tester.pumpAndSettle();

    expect(reopened, closedTab);
  });
}
