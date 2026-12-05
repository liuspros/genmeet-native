import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

// Screen-edge glow: a thin neon border with soft light spreading inward. The middle is empty and lets every tap through.
//   Glow.once()        the 4 second welcome glow (app start)
//   Glow.pulse()       a short glow (tapping a message box)
//   Glow.hold(id) / Glow.release(id)   stays on until released (joining a live class)
class Glow {
  static final Set<String> _holds = {};
  static int _until = 0;
  static final ValueNotifier<int> changes = ValueNotifier(0);
  static int get _now => DateTime.now().millisecondsSinceEpoch;
  static void once() { _until = math.max(_until, _now + 4000); changes.value++; }
  static void pulse() { _until = math.max(_until, _now + 2200); changes.value++; }
  static void hold(String id) { _holds.add(id); changes.value++; }
  static void release(String id) { _holds.remove(id); changes.value++; }
}

class GlowHost extends StatefulWidget {
  const GlowHost({super.key, required this.child});
  final Widget child;
  @override
  State<GlowHost> createState() => _GlowHostState();
}

class _GlowHostState extends State<GlowHost> with TickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 800), reverseDuration: const Duration(milliseconds: 900));
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    Glow.changes.addListener(_evaluate);
    Glow.once(); // app start
  }

  void _evaluate() {
    _timer?.cancel();
    if (!mounted) return;
    final timed = Glow._until > Glow._now;
    if (Glow._holds.isNotEmpty || timed) {
      final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (!still && !_spin.isAnimating) _spin.repeat();
      _fade.forward();
      if (Glow._holds.isEmpty) _timer = Timer(Duration(milliseconds: Glow._until - Glow._now + 10), _evaluate);
    } else {
      _fade.reverse().whenComplete(() { if (_fade.value == 0) _spin.stop(); });
    }
  }

  @override
  void dispose() {
    Glow.changes.removeListener(_evaluate);
    _timer?.cancel();
    _fade.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _fade,
              builder: (_, __) => _fade.value == 0
                  ? const SizedBox.shrink()
                  : Opacity(opacity: Curves.easeOut.transform(_fade.value), child: RepaintBoundary(child: CustomPaint(painter: _GlowPainter(_spin)))),
            ),
          ),
        ),
      ]);
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.spin) : super(repaint: spin);
  final Animation<double> spin;
  static const _colors = [Color(0xFF4285F4), Color(0xFF9B72F3), Color(0xFFF06A6A), Color(0xFFFBBC04), Color(0xFF34A853), Color(0xFF4285F4)];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shader = SweepGradient(colors: _colors, transform: GradientRotation(spin.value * 2 * math.pi)).createShader(rect);
    const r = Radius.circular(32);
    // Soft light spreading inward from the edge.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, r),
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 44
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26)
        ..colorFilter = const ColorFilter.mode(Color(0x8CFFFFFF), BlendMode.modulate),
    );
    // Thin sharp border.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.5), r),
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => false; // repainting is driven by the spin animation
}
