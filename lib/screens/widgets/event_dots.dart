import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/widgets/event_band.dart';


//////////////////////////////////////////////////////
//          ROND D'UN ÉVÈNEMENT (VUE MOIS)          //
//////////////////////////////////////////////////////

/// Taille des ronds de la vue mois.
const double _circleSize = 22;

/// Un évènement sans icône, un jour trop plein : un rond de sa couleur, avec
/// la première lettre de son nom (blanche ou noire selon la couleur).
class EventCircle extends StatelessWidget {
  final CalendarEvent event;
  final VoidCallback onTap;

  const EventCircle({super.key, required this.event, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final Color color = EventBand.plainOf(event.color);
    return SizedBox.square(
      dimension: _circleSize,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias, // la texture d'une scène suit le rond
        child: EventBand.withTexture(
          event.color,
          InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Center(
              child: Text(
                event.name.trim().characters.take(1).toString().toUpperCase(),
                style: TextStyle(
                  color: EventBand.textOn(color),
                  fontSize: 13,
                  height: 1,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le rond blanc : combien d'évènements ne sont pas montrés, en noir.
class CountCircle extends StatelessWidget {
  final int count;

  const CountCircle(this.count, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _circleSize,
      height: _circleSize,
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      // Un grand nombre est rétréci
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$count',
          style: const TextStyle(
            color: Colors.black,
            fontSize: 13,
            height: 1,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}


//////////////////////////////////////////////////////
//        POINTS DES ÉVÈNEMENTS (VUE ANNÉE)         //
//////////////////////////////////////////////////////

/// Les évènements d'un jour, en tout petit : un point par évènement, de sa
/// couleur, sur une ligne centrée. S'il n'y a pas la place pour tous, le
/// dernier est un rond blanc, avec le nombre d'évènements restants en noir.
///
/// Dessinés à la main (CustomPaint) : une année peut avoir des centaines de
/// points, et leur nombre dépend de la largeur de la case.
class EventDots extends StatelessWidget {
  /// Hauteur de la ligne : celle du rond blanc.
  static const double height = _DotsPainter.countSize;

  /// Les couleurs des évènements (ARGB, ou texture).
  final List<int> colors;

  const EventDots(this.colors, {super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size(double.infinity, height),
        // (Un texte dessiné à la main ne connaît pas la police autour)
        painter: _DotsPainter(colors, DefaultTextStyle.of(context).style.fontFamily),
      );
}

class _DotsPainter extends CustomPainter {
  static const double dotSize = 8;
  static const double countSize = 12;
  static const double gap = 3;

  final List<int> colors;
  final String? fontFamily;

  _DotsPainter(this.colors, this.fontFamily);

  @override
  void paint(Canvas canvas, Size size) {
    // ── Combien de points tiennent ? ──
    const double step = dotSize + gap;
    final bool allFit = colors.length * step - gap <= size.width;
    final int shown = allFit
        ? colors.length
        : ((size.width - countSize) / step).floor().clamp(0, colors.length - 1);
    final double width = allFit ? shown * step - gap : shown * step + countSize;
    double left = (size.width - width) / 2;
    final double middle = size.height / 2;

    // ── Les points, avec un bord discret : une couleur très foncée se voit
    // quand même sur le marbre ──
    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.white.withValues(alpha: 0.35);
    for (final int color in colors.take(shown)) {
      final Offset center = Offset(left + dotSize / 2, middle);
      canvas.drawCircle(center, dotSize / 2, Paint()..color = EventBand.plainOf(color));
      canvas.drawCircle(center, dotSize / 2 - 0.5, edge);
      left += step;
    }
    if (allFit) return;

    // ── Le rond blanc et son nombre (plus petit s'il a plusieurs chiffres) ──
    final Offset center = Offset(left + countSize / 2, middle);
    canvas.drawCircle(center, countSize / 2, Paint()..color = Colors.white);
    final String rest = '${colors.length - shown}';
    final TextPainter text = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: rest,
        style: TextStyle(
          color: Colors.black,
          fontFamily: fontFamily,
          fontSize: switch (rest.length) { 1 => 10, 2 => 8, _ => 5 },
          height: 1,
          fontWeight: FontWeight.bold,
        ),
      ),
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.fontFamily != fontFamily;
}
