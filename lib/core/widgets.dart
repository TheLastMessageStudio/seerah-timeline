import '../l10n/strings.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

String precisionLabel(String p) => tr('precision_$p');

String precisionExplain(String p) => tr('precision_${p}_x');

IconData precisionIcon(String p) => switch (p) {
      'exact' => Icons.check_circle_outline,
      'approximate' => Icons.schedule,
      _ => Icons.help_outline,
    };

class PrecisionChip extends StatelessWidget {
  final String precision;
  const PrecisionChip(this.precision, {super.key});
  @override
  Widget build(BuildContext context) => Chip(
        avatar: Icon(precisionIcon(precision), size: 16),
        label: Text(precisionLabel(precision)),
        visualDensity: VisualDensity.compact,
      );
}

/// Motif décoratif non figuratif (étoile à huit branches).
class StarPainter extends CustomPainter {
  final Color color;
  StarPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2;
    for (var k = 0; k < 2; k++) {
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final a = math.pi / 4 + k * math.pi / 4 + i * math.pi / 2;
        final pt = c + Offset(math.cos(a), math.sin(a)) * r;
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, p);
    }
    canvas.drawCircle(c, r * 0.35, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class ScreenTitle extends StatelessWidget {
  final String text;
  final String? image;
  const ScreenTitle(this.text, {super.key, this.image});

  static const _images = [
    'assets/images/game/makkah_game.webp',
    'assets/images/game/dar_al_arqam_game.webp',
    'assets/images/game/arafat_game.webp',
    'assets/images/game/thawr_game.webp',
    'assets/images/game/mina_game.webp',
  ];

  /// Banner in the launcher style: a game image, darkened toward the
  /// left, with the screen title in serif and a short gold rule.
  @override
  Widget build(BuildContext context) {
    final img = image ?? _images[text.codeUnits.fold<int>(0, (a, b) => a + b) % _images.length];
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 96,
          child: Stack(fit: StackFit.expand, children: [
            Image.asset(img, fit: BoxFit.cover, alignment: const Alignment(.4, 0)),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
              colors: [Color(0xF20E0B07), Color(0xA60E0B07), Color(0x330E0B07)], stops: [0, .5, 1]))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: tt.headlineSmall?.copyWith(color: Colors.white)),
                const SizedBox(height: 8),
                Container(width: 42, height: 3, decoration: BoxDecoration(color: const Color(0xFFE0B85C), borderRadius: BorderRadius.circular(2))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
