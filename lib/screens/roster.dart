import 'package:flutter/material.dart';
import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

// Lecturers add the matric numbers of the students allowed to register for a course.
class RosterScreen extends StatefulWidget {
  const RosterScreen({super.key});
  @override
  State<RosterScreen> createState() => _RosterState();
}

class _RosterState extends State<RosterScreen> {
  final text = TextEditingController();
  String? course;
  List<Map<String, dynamic>> rows = [];
  String msg = '';
  bool busy = false;

  Future<void> _load() async {
    if (course == null) return;
    try { final d = await api('GET', '/api/roster?course=${Uri.encodeQueryComponent(course!)}'); setState(() => rows = List<Map<String, dynamic>>.from(d['students'] as List)); }
    catch (e) { setState(() => msg = friendly(e)); }
  }

  List<Map<String, String>> _parse(String t) => [
        for (final line in t.split(RegExp(r'\r?\n')))
          if (line.trim().isNotEmpty && !RegExp(r'^(student\s*)?id\b', caseSensitive: false).hasMatch(line.trim()))
            () { final c = line.split(RegExp(r'[,\t]')).map((x) => x.trim()).toList(); return {'id': c[0], 'name': c.length > 1 ? c[1] : ''}; }()
      ];

  Future<void> _add() async {
    final list = _parse(text.text);
    if (list.isEmpty) { setState(() => msg = 'Nothing to add. Write one student per line: ID, Name.'); return; }
    setState(() { busy = true; msg = ''; });
    try { final d = await api('POST', '/api/roster', body: {'course': course, 'students': list}); msg = '${d['added']} added.'; text.clear(); await _load(); } catch (e) { msg = friendly(e); }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _act(Map<String, dynamic> r, bool remove) async {
    try { await api('PATCH', '/api/roster', body: {'course': course, 'id': r['id'], 'remove': remove}); await _load(); } catch (e) { setState(() => msg = friendly(e)); }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final courses = s.profile!.courses;
    if (course == null && courses.isNotEmpty) { course = courses.first; WidgetsBinding.instance.addPostFrameCallback((_) => _load()); }
    final reg = rows.where((r) => r['linked'] == true).length;
    return ListView(padding: EdgeInsets.zero, children: [
      HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('Class admin'), gap(8), const HeroTitle('Roster'), gap(8),
        Text('${rows.length} IDs · $reg registered · ${rows.length - reg} not yet', style: const TextStyle(color: Color(0xFF5B5B63))),
      ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 130),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (courses.isEmpty) const Text('Create a course first (Me, then My courses).', style: TextStyle(color: C.mute)) else ...[
            Dropdown(label: 'Course', value: course, items: {for (final c in courses) c: c}, onChanged: (v) { setState(() { course = v; rows = []; }); _load(); }),
            gap(14),
            Field(label: 'Add students (one per line: ID, Name)', controller: text, maxLines: 5, hint: '2024/BIO/0142, Amaka Obi'),
            gap(14),
            PillButton('Add to roster', onPressed: busy ? null : _add),
            if (msg.isNotEmpty) ...[gap(12), Text(msg, style: const TextStyle(color: C.mute))],
            gap(14),
            for (final r in rows) ...[
              DarkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${(r['name'] as String).isEmpty ? r['id'] : r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${r['id']}${(r['email'] as String).isNotEmpty ? ' · ${r['email']}' : ''}', style: const TextStyle(color: C.mute, fontSize: 12)),
                const SizedBox(height: 10),
                Row(children: [
                Expanded(child: Text(r['linked'] == true ? 'Registered' : 'Not yet', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: r['linked'] == true ? C.blueHi : C.mute))),
                const SizedBox(width: 8),
                if (r['linked'] == true) ...[SmallPill('Reset', bg: C.blue, onTap: () => _act(r, false)), const SizedBox(width: 6)],
                SmallPill('Remove', onTap: () => _act(r, true)),
                ]),
              ])),
              gap(10),
            ],
            if (rows.isEmpty) const Text('No students yet. Paste a list above.', style: TextStyle(color: C.mute)),
          ],
        ]),
      ),
    ]);
  }
}
