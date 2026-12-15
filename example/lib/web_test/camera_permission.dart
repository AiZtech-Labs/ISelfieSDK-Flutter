import 'dart:io' show Platform;

import 'package:permission_handler/permission_handler.dart';

/// The camera permission the Web SDK's page needs before it can open the camera.
///
/// Android: a WebView can only grant the camera to a page when the app itself holds the CAMERA
/// runtime permission, so it is asked for here. iOS asks on its own (NSCameraUsageDescription)
/// the first time the page opens the camera.
abstract final class CameraPermission {
  /// Whether the page may use the camera.
  static Future<bool> ensureForWebView() async {
    if (!Platform.isAndroid) return true;
    final status = await Permission.camera.request();
    return status.isGranted;
  }
}
