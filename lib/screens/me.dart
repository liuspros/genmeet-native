import 'dart:io' show Platform;
import 'package:android_intent_plus/android_intent.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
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
  String err = '';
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
            PillButton('Allow full-screen class alerts', bg: C.card2, fg: Colors.white, height: 52, onPressed: () => const AndroidIntent(action: 'android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT', data: 'package:$androidPackage').launch()),
            gap(6),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Needed on Android 14 and later so the class-starting screen can appear over the lock screen.', style: TextStyle(color: C.mute, fontSize: 12))),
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
