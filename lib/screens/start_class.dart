import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'live_class.dart';

// One screen, one tap: pick the course, tap Start class now. Every student's phone rings and joins directly.
class StartClassScreen extends StatefulWidget {
  const StartClassScreen({super.key});
  @override
  State<StartClassScreen> createState() => _StartState();
}

class _StartState extends State<StartClassScreen> {
  final title = TextEditingController();
  String? course;
  bool busy = false;
  String err = '';

  Future<void> _start() async {
    setState(() { busy = true; err = ''; });
    try {
      final t = title.text.trim().isEmpty ? '$course · ${DateFormat('MMM d').format(DateTime.now())}' : title.text.trim();
      final d = await api('POST', '/api/live/start', body: {'course': course, 'title': t});
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LiveClassScreen(meetingId: '${d['meetingId']}', title: t, host: true)));
      return;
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
          gap(8), const HeroTitle('Start class now'), gap(8),
          const Text('Students\' phones ring and they join straight into your class.', style: TextStyle(color: Color(0xFF5B5B63))),
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Dropdown(label: 'Course', value: course, items: {for (final c in courses) c: c}, onChanged: (v) => setState(() => course = v)),
            gap(14),
            Field(label: 'Title (optional)', controller: title, hint: 'Week 6 · Meiosis', onChanged: (_) {}),
            gap(10),
            const Text('Turn your phone sideways and prop it up. Only your camera and mic go out. Students can only watch and listen.', style: TextStyle(color: C.mute, fontSize: 13)),
            if (err.isNotEmpty) ...[gap(12), Notice(err)],
            gap(18),
            PillButton(busy ? 'Starting…' : 'Start class now', bg: C.blue, fg: Colors.white, leading: const Icon(Icons.videocam_rounded, size: 20), onPressed: busy || course == null ? null : _start),
          ]),
        ),
      ]),
    );
  }
}
