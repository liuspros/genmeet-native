import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api.dart';
import '../logos.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';
import 'attendance.dart';
import 'courses.dart';
import 'live_class.dart';
import 'start_class.dart';
import 'camera_mode.dart';
import 'recordings.dart';

const _tabs = ['Live', 'Upcoming', 'Ended', 'Cancelled'];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  String? tab;
  DateTime now = DateTime.now();
  Timer? _t;
  String err = '';

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() => now = DateTime.now()); });
  }

  @override
  void dispose() { _t?.cancel(); super.dispose(); }

  Future<void> _cancel(Meeting m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.card2,
        title: Text('Cancel “${m.title}”?'),
        content: const Text('Everyone in the course will be told.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel class')),
        ],
      ),
    );
    if (ok != true) return;
    try { await api('PATCH', '/api/meetings', body: {'id': m.id}); } catch (e) { setState(() => err = friendly(e)); }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = s.profile!;
    if (s.freshClasses) WidgetsBinding.instance.addPostFrameCallback((_) => s.markClassesSeen());

    final ok = s.meetings.where((m) => !m.cancelled).toList();
    final live = ok.where((m) => !m.start.isAfter(now) && now.isBefore(m.end)).toList();
    final up = ok.where((m) => m.start.isAfter(now)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final ended = ok.where((m) => !m.end.isAfter(now)).toList()..sort((a, b) => b.start.compareTo(a.start));
    final cancelled = s.meetings.where((m) => m.cancelled).toList()..sort((a, b) => b.start.compareTo(a.start));
    final active = tab ?? (live.isNotEmpty ? 'Live' : 'Upcoming');
    final list = {'Live': live, 'Upcoming': up, 'Ended': ended, 'Cancelled': cancelled}[active]!;
    final next = live.isNotEmpty ? live.first : (up.isNotEmpty ? up.first : null);

    return ListView(padding: EdgeInsets.zero, children: [
      HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('Next class'),
        gap(8),
        HeroTitle(next?.title ?? 'Nothing scheduled'),
        gap(18),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(next != null ? (next.lecturerName ?? next.classCode) : (p.courses.isEmpty ? 'Register your courses to begin.' : 'You are all caught up.'), style: const TextStyle(color: Color(0xFF5B5B63), fontSize: 15))),
          if (next != null) Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(live.contains(next) ? 'Live' : countdown(next.start.difference(now)), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: C.ink, height: 1, letterSpacing: -1)))),
        ]),
      ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 130),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (p.lecturer) ...[
            PillButton('Start class now', bg: C.blue, fg: Colors.white, leading: const Icon(Icons.videocam_rounded, size: 20), onPressed: p.courses.isEmpty ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StartClassScreen()))),
            gap(10),
            PillButton('Use phone as camera', bg: C.card2, fg: Colors.white, leading: const Icon(Icons.phone_android_rounded, size: 20), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CameraModeScreen()))),
            gap(14),
          ],
          if (p.courses.isEmpty) ...[
            DarkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Register your courses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              gap(6),
              Text(p.lecturer ? 'Create a course to start scheduling classes.' : 'Choose the courses you take. Your lecturer must have added your matric number.', style: const TextStyle(color: C.mute)),
              gap(14),
              PillButton(p.lecturer ? 'Create a course' : 'Register courses', bg: C.blue, fg: Colors.white, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoursesScreen()))),
            ])),
            gap(14),
          ],
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final t in _tabs) Padding(padding: const EdgeInsets.only(right: 8), child: SmallPill(t, bg: active == t ? Colors.white : C.card2, fg: active == t ? C.ink : const Color(0xFFC9C9D0), onTap: () => setState(() => tab = t))),
          ])),
          gap(14),
          if (s.error != null) ...[Notice(s.error!), gap(10)],
          if (err.isNotEmpty) ...[Notice(err), gap(10)],
          if (p.courses.isNotEmpty && list.isEmpty) Text(active == 'Live' ? 'No class is live right now.' : 'No ${active.toLowerCase()} classes.', style: const TextStyle(color: C.mute)),
          for (final m in list) ...[_card(m, p.lecturer, active, live.contains(m), s), gap(12)],
        ]),
      ),
    ]);
  }

  Widget _act(String label, VoidCallback onTap, {Color bg = C.blue}) => Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(customBorder: const StadiumBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)))),
      );

  // After a class: lecturers get Attendance and Recording, students see their status and any shared recording.
  Widget _endedActions(Meeting m, bool lecturer, AppState s) {
    final status = s.myAttendance[m.id] ?? '';
    final hasRec = m.sharedRecordings.isNotEmpty || m.sharedTranscripts.isNotEmpty;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (lecturer) ...[
        _act('Attendance', () => Navigator.push(context, MaterialPageRoute(builder: (_) => AttendanceScreen(meeting: m)))),
        const SizedBox(width: 8),
        _act('Recording', () => Navigator.push(context, MaterialPageRoute(builder: (_) => RecordingScreen(meeting: m))), bg: C.card2),
      ] else ...[
        if (status.isNotEmpty) Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: statusColor(status), borderRadius: BorderRadius.circular(999)), child: Text(statusLabels[status] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
        if (status.isNotEmpty && hasRec) const SizedBox(width: 8),
        if (hasRec) _act('Recording', () => openArtifacts(context, m)),
        if (status.isEmpty && !hasRec) Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(999)), child: const Text('Ended', style: TextStyle(color: Color(0xFFC9C9D0), fontWeight: FontWeight.w700))),
      ],
    ]);
  }

  Widget _card(Meeting m, bool lecturer, String active, bool isLive, AppState s) {
    final joinable = active != 'Cancelled' && now.isAfter(m.start.subtract(const Duration(minutes: 15))) && now.isBefore(m.end);
    return DarkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(m.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        gap(6),
        Text(when(m.start, m.end, now), style: const TextStyle(color: C.mute)),
        gap(14),
        Row(children: [
          Expanded(child: Text(m.lecturerName != null ? '${m.lecturerName} · ${m.classCode}' : m.classCode, style: const TextStyle(color: C.mute, fontSize: 14))),
          if (lecturer && active != 'Cancelled' && m.end.isAfter(now)) ...[SmallPill('Cancel', onTap: () => _cancel(m)), const SizedBox(width: 8)],
          if (joinable)
            Material(
              color: Colors.white,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => m.mode == 'live'
                    ? Navigator.push(context, MaterialPageRoute(builder: (_) => LiveClassScreen(meetingId: m.id, title: m.title, host: lecturer && m.hostUid == s.user?.uid)))
                    : launchUrl(Uri.parse(m.link), mode: LaunchMode.externalApplication),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), child: Row(mainAxisSize: MainAxisSize.min, children: [m.mode == 'live' ? const Icon(Icons.videocam_rounded, size: 18, color: C.ink) : meetIcon(18), const SizedBox(width: 8), Text(m.mode == 'live' && lecturer ? 'Rejoin' : 'Join', style: TextStyle(color: C.ink, fontWeight: FontWeight.w700, fontSize: 15))])),
              ),
            )
          else if (active == 'Ended')
            _endedActions(m, lecturer, s)
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(999)),
              child: Text(active == 'Cancelled' ? 'Cancelled' : (isLive || !m.end.isAfter(now)) ? 'Ended' : hm(m.start), style: const TextStyle(color: Color(0xFFC9C9D0), fontWeight: FontWeight.w700)),
            ),
        ]),
      ]),
    );
  }
}
