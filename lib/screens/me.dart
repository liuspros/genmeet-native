import 'dart:io' show Platform;
import 'package:android_intent_plus/android_intent.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api.dart';
import '../config.dart';
import '../logos.dart';
import '../push.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'courses.dart';

class MeScreen extends StatefulWidget {
  const MeScreen({super.key});
  @override
  State<MeScreen> createState() => _MeState();
}

class _MeState extends State<MeScreen> {
  String err = '', alertMsg = '';
  bool busy = false;

  Future<void> _link(AppState s) async {
    setState(() { busy = true; err = ''; });
    try {
      final acc = await GoogleSignIn(scopes: ['email']).signIn();
      if (acc != null) {
        final a = await acc.authentication;
        await s.user!.linkWithCredential(GoogleAuthProvider.credential(accessToken: a.accessToken, idToken: a.idToken));
        await api('POST', '/api/link');
      }
    } catch (e) { err = friendly(e); }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _test({bool now = false}) async {
    setState(() => alertMsg = 'Sending…');
    try {
      final d = await api('POST', '/api/push/test', body: {'now': now});
      if (d['scheduled'] == true) {
        alertMsg = 'Queued. Lock your phone now. It arrives within about a minute. If nothing comes, the minute-by-minute scheduler is not running yet.';
      } else {
        alertMsg = (d['devices'] ?? 0) == 0 ? 'No device is registered. Open the app once while signed in, allow notifications, then try again.' : 'Sent to ${d['devices']} device(s).';
      }
    } catch (e) { alertMsg = friendly(e); }
    if (mounted) setState(() {});
  }

  Widget _setting(String label, String action, {String? data, Map<String, dynamic>? args}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: PillButton(label, bg: C.card2, fg: Colors.white, height: 48, onPressed: () => AndroidIntent(action: action, data: data, arguments: args).launch()),
      );

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = s.profile!;
    final initials = p.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
    final rows = <(String, String)>[
      ('Role', p.lecturer ? 'Lecturer' : 'Student'),
      if (p.studentId != null) ('Student ID', p.studentId!),
      ('Linked Gmail', p.googleEmail ?? 'Not linked'),
      ('Courses', '${p.courses.length}'),
    ];
    return ListView(padding: EdgeInsets.zero, children: [
      HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 64, height: 64, alignment: Alignment.center, decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle), child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700))),
        gap(14),
        HeroTitle(p.name),
        gap(4),
        Text(p.lecturer ? 'Lecturer' : 'Student', style: const TextStyle(color: Color(0xFF5B5B63))),
      ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 130),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DarkCard(child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: C.line),
              Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(rows[i].$1, style: const TextStyle(color: C.mute)), Flexible(child: Text(rows[i].$2, textAlign: TextAlign.right))])),
            ],
          ])),
          gap(14),
          if (!s.hasGoogle) ...[
            DarkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Link your Google account', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              gap(6),
              const Text('Link your Gmail to your ID so you can also sign in with Google.', style: TextStyle(color: C.mute)),
              if (err.isNotEmpty) ...[gap(10), Notice(err)],
              gap(14),
              SizedBox(height: 52, child: OutlinedButton.icon(onPressed: busy ? null : () => _link(s), icon: googleG(20), label: const Text('Link Google account', style: TextStyle(color: C.ink, fontWeight: FontWeight.w700)), style: OutlinedButton.styleFrom(backgroundColor: Colors.white, shape: const StadiumBorder()))),
            ])),
            gap(14),
          ],
          PillButton(p.lecturer ? 'My courses' : 'Register or view courses', bg: C.card2, fg: Colors.white, height: 52, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoursesScreen()))),
          if (Platform.isAndroid) ...[
            gap(12),
            DarkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Class alerts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              gap(6),
              const Text('Set these once so the class call rings and shows full screen, even on the lock screen. Answering asks for your phone PIN, then opens Meet.', style: TextStyle(color: C.mute)),
              gap(6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-join when the app is open'),
                value: s.prefs.getBool('autoOpenMeet') ?? true,
                onChanged: (v) async { await s.prefs.setBool('autoOpenMeet', v); setState(() {}); },
              ),
              _setting('Notification settings', 'android.settings.APP_NOTIFICATION_SETTINGS', args: {'android.provider.extra.APP_PACKAGE': androidPackage}),
              _setting('Allow full-screen alerts', 'android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT', data: 'package:$androidPackage'),
              _setting('Display over other apps', 'android.settings.action.MANAGE_OVERLAY_PERMISSION', data: 'package:$androidPackage'),
              _setting('Ignore battery limits', 'android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS', data: 'package:$androidPackage'),
              gap(12),
              PillButton('Test alert in about a minute', bg: C.blue, fg: Colors.white, height: 48, onPressed: () => _test()),
              gap(8),
              PillButton('Test alert right now', bg: C.card2, fg: Colors.white, height: 48, onPressed: () => _test(now: true)),
              if (alertMsg.isNotEmpty) ...[gap(8), Text(alertMsg, style: const TextStyle(color: C.mute, fontSize: 13))],
            ])),
          ],
          gap(12),
          PillButton('Sign out', bg: C.blue, fg: Colors.white, onPressed: () async {
            await Push.unregister();
            await GoogleSignIn().signOut();
            await FirebaseAuth.instance.signOut();
          }),
        ]),
      ),
    ]);
  }
}
