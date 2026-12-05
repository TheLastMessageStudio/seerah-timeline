import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'nav.dart';

/// Vue en graphe des personnages : chaque personne est un point, relié à celles
/// qui apparaissent avec elle dans un même événement. Un toucher ouvre sa fiche.
class GraphScreen extends StatefulWidget {
  final AppState state;
  const GraphScreen({super.key, required this.state});
  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> with SingleTickerProviderStateMixin {
  static const double _size = 1400;
  late final List<Person> _persons;
  late final List<Offset> _pos;
  late final List<(int, int)> _edges;
  late final List<int> _degree;
  late final AnimationController _ctl;
  int? _selected;

  @override
  void initState() {
    super.initState();
    final repo = widget.state.repo;
    _persons = List.of(repo.persons);
    final index = {for (var i = 0; i < _persons.length; i++) _persons[i].id: i};
    final weights = <int, int>{};
    for (final e in repo.events) {
      final ids = <int>{for (final id in e.personIds) if (index.containsKey(id)) index[id]!}.toList()..sort();
      for (var a = 0; a < ids.length; a++) {
        for (var b = a + 1; b < ids.length; b++) {
          final key = ids[a] * 1000 + ids[b];
          weights[key] = (weights[key] ?? 0) + 1;
        }
      }
    }
    _edges = [for (final k in weights.keys) (k ~/ 1000, k % 1000)];
    _degree = List.filled(_persons.length, 0);
    for (final (a, b) in _edges) {
      _degree[a]++;
      _degree[b]++;
    }
    _pos = _layout();
    _ctl = AnimationController(vsync: this, duration: const Duration(seconds: 120))..repeat();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  /// Disposition à forces (répulsion entre points, ressort le long des liens).
  List<Offset> _layout() {
    final n = _persons.length;
    final rnd = math.Random(7);
    final p = [
      for (var i = 0; i < n; i++)
        Offset(_size / 2 + math.cos(i * 2 * math.pi / n) * 420 + rnd.nextDouble() * 30,
            _size / 2 + math.sin(i * 2 * math.pi / n) * 420 + rnd.nextDouble() * 30),
    ];
    const k = 90.0;
    var temp = 60.0;
    for (var it = 0; it < 320; it++) {
      final disp = List.filled(n, Offset.zero);
      for (var i = 0; i < n; i++) {
        for (var j = i + 1; j < n; j++) {
          var d = p[i] - p[j];
          var dist = d.distance;
          if (dist < 1) {
            d = Offset(rnd.nextDouble() - .5, rnd.nextDouble() - .5);
            dist = 1;
          }
          final f = (k * k) / dist;
          final v = d / dist * f;
          disp[i] += v;
          disp[j] -= v;
        }
      }
      for (final (a, b) in _edges) {
        final d = p[a] - p[b];
        final dist = math.max(d.distance, 1.0);
        final f = dist * dist / k * .6;
        final v = d / dist * f;
        disp[a] -= v;
        disp[b] += v;
      }
      for (var i = 0; i < n; i++) {
        disp[i] += (const Offset(_size / 2, _size / 2) - p[i]) * .05;
        final l = math.max(disp[i].distance, 1.0);
        p[i] += disp[i] / l * math.min(l, temp);
      }
      temp *= .985;
    }
    return p;
  }

  Offset _floating(int i, double t) {
    final ph = i * 1.7;
    return _pos[i] + Offset(math.sin(t * 2 * math.pi * 3 + ph) * 5, math.cos(t * 2 * math.pi * 4 + ph * 1.3) * 5);
  }

  int? _hit(Offset at) {
    int? best;
    var bestD = 26.0;
    for (var i = 0; i < _persons.length; i++) {
      final d = (_floating(i, _ctl.value) - at).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return Scaffold(
      appBar: AppBar(title: Text(tr('graph_title'))),
      body: ColoredBox(
        color: const Color(0xFF1B1912),
        child: Stack(children: [
          InteractiveViewer(
            constrained: false,
            minScale: .25,
            maxScale: 3,
            boundaryMargin: const EdgeInsets.all(600),
            child: GestureDetector(
              onTapUp: (d) {
                final i = _hit(d.localPosition);
                if (i == null) {
                  setState(() => _selected = null);
                  return;
                }
                openPerson(context, s, _persons[i]);
              },
              child: SizedBox(
                width: _size,
                height: _size,
                child: CustomPaint(
                  painter: _GraphPainter(
                    persons: _persons,
                    edges: _edges,
                    degree: _degree,
                    pos: (i, t) => _floating(i, t),
                    locked: [for (final p in _persons) !s.canOpenPerson(p)],
                    selected: _selected,
                    accent: const Color(0xFFE0B85C),
                    repaint: _ctl,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: IgnorePointer(
              child: Text(tr('graph_hint'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFBDB4A2), fontSize: 12.5)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  final List<Person> persons;
  final List<(int, int)> edges;
  final List<int> degree;
  final Offset Function(int, double) pos;
  final List<bool> locked;
  final int? selected;
  final Color accent;
  final Animation<double> repaint;

  _GraphPainter({
    required this.persons,
    required this.edges,
    required this.degree,
    required this.pos,
    required this.locked,
    required this.selected,
    required this.accent,
    required this.repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final t = repaint.value;
    final p = [for (var i = 0; i < persons.length; i++) pos(i, t)];
    final line = Paint()
      ..color = const Color(0x33F1EBDD)
      ..strokeWidth = 1;
    for (final (a, b) in edges) {
      canvas.drawLine(p[a], p[b], line);
    }
    for (var i = 0; i < persons.length; i++) {
      final r = 5.0 + math.min(degree[i], 14) * .8;
      final dot = Paint()..color = locked[i] ? const Color(0xFF6E6757) : (degree[i] > 5 ? accent : const Color(0xFFD9D2C2));
      canvas.drawCircle(p[i], r, dot);
      final tp = TextPainter(
        text: TextSpan(
          text: persons[i].name,
          style: TextStyle(color: locked[i] ? const Color(0xFF8C8571) : const Color(0xFFF1EBDD), fontSize: 12.5),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 130);
      tp.paint(canvas, p[i] + Offset(-tp.width / 2, r + 3));
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) => old.selected != selected;
}
