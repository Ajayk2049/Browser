import 'dart:typed_data';

/// Payload passed from native Android when an external app can handle a URL.
class AppLinkPromptRequest {
  final String url;
  final String appLabel;
  final String packageName;
  final Uint8List? appIconBytes;

  const AppLinkPromptRequest({
    required this.url,
    required this.appLabel,
    required this.packageName,
    this.appIconBytes,
  });

  factory AppLinkPromptRequest.fromMap(Map<dynamic, dynamic> map) {
    final rawIcon = map['iconBytes'];
    return AppLinkPromptRequest(
      url: map['url'] as String? ?? '',
      appLabel: (map['appLabel'] as String? ?? '').trim().isNotEmpty
          ? (map['appLabel'] as String).trim()
          : 'external app',
      packageName: map['packageName'] as String? ?? '',
      appIconBytes: rawIcon is Uint8List ? rawIcon : null,
    );
  }
}

/// User decision returned from [AppLinkPromptSheet] back to native Android.
class AppLinkPromptDecision {
  final bool openInApp;
  final bool makeDefault;

  const AppLinkPromptDecision({
    required this.openInApp,
    required this.makeDefault,
  });

  Map<String, dynamic> toMap() => {
        'openInApp': openInApp,
        'makeDefault': makeDefault,
      };
}
