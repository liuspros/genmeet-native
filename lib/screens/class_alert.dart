import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../logos.dart';
import '../theme.dart';

// Full-screen "class starting" screen, shown like an incoming call.
class ClassAlertScreen extends StatefulWidget {
  const ClassAlertScreen({super.key, required this.title, required this.course, required this.link, this.autoJoin = false, this.onExit});
  final String title, course, link;
  final bool autoJoin;
  final VoidCallback? onExit;
  @override
  State<ClassAlertScreen> createState() => _ClassAlertState();
}

class _ClassAlertState extends State<ClassAlertScreen> {
  int left = 5;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.autoJoin) {
      _t = Timer.periodic(const Duration(seconds: 1), (x) {
        if (left <= 1) { x.cancel(); _join(); } else { setState(() => left--); }
      });
    }
  }

  @override
  void dispose() { _t?.cancel(); super.dispose(); }

  Future<void> _join() async {
    _t?.cancel();
    if (widget.link.isNotEmpty) await launchUrl(Uri.parse(widget.link), mode: LaunchMode.externalApplication);
    if (mounted) _close();
  }

  // When the alert is the first screen (app opened by the alert), leaving it goes to the normal app.
  void _close() {
    _t?.cancel();
    if (widget.onExit != null) { widget.onExit!(); } else { Navigator.of(context).maybePop(); }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: Brightness.light),
      child: Scaffold(
        backgroundColor: C.blue,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
              const Spacer(),
              appMark(96),
              const SizedBox(height: 28),
              const Text('Class is starting', style: TextStyle(color: Color(0xFFDCE5FF), fontSize: 16)),
              const SizedBox(height: 8),
              Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.15)),
              const SizedBox(height: 10),
              Text(widget.course, style: const TextStyle(color: Color(0xFFDCE5FF), fontSize: 16)),
              if (widget.autoJoin) ...[const SizedBox(height: 18), Text('Joining in $left s', style: const TextStyle(fontSize: 16))],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 64,
                child: FilledButton.icon(
                  onPressed: _join,
                  icon: SizedBox(width: 24, height: 24, child: meetIcon(24)),
                  label: const Text('Join class', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.ink, shape: const StadiumBorder()),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: _close, child: const Text('Not now', style: TextStyle(color: Colors.white, fontSize: 16))),
            ]),
          ),
        ),
      ));
}
