import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//              BARRE D'UNE JAUGE (RUBRIQUE)        //
//////////////////////////////////////////////////////

/// La barre d'un champ Jauge : une pilule (même forme que les
/// étiquettes), sur toute la largeur donnée, [height] de haut. Sans
/// texte : « x/y » est écrit au-dessus, par l'écran.
/// - Remplie de gauche à droite selon x/y : le dégradé (lavande → violet,
///   voir AppColors.gaugeStart / gaugeEnd) est FIXE sur toute la barre,
///   le remplissage ne fait que le dévoiler.
/// - x ≤ 0 : barre vide ; x ≥ y : barre pleine (x lui-même est libre).
/// - Partie vide : transparente (on voit le fond de la carte).
/// - Bord : la texture dorée (gold.jpg).
class RubricGaugeBar extends StatelessWidget {
  final int value; // x
  final int max;   // y
  final double height;

  const RubricGaugeBar({super.key, required this.value, required this.max, this.height = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _GaugePainter(value: value, max: max)),
    );
  }
}

/// Dessine la jauge (voir RubricGaugeBar).
class _GaugePainter extends CustomPainter {
  final int value;
  final int max;

  _GaugePainter({required this.value, required this.max});

  // Épaisseur du bord doré
  static const double _border = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect outer = Offset.zero & size;
    final Radius radius = Radius.circular(size.height / 2); // pilule
    final RRect outerShape = RRect.fromRectAndRadius(outer, radius);
    final RRect innerShape = outerShape.deflate(_border);

    // Part remplie, ramenée entre 0 et 1
    final double fraction = max <= 0 ? 0 : (value / max).clamp(0.0, 1.0);
    final Rect inner = innerShape.outerRect;
    final double fillRight = inner.left + inner.width * fraction;

    // 1. Le remplissage : le dégradé sur toute la barre, mais seulement
    //    dévoilé jusqu'à fillRight
    canvas.save();
    canvas.clipRRect(innerShape);
    canvas.clipRect(Rect.fromLTRB(inner.left, inner.top, fillRight, inner.bottom));
    canvas.drawRect(
      inner,
      Paint()
        ..shader = const LinearGradient(colors: [AppColors.gaugeStart, AppColors.gaugeEnd])
            .createShader(inner),
    );
    canvas.restore();

    // 2. Le bord doré (texture ; couleur dorée unie si pas encore chargée)
    final Paint border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _border;
    final shader = IconTextures.shaderFor(IconTextures.gold, outer);
    if (shader != null) {
      border.shader = shader;
    } else {
      border.color = Color(IconTextures.gold.plain);
    }
    canvas.drawRRect(outerShape.deflate(_border / 2), border);
    // (Pas de texte dans la barre : « x/y » est écrit au-dessus, voir
    // _buildGauge de l'écran de rubrique)
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) => old.value != value || old.max != max;
}
