import '../glow.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../logos.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.code});
  final String code;
  @override
  State<ChatScreen> createState() => _ChatState();
}

class _ChatState extends State<ChatScreen> {
  final text = TextEditingController();
  final scroll = ScrollController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() { if (_focus.hasFocus) Glow.pulse(); }); // screen-edge glow when the message box is tapped
  }

  @override
  void dispose() {
    _focus.dispose();
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _send(AppState s) async {
    final v = text.text.trim();
    if (v.isEmpty) return;
    text.clear();
    await FirebaseFirestore.instance.collection('groups/${widget.code}/messages').add({
      'uid': s.user!.uid, 'name': s.profile!.name, 'text': v, 't': FieldValue.serverTimestamp(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final code = widget.code;
    if (s.unread(code) > 0) WidgetsBinding.instance.addPostFrameCallback((_) => s.markChatSeen(code));
    final now = DateTime.now();
    final upcoming = s.meetings.where((m) => m.classCode == code && !m.cancelled && m.end.isAfter(now)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final next = upcoming.isNotEmpty ? upcoming.first : null;
    final title = s.titles[code];

    return Scaffold(
      body: Column(children: [
        HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => Navigator.pop(context), child: const Text('← All chats', style: TextStyle(color: Color(0xFF5B5B63), fontSize: 14))),
          gap(8),
          HeroTitle(code),
          if (title != null && title != code) Padding(padding: const EdgeInsets.only(top: 4), child: Text(title, style: const TextStyle(color: Color(0xFF5B5B63)))),
        ])),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance.collection('groups/$code/messages').orderBy('t').snapshots(),
            builder: (context, snap) {
              final msgs = snap.data?.docs.map(Msg.fromDoc).toList() ?? <Msg>[];
              WidgetsBinding.instance.addPostFrameCallback((_) { if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent); });
              return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 14, 20, 14), children: [
                if (next != null) ...[
                  DarkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(next.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    gap(6),
                    Text(when(next.start, next.end, now), style: const TextStyle(color: C.mute)),
                    gap(12),
                    Row(children: [
                      Expanded(child: Text(!next.start.isAfter(now) ? 'Live now' : 'Starts in ${countdown(next.start.difference(now))}', style: const TextStyle(color: C.mute))),
                      if (now.isAfter(next.start.subtract(const Duration(minutes: 15))))
                        Material(color: Colors.white, shape: const StadiumBorder(), child: InkWell(customBorder: const StadiumBorder(), onTap: () => launchUrl(Uri.parse(next.link), mode: LaunchMode.externalApplication), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), child: Row(mainAxisSize: MainAxisSize.min, children: [meetIcon(18), const SizedBox(width: 8), const Text('Join', style: TextStyle(color: C.ink, fontWeight: FontWeight.w700))])))),
                    ]),
                  ])),
                  gap(14),
                ],
                if (snap.hasError) const Notice('Could not load this chat. Check that the Firestore rules are published.'),
                if (!snap.hasError && msgs.isEmpty) const Text('No messages yet. Say hello to your class.', style: TextStyle(color: C.mute)),
                for (final m in msgs) _bubble(m, m.uid == s.user!.uid),
              ]);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: Row(children: [
              Expanded(child: TextField(controller: text, focusNode: _focus, decoration: const InputDecoration(hintText: 'Message'), onSubmitted: (_) => _send(s))),
              const SizedBox(width: 10),
              SizedBox(width: 56, height: 56, child: FilledButton(onPressed: () => _send(s), style: FilledButton.styleFrom(backgroundColor: C.blue, shape: const CircleBorder(), padding: EdgeInsets.zero), child: const Icon(Icons.arrow_upward_rounded))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(Msg m, bool me) => Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: me ? Colors.white : C.card2,
            borderRadius: BorderRadius.only(topLeft: const Radius.circular(22), topRight: const Radius.circular(22), bottomLeft: Radius.circular(me ? 22 : 6), bottomRight: Radius.circular(me ? 6 : 22)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!me) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(m.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.blueHi))),
            Text(m.text, style: TextStyle(color: me ? C.ink : Colors.white)),
          ]),
        ),
      );
}
