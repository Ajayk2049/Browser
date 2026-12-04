import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/browser/models/search_engine.dart';
import 'package:browser/features/browser/widgets/browser_address_bar.dart';
import 'package:browser/features/browser/widgets/floating_media_grabber_button.dart';

void main() {
  group('Scroll-hide chrome widgets', () {
    testWidgets('BrowserAddressBar reports focus changes for pinning chrome', (tester) async {
      final controller = TextEditingController(text: 'https://example.com');
      addTearDown(controller.dispose);
      final focusEvents = <bool>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BrowserAddressBar(
                  controller: controller,
                  onSubmitted: (_) {},
                  onReload: () {},
                  selectedEngine: SearchEngine.google,
                  onFocusChanged: focusEvents.add,
                ),
                const Expanded(child: SizedBox()),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(focusEvents, [true]);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(focusEvents, [true, false]);
    });

    testWidgets('FloatingMediaGrabberButton shifts with chromeAnimation', (tester) async {
      final anim = AnimationController(
        vsync: const TestVSync(),
        value: 1.0,
        duration: const Duration(milliseconds: 200),
      );
      addTearDown(anim.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                FloatingMediaGrabberButton(
                  count: 2,
                  chromeAnimation: anim,
                  bottomBarHeight: 65.0,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );

      final visibleTop = tester.getTopLeft(find.byType(FloatingMediaGrabberButton)).dy;
      final visiblePillTop = tester.getTopLeft(find.text('2')).dy;

      anim.value = 0.0;
      await tester.pump();

      final hiddenPillTop = tester.getTopLeft(find.text('2')).dy;
      expect(visibleTop, isNonZero);
      expect(hiddenPillTop - visiblePillTop, closeTo(65.0, 0.5));
    });
  });
}
