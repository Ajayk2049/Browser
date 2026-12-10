import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../settings/services/appearance_settings_service.dart';
import '../models/app_link_prompt_request.dart';
import '../models/browser_context_element.dart';
import '../utils/platform_view_rendering.dart';

/// Controller for interacting with native Mozilla GeckoView.
class GeckoBrowserController {
  MethodChannel? _channel;

  void _attach(int viewId) {
    _channel = MethodChannel('com.dab/geckoview_$viewId');
  }

  void _detach() {
    _channel = null;
  }

  Future<void> setActive(bool active, {bool? priorityHigh}) async {
    await _channel?.invokeMethod('setActive', {
      'active': active,
      'priorityHigh': ?priorityHigh,
    });
  }

  Future<void> loadUrl(String url) async {
    await _channel?.invokeMethod('loadUrl', {'url': url});
  }

  Future<void> proceedInsecure(String url) async {
    await _channel?.invokeMethod('proceedInsecure', {'url': url});
  }

  Future<void> goBack() async {
    await _channel?.invokeMethod('goBack');
  }

  Future<void> goForward() async {
    await _channel?.invokeMethod('goForward');
  }

  Future<void> reload() async {
    await _channel?.invokeMethod('reload');
  }

  /// Retries the last user-intended destination. Native decides between a
  /// plain reload and re-navigating to the preserved requested URL.
  Future<void> retry() async {
    await _channel?.invokeMethod('retry');
  }

  Future<void> stop() async {
    await _channel?.invokeMethod('stop');
  }

  Future<void> exitFullScreen() async {
    await _channel?.invokeMethod('exitFullScreen');
  }

  Future<void> setFontSizeFactor(double factor) async {
    await _channel?.invokeMethod('setFontSizeFactor', {'factor': factor});
  }

  Future<void> setDesktopMode(bool enabled) async {
    await _channel?.invokeMethod('setDesktopMode', {'enabled': enabled});
  }

  Future<void> findInPage(String text, {bool forward = true}) async {
    await _channel?.invokeMethod('findInPage', {'text': text, 'forward': forward});
  }

  Future<void> clearFindInPage() async {
    await _channel?.invokeMethod('clearFindInPage');
  }

  Future<String?> saveAsPdf() async {
    try {
      return await _channel?.invokeMethod<String>('saveAsPdf');
    } catch (_) {
      return null;
    }
  }

