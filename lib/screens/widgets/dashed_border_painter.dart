import 'package:material_ui/material_ui.dart';

//////////////////////////////////////////////////////
//               BORDURE EN POINTILLÉS              //
//////////////////////////////////////////////////////

/// Dessine un rectangle en pointillés sur tout le widget.
/// (Flutter n'a pas de bordure pointillée toute faite.)
///
/// Utilisé par les zones de texte (au repos) et par les zones photo
/// placées sous l'image de fond (contour visible par-dessus le fond).
class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double dashLength; // longueur d'un tiret = longueur d'un espace

  DashedBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.dashLength,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    // Les 4 côtés, parcourus dans le sens des aiguilles d'une montre
    final List<(Offset, Offset)> sides = [
      (Offset.zero, Offset(size.width, 0)),
      (Offset(size.width, 0), Offset(size.width, size.height)),
      (Offset(size.width, size.height), Offset(0, size.height)),
      (Offset(0, size.height), Offset.zero),
    ];

    for (final (start, end) in sides) {
      final double length = (end - start).distance;
      final Offset direction = (end - start) / length;
      // Un tiret, un espace, un tiret… jusqu'au bout du côté
      for (double d = 0; d < length; d += 2 * dashLength) {
        final double dashEnd = (d + dashLength).clamp(0, length);
        canvas.drawLine(start + direction * d, start + direction * dashEnd, paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter old) =>
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.dashLength != dashLength;
}
