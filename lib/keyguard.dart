import 'dart:io' show Platform;
import 'package:flutter/services.dart';

// Talks to MainActivity.kt. When the phone is locked, dismiss() shows Android's PIN / pattern / fingerprint prompt.
class Keyguard {
  static const _c = MethodChannel('genmeet/keyguard');

  static Future<bool> isLocked() async {
    if (!Platform.isAndroid) return false;
    try { return (await _c.invokeMethod<bool>('isLocked')) ?? false; } catch (_) { return false; }
  }

  // true when the phone is (now) unlocked, false when the person cancelled the PIN prompt.
  static Future<bool> dismiss() async {
    if (!Platform.isAndroid) return true;
    try { return (await _c.invokeMethod<bool>('dismiss')) ?? true; } catch (_) { return true; }
  }
}
