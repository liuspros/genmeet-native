import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api.dart';
import '../google.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

// Students: open the recording or transcript the lecturer shared.
Future<void> openArtifacts(BuildContext context, Meeting m) async {
  final items = <List<String>>[];
  for (var i = 0; i < m.sharedRecordings.length; i++) { items.add(['Recording ${i + 1}', '${m.sharedRecordings[i]['url']}']); }
  for (var i = 0; i < m.sharedTranscripts.length; i++) { items.add(['Transcript ${i + 1}', '${m.sharedTranscripts[i]['url']}']); }
  if (items.isEmpty) return;
  if (items.length == 1) { await launchUrl(Uri.parse(items.first[1]), mode: LaunchMode.externalApplication); return; }
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: C.card2,
    builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final it in items) ListTile(title: Text(it[0]), trailing: const Icon(Icons.open_in_new), onTap: () { Navigator.pop(c); launchUrl(Uri.parse(it[1]), mode: LaunchMode.externalApplication); }),
    ])),
  );
}

// Lecturers: find the recording and transcript Meet saved to their Drive, then share them with the class.
class RecordingScreen extends StatefulWidget {
  const RecordingScreen({super.key, required this.meeting});
  final Meeting meeting;
  @override
  State<RecordingScreen> createState() => _RecordingState();
}

class _RecordingState extends State<RecordingScreen> {
  bool loading = true, busy = false, shared = false, recorded = false, fetched = false;
  List<Map<String, dynamic>> recordings = [], transcripts = [];
  String err = '', info = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

  Future<void> _load() async {
    try {
      final d = await api('GET', '/api/recordings?meetingId=${widget.meeting.id}');
      recordings = _list(d['recordings']);
      transcripts = _list(d['transcripts']);
      shared = d['shared'] == true;
      recorded = d['recorded'] == true;
      fetched = d['fetched'] == true;
      err = '';
    } catch (e) { err = friendly(e); }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _check() async {
    setState(() { busy = true; err = ''; info = ''; });
    try {
      final t = await meetToken();
      if (t == null) throw Exception('Google sign-in was cancelled.');
      final d = await api('POST', '/api/recordings', body: {'meetingId': widget.meeting.id, 'googleToken': t});
      final n = _list(d['recordings']).length + _list(d['transcripts']).length;
      info = n == 0 ? 'Nothing found yet. Meet can take a while to process files. Try again later.' : 'Found $n file(s).';
      await _load();
    } catch (e) { err = friendly(e); }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _share(bool on) async {
    setState(() { busy = true; err = ''; });
    try { await api('PATCH', '/api/recordings', body: {'meetingId': widget.meeting.id, 'share': on}); await _load(); } catch (e) { err = friendly(e); }
    if (mounted) setState(() => busy = false);
  }

  Widget _item(String label, Map<String, dynamic> r) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DarkCard(child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
          SmallPill('Open', bg: C.blue, onTap: () => launchUrl(Uri.parse('${r['url']}'), mode: LaunchMode.externalApplication)),
        ])),
      );

  @override
  Widget build(BuildContext context) {
    final m = widget.meeting;
    final has = recordings.isNotEmpty || transcripts.isNotEmpty;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => Navigator.pop(context), child: const Text('← Back', style: TextStyle(color: Color(0xFF5B5B63)))),
          gap(8), const Eyebrow('Recording'), gap(6), HeroTitle(m.title), gap(6),
          Text(when(m.start, m.end, DateTime.now()), style: const TextStyle(color: Color(0xFF5B5B63))),
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PillButton(busy ? 'Checking…' : (fetched ? 'Check Meet again' : 'Check Meet for recordings'), bg: C.blue, fg: Colors.white, onPressed: busy ? null : _check),
            if (info.isNotEmpty) ...[gap(10), Notice(info, ok: true)],
            if (err.isNotEmpty) ...[gap(10), Notice(err)],
            gap(14),
            if (loading) const Center(child: CircularProgressIndicator()),
            if (!loading && !recorded && !has) const Text('This class was not set to record. Turn on “Record and transcribe” when creating a class, or record from inside Meet, then check again.', style: TextStyle(color: C.mute)),
            for (var i = 0; i < recordings.length; i++) _item('Recording ${i + 1}', recordings[i]),
            for (var i = 0; i < transcripts.length; i++) _item('Transcript ${i + 1}', transcripts[i]),
            if (has) ...[
              gap(6),
              PillButton(shared ? 'Stop sharing with class' : 'Share with class', bg: shared ? C.card2 : Colors.white, fg: shared ? Colors.white : C.ink, onPressed: busy ? null : () => _share(!shared)),
              gap(10),
              const Text('The files are in your Google Drive. Make sure they are shared with your students, for example anyone with the link, or they will see a request-access page.', style: TextStyle(color: C.mute, fontSize: 12)),
            ],
          ]),
        ),
      ]),
    );
  }
}
