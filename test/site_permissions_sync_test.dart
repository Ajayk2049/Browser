import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/browser/services/site_permissions_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SitePermissionsService syncs permission grants and resets to native channel', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.dab/downloader');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call);
        return true;
      },
    );
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    final svc = SitePermissionsService.instance;
    svc.setPermissionsForTesting({});
    await svc.setPermission('https://meet.google.com/room', 'camera', true);
    await svc.setPermission('meet.google.com', 'microphone', true);

    expect(svc.isAllowed('meet.google.com', 'camera'), isTrue);
    expect(calls.where((c) => c.method == 'syncSitePermissions').length, 2);
    final lastArgs = Map<dynamic, dynamic>.from(calls.last.arguments as Map);
    expect(lastArgs['meet.google.com'], {'camera': true, 'microphone': true});

    await svc.resetPermissions('meet.google.com');
    final afterReset = Map<dynamic, dynamic>.from(calls.last.arguments as Map);
    expect(afterReset, isEmpty);
  });
}
