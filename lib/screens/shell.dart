import 'package:flutter/material.dart';
import '../state.dart';
import '../theme.dart';
import 'chats.dart';
import 'home.dart';
import 'me.dart';
import 'roster.dart';

// The four tabs with the floating pill bar.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final lec = s.profile?.lecturer ?? false;
    final pages = <Widget>[const HomeScreen(), const ChatsScreen(), if (lec) const RosterScreen(), const MeScreen()];
    final tabs = <(String, IconData)>[('Classes', Icons.menu_book_rounded), ('Chats', Icons.chat_bubble_rounded), if (lec) ('Roster', Icons.groups_rounded), ('Me', Icons.person_rounded)];
    if (i >= pages.length) i = 0;
    return Scaffold(
      body: Stack(children: [
        IndexedStack(index: i, children: pages),
        Positioned(
          left: 20, right: 20, bottom: 12 + MediaQuery.of(context).padding.bottom * .5,
          child: Container(
            height: 68,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(999), border: Border.all(color: C.line), boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 10))]),
            child: Row(children: [
              for (var k = 0; k < tabs.length; k++)
                Expanded(
                  child: Semantics(
                    button: true, selected: i == k, label: tabs[k].$1,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => i = k),
                      child: Container(
                        decoration: BoxDecoration(color: i == k ? C.navOn : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                        child: Stack(alignment: Alignment.center, children: [
                          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(tabs[k].$2, size: 22, color: i == k ? C.blueHi : const Color(0xFFA8A8B0)),
                            const SizedBox(height: 2),
                            Text(tabs[k].$1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: i == k ? C.blueHi : const Color(0xFFA8A8B0))),
                          ]),
                          if (tabs[k].$1 == 'Chats' && s.totalUnread > 0)
                            Positioned(top: 3, right: 14, child: Container(
                              constraints: const BoxConstraints(minWidth: 18), height: 18, padding: const EdgeInsets.symmetric(horizontal: 5), alignment: Alignment.center,
                              decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(999), border: Border.all(color: C.card2, width: 2)),
                              child: Text(s.totalUnread > 9 ? '9+' : '${s.totalUnread}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            )),
                          if (tabs[k].$1 == 'Classes' && s.freshClasses && i != k)
                            Positioned(top: 8, right: 22, child: Container(width: 10, height: 10, decoration: BoxDecoration(color: C.blueHi, shape: BoxShape.circle, border: Border.all(color: C.card2, width: 2)))),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
