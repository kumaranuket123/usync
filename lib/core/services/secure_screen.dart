import 'package:flutter/services.dart';

/// Blocks screenshots, screen recording and the app-switcher preview while the private chat is
/// open (Android `FLAG_SECURE`, see MainActivity). iOS cannot block them, so this does nothing there.
abstract final class SecureScreen {
  static const _channel = MethodChannel('usync/secure_screen');

  /// Screens that asked for the block: it lifts only when the last one has let go (the chat stays blocked
  /// after the media screen on top of it closes).
  static int _holders = 0;

  static Future<void> set(bool on) async {
    _holders = on ? _holders + 1 : (_holders > 0 ? _holders - 1 : 0);
    try {
      await _channel.invokeMethod<void>('set', _holders > 0);
    } on MissingPluginException {
      // Not Android (or a test): nothing to block.
    } on PlatformException {
      // Best effort.
    }
  }
}
