import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'camera_permission.dart';
import 'web_test_outcome.dart';

/// The iSelfie Web SDK in a full-screen WebView: loads assets/web/cardio_web_test.html with
/// [origin] as its base URL, starts the test with [config] (see WebTestConfig) and closes with
/// the outcome.
class WebTestPage extends StatefulWidget {
  const WebTestPage({super.key, required this.config, required this.origin});

  final Map<String, Object?> config;

  /// The page's origin, which the iSelfie API checks (CORS).
  final String origin;

  static const _asset = 'assets/web/cardio_web_test.html';

  /// The channel the page answers on (window.IselfieDemo in the page).
  static const _channel = 'IselfieDemo';

  /// Opens the page and waits for the test to end; closing it counts as cancelled.
  static Future<WebTestOutcome> open(
    BuildContext context, {
    required Map<String, Object?> config,
    required String origin,
  }) async {
    if (!await CameraPermission.ensureForWebView()) {
      return const WebTestFailed(
        code: 'CAMERA_PERMISSION_DENIED',
        message: 'Camera permission denied — turn it on in Settings',
      );
    }
    if (!context.mounted) return const WebTestCancelled();
    final outcome = await Navigator.of(context).push<WebTestOutcome>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => WebTestPage(config: config, origin: origin),
      ),
    );
    return outcome ?? const WebTestCancelled();
  }

  @override
  State<WebTestPage> createState() => _WebTestPageState();
}

class _WebTestPageState extends State<WebTestPage> {
  late final WebViewController _controller = _createController();
  bool _isLoading = true;
  bool _hasStarted = false;
  bool _hasEnded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  WebViewController _createController() {
    // iOS: the camera preview plays inline, and the countdown audio may start without a tap.
    final params = WebViewPlatform.instance is WebKitWebViewPlatform
        ? WebKitWebViewControllerCreationParams(
            allowsInlineMediaPlayback: true,
            mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
          )
        : const PlatformWebViewControllerCreationParams();

    final controller = WebViewController.fromPlatformCreationParams(
      params,
      // The page (and the iSelfie iframe inside it) asks for the camera; the app already holds
      // the permission (CameraPermission), so the page gets it.
      onPermissionRequest: (request) => request.grant(),
    );
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF050110))
      ..addJavaScriptChannel(WebTestPage._channel, onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _start(),
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? false) {
              _end(WebTestFailed(code: 'WEB_PAGE_ERROR', message: error.description));
            }
          },
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      if (kDebugMode) AndroidWebViewController.enableDebugging(true); // chrome://inspect
    }
    if (platform is WebKitWebViewController && kDebugMode) {
      platform.setInspectable(true); // Safari → Develop
    }
    if (kDebugMode) {
      // The page's console (and the Web SDK's logs) in the `flutter run` terminal.
      controller.setOnConsoleMessage(
        (message) => debugPrint('[web console ${message.level.name}] ${message.message}'),
      );
    }
    return controller;
  }

  Future<void> _load() async {
    final html = await rootBundle.loadString(WebTestPage._asset);
    await _controller.loadHtmlString(html, baseUrl: widget.origin);
  }

  /// Called once the page has loaded: hands it the configuration.
  Future<void> _start() async {
    if (_hasStarted) return;
    _hasStarted = true;
    if (mounted) setState(() => _isLoading = false);
    if (kDebugMode) {
      final options = widget.config['options'];
      debugPrint('[web] origin ${widget.origin}, environment ${widget.config['environment']}');
      debugPrint('[web] options ${jsonEncode(options)}');
    }
    await _controller.runJavaScript('window.startIselfieTest(${jsonEncode(widget.config)});');
  }

  void _onMessage(JavaScriptMessage message) {
    if (kDebugMode) debugPrint('[web] message from the page: ${message.message}');
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is Map<String, dynamic>) _end(WebTestOutcome.fromMessage(decoded));
    } on FormatException {
      _end(
        const WebTestFailed(code: 'WEB_BAD_MESSAGE', message: 'Unreadable message from the page'),
      );
    }
  }

  void _end(WebTestOutcome outcome) {
    if (_hasEnded || !mounted) return;
    _hasEnded = true;
    Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050110),
      appBar: AppBar(
        title: const Text('Web SDK'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => _end(const WebTestCancelled()),
        ),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading) const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
