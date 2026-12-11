import 'package:browser/features/settings/screens/homepage_settings_screen.dart';
import 'package:browser/features/settings/screens/settings_screen.dart';
import 'package:browser/features/settings/screens/theme_settings_screen.dart';
import 'package:browser/features/settings/widgets/settings_two_pane_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

void main() {
  group('Tablet two-pane settings', () {
    testWidgets('detail pane builds a single initial route', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SettingsDetailPane(route: '/settings/theme')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ThemeSettingsScreen), findsOneWidget);
      // The default Navigator initial-route expansion stacks '/', '/settings'
      // and '/settings/theme', which makes the pane think it can pop.
      expect(find.byIcon(PhosphorIcons.caretLeft), findsNothing);
    });

    testWidgets('keeps the selected detail screen after the viewport rotates', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SettingsDetailPane(route: '/settings/theme')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ThemeSettingsScreen), findsOneWidget);

      tester.view.physicalSize = const Size(800, 1200);
      await tester.pumpAndSettle();

      expect(find.byType(ThemeSettingsScreen), findsOneWidget);
      expect(find.byType(HomepageSettingsScreen), findsNothing);
    });

    testWidgets('SettingsScreen stays two-pane across a tablet rotation', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: SettingsScreen(embedded: true)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsDetailPane), findsOneWidget);

      tester.view.physicalSize = const Size(800, 1200);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsDetailPane), findsOneWidget);
    });
  });
}
