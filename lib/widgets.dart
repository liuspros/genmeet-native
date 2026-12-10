import 'package:flutter/material.dart';
import 'theme.dart';

// White card at the top of every screen, with big curved bottom corners behind the status bar.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 22, 24, 28),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(bottom: Radius.circular(40))),
        child: DefaultTextStyle.merge(style: const TextStyle(color: C.ink), child: child),
      );
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF5B5B63)));
}

class HeroTitle extends StatelessWidget {
  const HeroTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: C.ink, height: 1.15, letterSpacing: -.5));
}

class DarkCard extends StatelessWidget {
  const DarkCard({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: C.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: const BorderSide(color: C.line)),
        child: InkWell(borderRadius: BorderRadius.circular(28), onTap: onTap, child: Padding(padding: const EdgeInsets.all(18), child: child)),
      );
}

class PillButton extends StatelessWidget {
  const PillButton(this.label, {super.key, this.onPressed, this.bg = Colors.white, this.fg = C.ink, this.leading, this.height = 56});
  final String label;
  final VoidCallback? onPressed;
  final Color bg, fg;
  final Widget? leading;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(backgroundColor: bg, foregroundColor: fg, disabledBackgroundColor: bg.withValues(alpha: .5), shape: const StadiumBorder(), textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (leading != null) ...[Container(width: 30, height: 30, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), alignment: Alignment.center, child: leading), const SizedBox(width: 10)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );
}

class SmallPill extends StatelessWidget {
  const SmallPill(this.label, {super.key, this.onTap, this.bg = C.card2, this.fg = Colors.white});
  final String label;
  final VoidCallback? onTap;
  final Color bg, fg;
  @override
  Widget build(BuildContext context) => Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(customBorder: const StadiumBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11), child: Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14)))),
      );
}

class Field extends StatelessWidget {
  const Field({super.key, required this.label, required this.controller, this.hint, this.obscure = false, this.maxLines = 1, this.keyboard, this.onChanged});
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final int maxLines;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(left: 16, bottom: 6), child: Text(label, style: const TextStyle(fontSize: 12, color: C.mute))),
        TextField(controller: controller, obscureText: obscure, maxLines: maxLines, keyboardType: keyboard, onChanged: onChanged, decoration: InputDecoration(
          hintText: hint,
          // Big boxes get gentle corners; the fully round pill shape turns them into an oval.
          enabledBorder: maxLines > 1 ? OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: C.line)) : null,
          focusedBorder: maxLines > 1 ? OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: C.blueHi)) : null,
        )),
      ]);
}

class Dropdown extends StatelessWidget {
  const Dropdown({super.key, required this.label, required this.value, required this.items, required this.onChanged});
  final String label;
  final String? value;
  final Map<String, String> items;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(left: 16, bottom: 6), child: Text(label, style: const TextStyle(fontSize: 12, color: C.mute))),
        DropdownButtonFormField<String>(
          value: items.containsKey(value) ? value : null,
          isExpanded: true,
          dropdownColor: C.card2,
          decoration: const InputDecoration(),
          items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
          onChanged: onChanged,
        ),
      ]);
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.ok = false});
  final String text;
  final bool ok;
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(color: ok ? const Color(0xFF7BE0A0) : const Color(0xFFFF6B60), fontSize: 13));
}

Widget gap(double h) => SizedBox(height: h);