  Future<bool> printPage() async {
    try {
      return await _channel?.invokeMethod<bool>('printPage') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setChromeVisible(bool visible) async {
    await _channel?.invokeMethod('setChromeVisible', {'visible': visible});
  }

  /// Reports the system navigation-bar inset and keyboard state so Gecko can
  /// size the page viewport between the app's top and bottom chrome.
  Future<void> setChromeMetrics(double bottomInset, {required bool keyboardOpen}) async {
    await _channel?.invokeMethod('setChromeMetrics', {
      'bottomInset': bottomInset,
      'keyboardOpen': keyboardOpen,
    });
  }
}

/// Native AndroidView embedding official Mozilla GeckoView with Hybrid Composition.
class GeckoBrowserView extends StatefulWidget {
  final String initialUrl;
  final GeckoBrowserController controller;
  final bool isPrivate;
  final bool isActive;
  final bool isDesktopMode;
  final ValueChanged<String>? onPageStarted;
  final ValueChanged<bool>? onPageFinished;
  final ValueChanged<int>? onProgressChanged;
  final ValueChanged<String>? onLocationChanged;
  final ValueChanged<String>? onTitleChanged;
  final ValueChanged<bool>? onCanGoBack;
  final ValueChanged<bool>? onCanGoForward;
  final ValueChanged<String>? onDownloadPrompt;
  final void Function(String url, String title, String type)? onMediaDetected;
  final void Function(int current, int total)? onFinderResult;
  final void Function(String uri, int code, String errorKey, String categoryName)? onWebResourceError;
  final ValueChanged<BrowserContextElement>? onContextMenu;
  final ValueChanged<String>? onSearchSelectedText;
  final ValueChanged<bool>? onFullScreen;
  final ValueChanged<bool>? onChromeVisibilityChanged;
  final void Function(String host, String permission)? onSitePermissionGranted;
  final Future<AppLinkPromptDecision?> Function(AppLinkPromptRequest request)? onAppLinkPrompt;

  const GeckoBrowserView({
    super.key,
    required this.initialUrl,
    required this.controller,
    this.isPrivate = false,
    this.isActive = true,
    this.isDesktopMode = false,
    this.onPageStarted,
    this.onPageFinished,
    this.onProgressChanged,
    this.onLocationChanged,
    this.onTitleChanged,
    this.onCanGoBack,
    this.onCanGoForward,
    this.onDownloadPrompt,
    this.onMediaDetected,
    this.onFinderResult,
    this.onWebResourceError,
    this.onContextMenu,
    this.onSearchSelectedText,
    this.onFullScreen,
    this.onChromeVisibilityChanged,
    this.onSitePermissionGranted,
    this.onAppLinkPrompt,
  });

  @override
  State<GeckoBrowserView> createState() => _GeckoBrowserViewState();
}

class _GeckoBrowserViewState extends State<GeckoBrowserView> {
  MethodChannel? _channel;

  /// Every mounted GeckoView applies runtime-wide font zoom changes, so keep
  /// the registry instead of letting the last-mounted tab monopolise the
  /// static callback. Closing a tab removes it from the registry.
  static final Set<GeckoBrowserController> _liveControllers = {};

  static void _applyFontSizeFactor(double factor) {
    for (final controller in List<GeckoBrowserController>.of(_liveControllers)) {
      controller.setFontSizeFactor(factor);
    }
  }

  static bool _readAppForeground() {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  void initState() {
    super.initState();
    _liveControllers.add(widget.controller);
    AppearanceSettingsService.onFontSizeFactorChanged = _applyFontSizeFactor;
  }

  @override
  void didUpdateWidget(covariant GeckoBrowserView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      widget.controller.setActive(widget.isActive);
    }
  }

  void _onPlatformViewCreated(int id) {
    widget.controller._attach(id);
    _channel = MethodChannel('com.dab/geckoview_$id')
      ..setMethodCallHandler(_handleMethodCall);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    final args = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'onPageStart':
        widget.onPageStarted?.call(args['url'] as String? ?? '');
        break;
      case 'onPageStop':
        widget.onPageFinished?.call(args['success'] as bool? ?? true);
        break;
      case 'onProgressChange':
        widget.onProgressChanged?.call((args['progress'] as num?)?.toInt() ?? 0);
        break;
      case 'onLocationChange':
        widget.onLocationChanged?.call(args['url'] as String? ?? '');
        break;
      case 'onTitleChange':
        widget.onTitleChanged?.call(args['title'] as String? ?? '');
        break;
      case 'onCanGoBack':
        widget.onCanGoBack?.call(args['canGoBack'] as bool? ?? false);
        break;
      case 'onCanGoForward':
        widget.onCanGoForward?.call(args['canGoForward'] as bool? ?? false);
        break;
      case 'onDownloadPrompt':
        final url = args['url'] as String? ?? '';
        if (url.isNotEmpty) widget.onDownloadPrompt?.call(url);
        break;
      case 'onMediaDetected':
        final u = args['url'] as String? ?? '';
        final t = args['title'] as String? ?? '';
        final typ = args['type'] as String? ?? 'video';
        if (u.isNotEmpty) widget.onMediaDetected?.call(u, t, typ);
        break;
      case 'onFinderResult':
        widget.onFinderResult?.call(
          (args['current'] as num?)?.toInt() ?? 0,
          (args['total'] as num?)?.toInt() ?? 0,
        );
        break;
      case 'onWebResourceError':
        widget.onWebResourceError?.call(
          args['uri'] as String? ?? '',
          (args['code'] as num?)?.toInt() ?? 0,
          args['errorKey'] as String? ?? 'UNKNOWN',
          args['categoryName'] as String? ?? 'NETWORK',
        );
        break;
      case 'onContextMenu':
        widget.onContextMenu?.call(BrowserContextElement.fromMap(args));
        break;
      case 'onSearchSelectedText':
        final text = (args['text'] as String? ?? '').trim();
        if (text.isNotEmpty) widget.onSearchSelectedText?.call(text);
        break;
      case 'onFullScreen':
        widget.onFullScreen?.call(args['fullScreen'] as bool? ?? false);
        break;
      case 'onChromeVisibilityChanged':
        widget.onChromeVisibilityChanged?.call(args['visible'] as bool? ?? true);
        break;
      case 'onSitePermissionGranted':
        final host = args['host'] as String? ?? '';
        final perm = args['permission'] as String? ?? '';
        if (host.isNotEmpty && perm.isNotEmpty) {
          widget.onSitePermissionGranted?.call(host, perm);
        }
        break;
      case 'onAppLinkPrompt':
        final handler = widget.onAppLinkPrompt;
        if (handler == null) return null;
        final decision = await handler(AppLinkPromptRequest.fromMap(args));
        return decision?.toMap();
    }
  }

  @override
  void dispose() {
    _liveControllers.remove(widget.controller);
    _channel?.setMethodCallHandler(null);
    widget.controller._detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const Center(child: Text('GeckoView is supported on Android only'));
    }

    const viewType = 'com.dab/geckoview';
    final colorScheme = Theme.of(context).colorScheme;
    final mediaQuery = MediaQuery.of(context);
    final creationParams = {
      'initialUrl': widget.initialUrl,
      'fontSizeFactor': AppearanceSettingsService.instance.fontSizeFactor,
      'isPrivate': widget.isPrivate,
      'isActive': widget.isActive,
      'isAppForeground': _readAppForeground(),
      'isDesktopMode': widget.isDesktopMode,
      // Dynamic-toolbar metrics: the page viewport must exclude the system
      // navigation bar and shrink to the area above the keyboard when open.
      'bottomInset': mediaQuery.padding.bottom,
      'keyboardOpen': mediaQuery.viewInsets.bottom > 0,
      // Native pull-to-refresh styling (the gesture is handled inside the
      // Android view because it owns all touch events on the web page).
      'surfaceColor': colorScheme.surface.toARGB32(),
      'refreshColor': colorScheme.primary.toARGB32(),
      'refreshBackgroundColor': colorScheme.surfaceContainerHighest.toARGB32(),
    };

    return PlatformViewLink(
      viewType: viewType,
      surfaceFactory: (context, controller) {
        return AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{
            Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
          },
          hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        );
      },
      onCreatePlatformView: (params) {
        final controller = PlatformViewRendering.useHcpp
            ? PlatformViewsService.initHybridAndroidView(
                id: params.id,
                viewType: viewType,
                layoutDirection: TextDirection.ltr,
                creationParams: creationParams,
                creationParamsCodec: const StandardMessageCodec(),
                onFocus: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  params.onFocusChanged(true);
                },
              )
            : PlatformViewsService.initExpensiveAndroidView(
                id: params.id,
                viewType: viewType,
                layoutDirection: TextDirection.ltr,
                creationParams: creationParams,
                creationParamsCodec: const StandardMessageCodec(),
                onFocus: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  params.onFocusChanged(true);
                },
              );
        return controller
          ..addOnPlatformViewCreatedListener((id) {
            params.onPlatformViewCreated(id);
            _onPlatformViewCreated(id);
          })
          ..create();
      },
    );
  }
}
