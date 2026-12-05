import 'package:flutter/material.dart';

/// Largeur à partir de laquelle l'application passe en mise en page « ordinateur ».
const double kWideBreakpoint = 900;

/// Sur grand écran (navigateur, tablette en paysage), une page de lecture reste
/// une colonne centrée et lisible au lieu de s'étirer sur toute la largeur.
/// Sur téléphone, l'enfant est rendu tel quel.
class ReadableFrame extends StatelessWidget {
  const ReadableFrame({super.key, required this.child, this.maxWidth = 920});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < maxWidth + 120) return child;
      final cs = Theme.of(context).colorScheme;
      // Même fond que l'application : une colonne de lecture simple, sans cadre ni ombre.
      return ColoredBox(
        color: cs.surface,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.symmetric(vertical: BorderSide(color: cs.outline.withOpacity(.6))),
              ),
              child: Material(color: cs.surface, clipBehavior: Clip.antiAlias, child: child),
            ),
          ),
        ),
      );
    });
  }
}
