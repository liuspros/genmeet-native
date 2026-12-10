import 'package:flutter/material.dart';
import 'config.dart';

// Student view of the web whiteboard. The lecturer sends drawing instructions, not video.
// Same fixed 1600 x 900 space as lib/whiteboard.ts on the web.
class BoardStore extends ChangeNotifier {
  final List<Map<String, dynamic>> pages = [];
  final Map<String, Map<String, dynamic>> live = {}; // strokes still being drawn
  Offset? laser;

  Map<String, dynamic> page(int p) {
    while (pages.length <= p) { pages.add({'objs': <Map<String, dynamic>>[], 'bg': null}); }
    return pages[p];
  }

  List<Map<String, dynamic>> objs(int p) => page(p)['objs'] as List<Map<String, dynamic>>;

  void _add(int p, Map<String, dynamic> o) {
    if (!objs(p).any((x) => x['id'] == o['id'])) objs(p).add(o);
    live.remove(o['id']);
  }

  void apply(Map<String, dynamic> op) {
    final p = (op['p'] as num?)?.toInt() ?? 0;
    switch (op['t']) {
      case 'pt':
        final cur = live.putIfAbsent('${op['id']}', () => {'id': op['id'], 'k': op['k'], 'c': op['c'], 'w': op['w'], 'pts': [], 'p': p});
        (cur['pts'] as List).addAll(op['pts'] as List);
      case 'end':
        final cur = live['${op['id']}'];
        if (cur != null) _add(p, cur);
      case 'add': _add(p, Map<String, dynamic>.from(op['o'] as Map));
      case 'del': objs(p).removeWhere((o) => (op['ids'] as List).contains(o['id']));
      case 'clear': objs(p).clear();
      case 'bg': page(p)['bg'] = op['bg'];
      case 'laser': laser = op['on'] == true ? Offset((op['x'] as num).toDouble(), (op['y'] as num).toDouble()) : null;
    }
    notifyListeners();
  }

  // The saved copy, for late joiners. Merged, so strokes that already arrived live are kept.
  void load(Map board) {
    final saved = board['pages'] as List? ?? [];
    for (var p = 0; p < saved.length; p++) {
      page(p)['bg'] ??= saved[p]['bg'];
      for (final o in (saved[p]['objs'] as List? ?? [])) { _add(p, Map<String, dynamic>.from(o as Map)); }
    }
    notifyListeners();
  }
}

class BoardView extends StatelessWidget {
  const BoardView({super.key, required this.store, required this.page});
  final BoardStore store;
  final int page;
  @override
  Widget build(BuildContext context) => Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ListenableBuilder(
            listenable: store,
            builder: (_, __) {
              final bg = store.page(page)['bg'] as String?;
              return Stack(fit: StackFit.expand, children: [
                const ColoredBox(color: Colors.white),
                if (bg != null) Image.network(bg.startsWith('/') ? '$apiBase$bg' : bg, fit: BoxFit.contain),
                CustomPaint(painter: _BoardPainter(store, page)),
              ]);
            },
          ),
        ),
      );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.store, this.page);
  final BoardStore store;
  final int page;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 1600);
    for (final o in store.objs(page)) { _draw(canvas, o); }
    for (final o in store.live.values) { if (o['p'] == page) _draw(canvas, o); }
    if (store.laser != null) canvas.drawCircle(store.laser!, 14, Paint()..color = Colors.red);
  }

  void _draw(Canvas canvas, Map<String, dynamic> o) {
    final k = o['k'], w = (o['w'] as num).toDouble();
    final color = Color(int.parse('FF${'${o['c']}'.replaceFirst('#', '')}', radix: 16));
    final paint = Paint()..color = color..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..strokeWidth = w;
    if (o['pts'] != null) {
      final v = (o['pts'] as List).map((e) => (e as num).toDouble()).toList(); // x, y, pressure
      final pts = [for (var i = 0; i + 2 < v.length; i += 3) Offset(v[i], v[i + 1])];
      if (pts.isEmpty) return;
      final path = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (final pt in pts) { path.lineTo(pt.dx, pt.dy); }
      if (k == 'hl') { paint..color = color.withAlpha(90)..strokeWidth = w * 4; }
      else { paint.strokeWidth = w * (0.4 + 1.2 * v[2] / 100); }
      canvas.drawPath(path, paint);
    } else if (o['a'] != null) {
      final a = (o['a'] as List).map((e) => (e as num).toDouble()).toList();
      final p1 = Offset(a[0], a[1]), p2 = Offset(a[2], a[3]);
      if (k == 'line') { canvas.drawLine(p1, p2, paint); }
      else if (k == 'rect') { canvas.drawRect(Rect.fromPoints(p1, p2), paint); }
      else { canvas.drawOval(Rect.fromPoints(p1, p2), paint); }
    } else if (o['tx'] != null) {
      final text = TextPainter(text: TextSpan(text: '${o['tx']}', style: TextStyle(color: color, fontSize: 24 + w * 6, height: 1.2)), textDirection: TextDirection.ltr)..layout();
      text.paint(canvas, Offset((o['x'] as num?)?.toDouble() ?? 0, (o['y'] as num?)?.toDouble() ?? 0));
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}
