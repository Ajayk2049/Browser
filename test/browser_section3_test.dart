import 'package:browser/features/browser/models/browser_page_error.dart';
import 'package:browser/features/browser/models/browser_tab.dart';
import 'package:browser/features/browser/widgets/browser_error_view.dart';
import 'package:browser/features/browser/widgets/browser_tabs_sheet.dart';
import 'package:browser/features/browser/widgets/browser_toast.dart';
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

  testWidgets('BrowserToast renders above modal sheet and auto-dismisses after 3 seconds', (tester) async {
    var undoCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  builder: (sheetCtx) => ElevatedButton(
                    onPressed: () {
                      BrowserToast.show(
                        sheetCtx,
                        message: 'Closed "YouTube"',
                        actionLabel: 'Undo',
                        top: true,
                        onAction: () => undoCount++,
                      );
                    },
                    child: const Text('Close tab'),
                  ),
                );
              },
              child: const Text('Open sheet'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close tab'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Closed "YouTube"'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    // Vanishes automatically after 3 seconds.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Closed "YouTube"'), findsNothing);
    expect(undoCount, 0);
  });
}
