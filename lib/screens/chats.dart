import 'package:flutter/material.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';
import 'chat.dart';
import 'courses.dart';

// One row per course, like a stack of chats.
class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final courses = s.profile!.courses;
    return ListView(padding: EdgeInsets.zero, children: [
      const HeroCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Eyebrow('Messages'), SizedBox(height: 8), HeroTitle('Chats')])),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 130),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (s.error != null) ...[Notice(s.error!), gap(12)],
          if (courses.isEmpty)
            DarkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('No chats yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              gap(6),
              const Text('Register a course and its chat appears here.', style: TextStyle(color: C.mute)),
              gap(14),
              PillButton('Register courses', bg: C.blue, fg: Colors.white, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoursesScreen()))),
            ])),
          for (final c in courses) ...[
            _row(context, s, c),
            gap(12),
          ],
        ]),
      ),
    ]);
  }

  Widget _row(BuildContext context, AppState s, String c) {
    final last = s.msgs[c]?.isNotEmpty == true ? s.msgs[c]!.first : null;
    final title = s.titles[c];
    final unread = s.unread(c);
    return DarkCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(code: c))),
      child: Row(children: [
        Container(width: 52, height: 52, alignment: Alignment.center, decoration: const BoxDecoration(color: C.card2, shape: BoxShape.circle), child: Text(c.length > 3 ? c.substring(0, 3) : c, style: const TextStyle(fontWeight: FontWeight.w700))),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title != null && title != c ? '$c · $title' : c, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text(last != null ? '${last.name}: ${last.text}' : 'No messages yet', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.mute, fontSize: 13)),
        ])),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (last != null) Text(hm(DateTime.fromMillisecondsSinceEpoch(last.t)), style: const TextStyle(color: C.mute, fontSize: 11)),
          if (unread > 0) ...[
            const SizedBox(height: 6),
            Container(constraints: const BoxConstraints(minWidth: 20), height: 20, padding: const EdgeInsets.symmetric(horizontal: 6), alignment: Alignment.center, decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(999)), child: Text('$unread', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
          ],
        ]),
      ]),
    );
  }
}
