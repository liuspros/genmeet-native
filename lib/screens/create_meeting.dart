import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';
import '../api.dart';
import '../logos.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

const _scopes = ['email', 'https://www.googleapis.com/auth/meetings.space.created'];

// Uses the Google account already signed in on the phone, so lecturers are not asked to sign in again.
Future<String?> _meetToken() async {
  final g = GoogleSignIn(scopes: _scopes);
  final acc = await g.signInSilently() ?? await g.signIn();
  if (acc == null) return null;
  await g.requestScopes(_scopes);
  return (await acc.authentication).accessToken;
}

class CreateMeetingScreen extends StatefulWidget {
  const CreateMeetingScreen({super.key});
  @override
  State<CreateMeetingScreen> createState() => _CreateState();
}

class _CreateState extends State<CreateMeetingScreen> {
  final title = TextEditingController();
  String? course;
  DateTime? start;
  String mins = '60', access = 'OPEN', err = '';
  bool busy = false;

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
    if (t == null) return;
    setState(() => start = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _create() async {
    setState(() { busy = true; err = ''; });
    try {
      final token = await _meetToken();
      if (token == null) throw Exception('Google sign-in was cancelled.');
      await api('POST', '/api/meetings', body: {'course': course, 'title': title.text, 'start': start!.millisecondsSinceEpoch, 'minutes': int.parse(mins), 'access': access, 'googleToken': token});
      if (mounted) Navigator.pop(context);
    } catch (e) { err = friendly(e); }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final courses = AppScope.of(context).profile!.courses;
    course ??= courses.isNotEmpty ? courses.first : null;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => Navigator.pop(context), child: const Text('← Back', style: TextStyle(color: Color(0xFF5B5B63)))),
          gap(8), const HeroTitle('Create meeting'), gap(8),
          const Text('The Meet link is created on your linked Google account.', style: TextStyle(color: Color(0xFF5B5B63))),
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Dropdown(label: 'Course', value: course, items: {for (final c in courses) c: c}, onChanged: (v) => setState(() => course = v)),
            gap(14),
            Field(label: 'Title', controller: title, hint: 'Week 6 · Meiosis', onChanged: (_) => setState(() {})),
            gap(14),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(left: 16, bottom: 6), child: Text('Start', style: TextStyle(fontSize: 12, color: C.mute))),
              SizedBox(height: 56, child: OutlinedButton(onPressed: _pick, style: OutlinedButton.styleFrom(backgroundColor: C.card, shape: const StadiumBorder(), side: const BorderSide(color: C.line), alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 22)), child: Text(start == null ? 'Pick date and time' : DateFormat('EEE, MMM d · h:mm a').format(start!), style: TextStyle(color: start == null ? const Color(0xFF8A8A93) : Colors.white, fontSize: 16)))),
            ]),
            gap(14),
            Dropdown(label: 'Duration', value: mins, items: const {'30': '30 min', '45': '45 min', '60': '60 min', '90': '90 min', '120': '120 min'}, onChanged: (v) => setState(() => mins = v ?? '60')),
            gap(14),
            Dropdown(label: 'Who can join', value: access, items: const {'OPEN': 'Anyone with the link joins directly', 'TRUSTED': 'I admit students from a lobby'}, onChanged: (v) => setState(() => access = v ?? 'OPEN')),
            if (access == 'OPEN') ...[gap(10), const Text('Anyone who has the link can enter. Share it only inside your class.', style: TextStyle(color: C.mute, fontSize: 13))],
            if (err.isNotEmpty) ...[gap(12), Notice(err)],
            gap(18),
            PillButton(busy ? 'Creating…' : 'Create meeting', bg: C.blue, fg: Colors.white, leading: meetIcon(18), onPressed: busy || course == null || start == null || title.text.trim().isEmpty ? null : _create),
          ]),
        ),
      ]),
    );
  }
}
