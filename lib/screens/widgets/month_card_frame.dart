import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/month_look.dart';
import 'package:mythopolis/utils/icon_textures.dart';


//////////////////////////////////////////////////////
//                  CADRE D'UN MOIS                 //
//////////////////////////////////////////////////////

/// Le cadre d'un mois (petite carte de la vue année, ou toute la vue mois) :
/// un bandeau de couleur avec [title], puis [child] sur le marbre. Tout est
/// dessiné par le code (pas d'image) : bord doré aux coins creusés, une
/// petite étoile dans chaque coin et une sous le bandeau.
class MonthCardFrame extends StatelessWidget {
  final Color bandColor;

  /// Couleur lisible sur le bandeau (noir ou blanc).
  final Color onBandColor;

  final Widget title;
  final Widget child;

  /// Clic n'importe où sur la carte (null : la carte n'est pas un bouton).
  final VoidCallback? onTap;

  final double bandHeight;

  /// true : [child] remplit toute la hauteur disponible.
  final bool fillHeight;

  const MonthCardFrame({
    super.key,
    required this.bandColor,
    required this.onBandColor,
    required this.title,
    required this.child,
    this.onTap,
    this.bandHeight = 38,
    this.fillHeight = false,
  });

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(
      // En bas : la place des étoiles des coins
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 22),
      child: child,
    );
    return CustomPaint(
      // Les dorures, PAR-DESSUS le contenu
      foregroundPainter: _GildingPainter(onBandColor, bandHeight),
      child: ClipPath(
        clipper: const _CardClipper(),
        child: DecoratedBox(
          decoration: MonthLook.marble,
          child: Material(
            type: MaterialType.transparency, // effets de survol visibles
            child: InkWell(
              onTap: onTap,
              child: Column(
                children: [
                  Ink(
                    height: bandHeight,
                    color: bandColor,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Center(child: title),
                  ),
                  fillHeight ? Expanded(child: content) : content,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le contour de la carte : un rectangle dont chaque coin est creusé par un
/// quart de cercle.
Path _cardPath(Size size) {
  const double r = 9; // rayon du creux
  final double w = size.width;
  final double h = size.height;
  final Path path = Path()..moveTo(r, 0);

  /// Un creux, jusqu'au point ([x], [y]).
  void hollow(double x, double y) =>
      path.arcToPoint(Offset(x, y), radius: const Radius.circular(r), clockwise: false);

  path.lineTo(w - r, 0);
  hollow(w, r);
  path.lineTo(w, h - r);
  hollow(w - r, h);
  path.lineTo(r, h);
  hollow(0, h - r);
  path.lineTo(0, r);
  hollow(r, 0);
  return path..close();
}

/// Coupe la carte selon son contour.
class _CardClipper extends CustomClipper<Path> {
  const _CardClipper();

  @override
  Path getClip(Size size) => _cardPath(size);

  @override
  bool shouldReclip(_CardClipper oldClipper) => false;
}

/// Dessine les dorures : le bord, le trait sous le bandeau et les étoiles.
/// Celles posées sur le bandeau sont de la couleur [onBand] (du doré ne se
/// verrait pas sur un mois doré).
class _GildingPainter extends CustomPainter {
  final Color onBand;
  final double band; // hauteur du bandeau

  const _GildingPainter(this.onBand, this.band);

  @override
  void paint(Canvas canvas, Size size) {
    final Color gold = Color(IconTextures.gold.plain);
    final Paint line = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawPath(_cardPath(size), line);
    canvas.drawLine(Offset(0, band), Offset(size.width, band), line);

    // L'étoile du milieu, à cheval sur le trait
    _drawStar(canvas, Offset(size.width / 2, band), 6, gold);
    // Celles des coins
    const double inset = 13;
    for (final double x in [inset, size.width - inset]) {
      _drawStar(canvas, Offset(x, inset), 3.5, onBand);
      _drawStar(canvas, Offset(x, size.height - inset), 3.5, gold);
    }
  }

  /// Une étoile à 4 branches : 4 courbes qui rentrent vers son centre.
  void _drawStar(Canvas canvas, Offset center, double radius, Color color) {
    final Path star = Path()
      ..moveTo(0, -radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..quadraticBezierTo(0, 0, 0, radius)
      ..quadraticBezierTo(0, 0, -radius, 0)
      ..quadraticBezierTo(0, 0, 0, -radius);
    canvas.drawPath(star.shift(center), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GildingPainter oldDelegate) =>
      oldDelegate.onBand != onBand || oldDelegate.band != band;
}
