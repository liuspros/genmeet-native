import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// Picture in picture on Android: the class keeps floating over other apps and the home screen when the person leaves GenMeet.
class Pip {
  static const _ch = MethodChannel('genmeet/pip');
  static final ValueNotifier<bool> inPip = ValueNotifier(false);
  static bool _wired = false;

  static void _wire() {
    if (_wired) return;
    _wired = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'pipChanged') inPip.value = call.arguments == true;
    });
  }

  // While the class screen is open, leaving the app floats the class automatically.
  static Future<void> setReady(bool ready) async {
    _wire();
    try { await _ch.invokeMethod('setReady', ready); } catch (_) {}
  }

  static Future<bool> enter() async {
    _wire();
    try { return (await _ch.invokeMethod('enter')) == true; } catch (_) { return false; }
  }
}
