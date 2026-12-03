import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'firebase_options.dart';
import 'screens/class_alert.dart';

final navKey = GlobalKey<NavigatorState>();
final _notif = FlutterLocalNotificationsPlugin();
const _channel = AndroidNotificationChannel('class_alerts', 'Class alerts', description: 'Class starting and schedule alerts', importance: Importance.max);
// A separate channel for the ringing call-style alert. (Android never lets an app change an existing channel, so this is new.)
const _callChannel = AndroidNotificationChannel(
  'class_calls', 'Class calls',
  description: 'Rings like a phone call when a class starts',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
  audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
);
const _callId = 7001;

Future<void> _initLocal() async {
  await _notif.initialize(
    const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    onDidReceiveNotificationResponse: (r) => _open(r.payload, auto: false),
  );
  final android = _notif.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_channel);
  await android?.createNotificationChannel(_callChannel);
}

// Stops the ringing and removes the call notification (used when the person joins or declines).
Future<void> cancelClassAlert() async {
  try { await _notif.cancel(_callId); } catch (_) {}
}

// Opens the full-screen "class starting" screen for a class-start alert.
void _open(String? payload, {required bool auto}) {
  if (payload == null || payload.isEmpty) return;
  final d = jsonDecode(payload) as Map<String, dynamic>;
  if (d['kind'] != 'class-start') return;
  navKey.currentState?.push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ClassAlertScreen(title: '${d['title'] ?? ''}', course: '${d['course'] ?? ''}', link: '${d['link'] ?? ''}', meetingId: '${d['meetingId'] ?? ''}', mode: '${d['mode'] ?? 'meet'}', autoJoin: auto),
  ));
}

bool _launchConsumed = false;

// If the app was opened by a class-start alert, returns its details so the call screen can be the very first screen.
Future<Map<String, dynamic>?> consumeLaunchAlert() async {
  await _initLocal();
  final launch = await _notif.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp ?? false) {
    final p = launch!.notificationResponse?.payload;
    if (p != null && p.isNotEmpty) {
      final d = jsonDecode(p) as Map<String, dynamic>;
      if (d['kind'] == 'class-start') { _launchConsumed = true; return d; }
    }
  }
  return null;
}

// Class-start alerts ask Android to show a full-screen call-style screen over the lock screen. Everything else is a normal notification.
Future<void> _show(Map<String, dynamic> data) async {
  final start = data['kind'] == 'class-start';
  final payload = jsonEncode({'kind': data['kind'], 'title': data['body'], 'course': data['course'], 'link': data['link'], 'meetingId': data['meetingId'], 'mode': data['mode']});
  if (start) {
    await _notif.show(
      _callId,
      '${data['title'] ?? 'GenMeet'}',
      '${data['body'] ?? ''}',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _callChannel.id, _callChannel.name,
          channelDescription: _callChannel.description,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          fullScreenIntent: true,
          visibility: NotificationVisibility.public,
          ongoing: true,
          autoCancel: false,
          timeoutAfter: 60000,
          audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
          additionalFlags: Int32List.fromList(<int>[4]), // FLAG_INSISTENT: keep ringing until answered
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: payload,
    );
    return;
  }
  await _notif.show(
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    '${data['title'] ?? 'GenMeet'}',
    '${data['body'] ?? ''}',
    NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id, _channel.name,
        channelDescription: _channel.description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.message,
        visibility: NotificationVisibility.public,
        icon: '@mipmap/ic_launcher',
      ),
    ),
    payload: payload,
  );
}

// Runs when a push arrives while the app is closed or in the background.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage m) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await _initLocal();
  // Only show the call screen. The class opens when the person taps Join (after the phone PIN if locked).
  await _show(m.data);
}

class Push {
  static bool _started = false;

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    await _initLocal();
    final android = _notif.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    // Android 14+ can switch off full-screen alerts. This does nothing if allowed, otherwise opens the settings page.
    try { await android?.requestFullScreenIntentPermission(); } catch (_) {}
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    await _register(await fm.getToken());
    fm.onTokenRefresh.listen(_register);
    final prefs = await SharedPreferences.getInstance();
    FirebaseMessaging.onMessage.listen((m) {
      if (m.data['kind'] == 'class-start') {
        _open(jsonEncode({'kind': 'class-start', 'title': m.data['body'], 'course': m.data['course'], 'link': m.data['link'], 'meetingId': m.data['meetingId'], 'mode': m.data['mode']}), auto: prefs.getBool('autoOpenMeet') ?? true);
      } else {
        _show(m.data);
      }
    });
    final launch = await _notif.getNotificationAppLaunchDetails();
    if (!_launchConsumed && (launch?.didNotificationLaunchApp ?? false)) _open(launch!.notificationResponse?.payload, auto: false);
  }

  static Future<void> _register(String? token) async {
    if (token == null) return;
    try { await api('POST', '/api/push/register', body: {'token': token}); } catch (_) {}
  }

  // Called on sign-out so this phone stops getting the previous user's alerts.
  static Future<void> unregister() async {
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null) await api('POST', '/api/push/unregister', body: {'token': t});
    } catch (_) {}
  }
}
