import 'package:flutter/material.dart';
import '../api.dart';
import '../google.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

const statusLabels = {'present': 'Present', 'late': 'Late', 'partial': 'Partial', 'absent': 'Absent'};

Color statusColor(String s) => switch (s) {
      'present' => C.blue,
      'late' => const Color(0xFFB45309),
      'partial' => const Color(0xFF475569),
      _ => C.red,
    };

// Who joined, pulled from Google Meet, with manual correction.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.meeting});
  final Meeting meeting;
  @override
  State<AttendanceScreen> createState() => _AttendanceState();
}

class _AttendanceState extends State<AttendanceScreen> {
  bool loading = true, syncing = false, synced = false;
  List<Map<String, dynamic>> rows = [], unmatched = [];
  String err = '', info = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await api('GET', '/api/attendance?meetingId=${widget.meeting.id}');
      rows = List<Map<String, dynamic>>.from(d['rows'] as List);
      synced = d['synced'] == true;
      final s = d['summary'] as Map<String, dynamic>?;
      unmatched = s == null ? [] : List<Map<String, dynamic>>.from((s['unmatched'] ?? []) as List);
      err = '';
    } catch (e) { err = friendly(e); }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _sync() async {
    setState(() { syncing = true; err = ''; info = ''; });
    try {
      final live = widget.meeting.mode == 'live';
      final t = live ? '' : await meetToken();
      if (t == null) throw Exception('Google sign-in was cancelled.');
      final d = await api('POST', '/api/attendance', body: {'meetingId': widget.meeting.id, if (!live) 'googleToken': t});
      info = live ? 'Updated from who joined the live class. ${d['unmatched']} unknown account(s).' : 'Pulled from ${d['conferences']} Meet session(s). ${d['unmatched']} guest(s) could not be matched.';
      await _load();
    } catch (e) { err = friendly(e); }
    if (mounted) setState(() => syncing = false);
  }

  Future<void> _edit(Map<String, dynamic> r) async {
    final auto = r['computedStatus'] as String?;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.card2,
      builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text('${(r['name'] as String?)?.isNotEmpty == true ? r['name'] : r['studentId']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
        for (final k in statusLabels.keys) ListTile(title: Text(statusLabels[k]!), trailing: r['status'] == k ? const Icon(Icons.check, color: C.blueHi) : null, onTap: () => Navigator.pop(c, k)),
        if (r['override'] == true) ListTile(title: Text('Back to automatic (${statusLabels[auto] ?? ''})'), onTap: () => Navigator.pop(c, 'auto')),
      ])),
    );
    if (choice == null) return;
    try {
      await api('PATCH', '/api/attendance', body: {'meetingId': widget.meeting.id, 'studentId': r['studentId'], 'status': choice});
      await _load();
    } catch (e) { setState(() => err = friendly(e)); }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meeting;
    int n(String k) => rows.where((r) => r['status'] == k).length;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => Navigator.pop(context), child: const Text('← Back', style: TextStyle(color: Color(0xFF5B5B63)))),
          gap(8),
          const Eyebrow('Attendance'),
          gap(6),
          HeroTitle(m.title),
          gap(6),
          Text(when(m.start, m.end, DateTime.now()), style: const TextStyle(color: Color(0xFF5B5B63))),
          if (synced) ...[
            gap(14),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final k in statusLabels.keys) Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: statusColor(k), borderRadius: BorderRadius.circular(999)), child: Text('${statusLabels[k]} ${n(k)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)))]),
          ],
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PillButton(syncing ? 'Pulling from Meet…' : (synced ? 'Pull again from Meet' : 'Pull attendance from Meet'), bg: C.blue, fg: Colors.white, onPressed: syncing ? null : _sync),
            if (info.isNotEmpty) ...[gap(10), Notice(info, ok: true)],
            if (err.isNotEmpty) ...[gap(10), Notice(err)],
            gap(14),
            if (loading) const Center(child: CircularProgressIndicator()),
            if (!loading && !synced) const Text('Nothing pulled yet. Tap the button after the class ends. Meet can take a few minutes to publish who joined.', style: TextStyle(color: C.mute)),
            for (final r in rows) ...[
              DarkCard(
                onTap: () => _edit(r),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((r['name'] as String?)?.isNotEmpty == true ? r['name'] as String : '${r['studentId']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text('${r['studentId']} · ${r['minutes'] ?? 0} min${r['firstJoin'] != null ? ' · joined ${hm(DateTime.fromMillisecondsSinceEpoch((r['firstJoin'] as num).toInt()))}' : ''}${r['override'] == true ? ' · edited' : ''}', style: const TextStyle(color: C.mute, fontSize: 12)),
                  ])),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: statusColor('${r['status']}'), borderRadius: BorderRadius.circular(999)), child: Text(statusLabels['${r['status']}'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                ]),
              ),
              gap(10),
            ],
            if (unmatched.isNotEmpty) ...[
              gap(10),
              const Text('In the meeting but not matched to a student', style: TextStyle(fontWeight: FontWeight.w700)),
              gap(8),
              for (final u in unmatched) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('${u['name']} · ${u['minutes']} min', style: const TextStyle(color: C.mute))),
              const Text('Tap a student above to correct their status by hand.', style: TextStyle(color: C.mute, fontSize: 12)),
            ],
          ]),
        ),
      ]),
    );
  }
}
