import 'dart:io' show Platform;

import 'package:flutter/services.dart';

class AppExitService {
  static const MethodChannel _channel = MethodChannel('com.scrunchee/app_exit');

  /// Requests that the host platform closes or backgrounds the app.
  static Future<bool> requestExit() async {
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<bool>('requestExit') ?? true;
      } on MissingPluginException {
        await SystemNavigator.pop();
        return true;
      } on PlatformException {
        await SystemNavigator.pop();
        return true;
      }
    }

    await SystemNavigator.pop();
    return true;
  }
}
