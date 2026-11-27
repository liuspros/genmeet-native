import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../api.dart';
import '../config.dart';
import '../logos.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final id = TextEditingController();
  final pw = TextEditingController();
  bool signup = false, busy = false;
  String err = '';

  Future<void> _run(Future<void> Function() f) async {
    setState(() { busy = true; err = ''; });
    try { await f(); } catch (e) { if (mounted) setState(() => err = friendly(e)); }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _withId() => _run(() async {
        if (signup) await api('POST', '/api/signup', body: {'id': id.text, 'password': pw.text});
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: idEmail(id.text), password: pw.text);
      });

  Future<void> _withGoogle() => _run(() async {
        final g = GoogleSignIn(scopes: ['email']);
        await g.signOut();
        final acc = await g.signIn();
        if (acc == null) return;
        final a = await acc.authentication;
        final cred = GoogleAuthProvider.credential(accessToken: a.accessToken, idToken: a.idToken);
        final uc = await FirebaseAuth.instance.signInWithCredential(cred);
        final snap = await FirebaseFirestore.instance.doc('users/${uc.user!.uid}').get();
        if (!snap.exists) {
          try { await api('POST', '/api/link'); } catch (e) { await uc.user!.delete(); await g.signOut(); rethrow; }
        }
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListView(padding: EdgeInsets.zero, children: [
          HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            appMark(44),
            gap(16),
            HeroTitle(signup ? 'Create account' : 'Sign in'),
            gap(8),
            Text(signup ? 'Just your student ID and a password. You register courses and link Google inside the app.' : 'Use your ID and password. Lecturers and linked students can also use Google.', style: const TextStyle(color: Color(0xFF5B5B63), fontSize: 15, height: 1.4)),
          ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Field(label: signup ? 'Student ID' : 'ID', controller: id, hint: '2024/BIO/0142'),
              gap(14),
              Field(label: 'Password', controller: pw, obscure: true, hint: signup ? 'At least 6 characters' : null),
              if (err.isNotEmpty) ...[gap(12), Notice(err)],
              gap(16),
              PillButton(busy ? 'Working…' : (signup ? 'Create account' : 'Sign in'), onPressed: busy ? null : _withId),
              gap(14),
              const Center(child: Text('or', style: TextStyle(color: C.mute))),
              gap(14),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : _withGoogle,
                  icon: googleG(22),
                  label: const Text('Continue with Google', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink)),
                  style: OutlinedButton.styleFrom(backgroundColor: Colors.white, shape: const StadiumBorder(), side: const BorderSide(color: Color(0xFFDADCE0))),
                ),
              ),
              gap(10),
              TextButton(onPressed: () => setState(() { signup = !signup; err = ''; }), child: Text(signup ? 'Already have an account? Sign in' : 'New student? Create an account', style: const TextStyle(color: C.blueHi, fontWeight: FontWeight.w700))),
            ]),
          ),
        ]),
      );
}
