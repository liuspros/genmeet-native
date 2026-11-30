import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'firebase_options.dart';
import 'screens/class_alert.dart';

final navKey = GlobalKey<NavigatorState>();
final _notif = FlutterLocalNotificationsPlugin();
const _channel = AndroidNotificationChannel('class_alerts', 'Class alerts', description: 'Class starting and schedule alerts', importance: Importance.max);

Future<void> _initLocal() async {
  await _notif.initialize(
    const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    onDidReceiveNotificationResponse: (r) => _open(r.payload, auto: false),
  );
  await _notif.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(_channel);
}

// Opens the full-screen "class starting" screen for a class-start alert.
void _open(String? payload, {required bool auto}) {
  if (payload == null || payload.isEmpty) return;
  final d = jsonDecode(payload) as Map<String, dynamic>;
  if (d['kind'] != 'class-start') return;
  navKey.currentState?.push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ClassAlertScreen(title: '${d['title'] ?? ''}', course: '${d['course'] ?? ''}', link: '${d['link'] ?? ''}', autoJoin: auto),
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

// Class-start alerts ask Android to show a full-screen call-style screen. Everything else is a normal notification.
Future<void> _show(Map<String, dynamic> data) async {
  final start = data['kind'] == 'class-start';
  await _notif.show(
    start ? 7001 : DateTime.now().millisecondsSinceEpoch ~/ 1000,
    '${data['title'] ?? 'GenMeet'}',
    '${data['body'] ?? ''}',
    NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id, _channel.name,
        channelDescription: _channel.description,
        importance: Importance.max,
        priority: Priority.max,
        category: start ? AndroidNotificationCategory.call : AndroidNotificationCategory.message,
        fullScreenIntent: start,
        visibility: NotificationVisibility.public,
        icon: '@mipmap/ic_launcher',
      ),
    ),
    payload: jsonEncode({'kind': data['kind'], 'title': data['body'], 'course': data['course'], 'link': data['link']}),
  );
}

// Tries to open the Meet link straight away, even from the background. Android only allows this when the user has
// granted "Display over other apps". If it is blocked, the full-screen alert is still shown.
Future<void> _autoOpen(String link) async {
  if (link.isEmpty) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!(prefs.getBool('autoOpenMeet') ?? true)) return;
    await AndroidIntent(action: 'action_view', data: link, flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK]).launch();
  } catch (_) {}
}

// Runs when a push arrives while the app is closed or in the background.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage m) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await _initLocal();
  await _show(m.data);
  if (m.data['kind'] == 'class-start') await _autoOpen('${m.data['link'] ?? ''}');
}

class Push {
  static bool _started = false;

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    await _initLocal();
    await _notif.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    await _register(await fm.getToken());
    fm.onTokenRefresh.listen(_register);
    final prefs = await SharedPreferences.getInstance();
    FirebaseMessaging.onMessage.listen((m) {
      if (m.data['kind'] == 'class-start') {
        _open(jsonEncode({'kind': 'class-start', 'title': m.data['body'], 'course': m.data['course'], 'link': m.data['link']}), auto: prefs.getBool('autoOpenMeet') ?? true);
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
