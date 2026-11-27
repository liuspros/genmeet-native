import 'package:flutter/material.dart';
import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

// Students register from a dropdown of every course on the platform. Lecturers create courses.
class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});
  @override
  State<CoursesScreen> createState() => _CoursesState();
}

class _CoursesState extends State<CoursesScreen> {
  final code = TextEditingController();
  final title = TextEditingController();
  Map<String, String> all = {};
  String? sel;
  String msg = '', loadErr = '';
  bool ok = false, busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // The list comes from the server, so it works even if Firestore rules are out of date.
  Future<void> _load() async {
    try {
      final d = await api('GET', '/api/courses');
      final list = List<Map<String, dynamic>>.from(d['courses'] as List);
      if (mounted) setState(() { all = {for (final c in list) c['id'] as String: '${c['id']} · ${c['name']}'}; loadErr = ''; });
    } catch (e) { if (mounted) setState(() => loadErr = friendly(e)); }
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    setState(() { busy = true; msg = ''; });
    try { await f(); ok = true; msg = done; sel = null; code.clear(); title.clear(); await _load(); } catch (e) { ok = false; msg = friendly(e); }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = s.profile!;
    final available = Map<String, String>.fromEntries(all.entries.where((e) => !p.courses.contains(e.key)).toList()..sort((a, b) => a.key.compareTo(b.key)));
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => Navigator.pop(context), child: const Text('← Back', style: TextStyle(color: Color(0xFF5B5B63)))),
          gap(8),
          Eyebrow(p.lecturer ? 'Your courses' : 'Registration'),
          gap(6),
          HeroTitle(p.lecturer ? 'Create a course' : 'Register a course'),
          gap(8),
          Text(p.lecturer ? 'Pick a short code. Add your students’ IDs on the Roster tab.' : 'You can register once your lecturer has added your matric number.', style: const TextStyle(color: Color(0xFF5B5B63))),
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (loadErr.isNotEmpty) ...[Notice(loadErr), gap(12)],
            if (p.lecturer) ...[
              Field(label: 'Course code', controller: code, hint: 'CSC201', onChanged: (_) => setState(() {})),
              gap(14),
              Field(label: 'Title', controller: title, hint: 'Intro to Databases'),
            ] else ...[
              Dropdown(label: 'Course', value: sel, items: available, onChanged: (v) => setState(() => sel = v)),
              if (all.isEmpty && loadErr.isEmpty) ...[gap(8), const Text('No courses exist yet. A lecturer must create one first.', style: TextStyle(color: C.mute, fontSize: 13))],
            ],
            if (msg.isNotEmpty) ...[gap(12), Notice(msg, ok: ok)],
            gap(16),
            PillButton(p.lecturer ? 'Create course' : 'Register course', bg: C.blue, fg: Colors.white,
                onPressed: busy || (p.lecturer ? code.text.trim().isEmpty : sel == null)
                    ? null
                    : () => p.lecturer
                        ? _run(() => api('POST', '/api/courses', body: {'code': code.text, 'title': title.text}), 'Course created.')
                        : _run(() => api('POST', '/api/enroll', body: {'code': sel}), 'Registered.')),
            gap(22),
            const Text('My courses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            gap(10),
            if (p.courses.isEmpty) const Text('None yet.', style: TextStyle(color: C.mute)),
            for (final c in p.courses) ...[
              DarkCard(child: Row(children: [Text(c, style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(width: 10), Expanded(child: Text(s.titles[c] != null && s.titles[c] != c ? s.titles[c]! : '', style: const TextStyle(color: C.mute), overflow: TextOverflow.ellipsis))])),
              gap(10),
            ],
          ]),
        ),
      ]),
    );
  }
}
