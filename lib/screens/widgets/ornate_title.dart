import 'package:material_ui/material_ui.dart';

//////////////////////////////////////////////////////
//            NOM ORNÉ (BANDE DU HAUT)              //
//////////////////////////////////////////////////////

/// Nom d'une note, carte, fiche ou template dans la bande du haut, orné
/// de chaque côté :   ——  •  Nom  •  ——
/// - un point rond, à la hauteur du MILIEU des minuscules ;
/// - un petit trait horizontal, à la même hauteur, plus à l'extérieur.
/// Point et trait ont la couleur du texte. Toutes les mesures suivent la
/// taille du texte (l'ornement grandit avec le nom).
///
/// Nom trop long : seul le texte est coupé (« … »), les ornements restent.
///
/// [style] : style du nom. Sans style, celui de l'endroit où on le pose
/// (dans une AppBar : le titleTextStyle du thème).
class OrnateTitle extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const OrnateTitle(this.text, {super.key, this.style});

  // ---------- Mesures, en fraction de la taille du texte ----------

  /// Hauteur des minuscules (« x ») de la police des titres, estimée.
  /// Le point et le trait sont centrés à la MOITIÉ de cette hauteur.
  /// S'ils paraissent trop hauts : baisser ; trop bas : monter.
  static const double _xHeight = 0.45;

  /// Diamètre du point.
  static const double _dot = 0.16;

  /// Longueur et épaisseur du trait.
  static const double _lineLength = 0.6;
  static const double _lineThickness = 0.06;

  /// Espace entre le nom et le point, et entre le point et le trait.
  static const double _gap = 0.3;

  @override
  Widget build(BuildContext context) {
    // Style final : celui de l'endroit, complété par [style]
    final TextStyle textStyle = DefaultTextStyle.of(context).style.merge(style);
    final double size = textStyle.fontSize ?? 14;
    final Color color = textStyle.color ?? Colors.white;

    // Row alignée sur la LIGNE DE BASE du texte : les ornements (voir
    // _ornament) se calent dessus, donc sur les lettres du nom
    return Row(
      mainAxisSize: MainAxisSize.min, // juste la place du nom orné
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        _ornament(textStyle, size, color, left: true),
        // Flexible : si la place manque, c'est le nom qui rétrécit (…)
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ),
        _ornament(textStyle, size, color, left: false),
      ],
    );
  }

  /// Un ornement (trait + point), à gauche ([left]) ou à droite du nom.
  ///
  /// Astuce pour la hauteur : c'est un petit texte (même style que le
  /// nom, donc même ligne de base) qui contient un WidgetSpan posé SUR la
  /// ligne de base. Le bas du dessin est sur la ligne de base ; une marge
  /// en bas le remonte pour que son milieu tombe au milieu des minuscules.
  Widget _ornament(TextStyle textStyle, double size, Color color, {required bool left}) {
    final double dot = size * _dot;
    final double gap = size * _gap;

    // Le point rond
    final Widget point = Container(
      width: dot,
      height: dot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );

    // Le petit trait, aux bouts arrondis (1 px au moins)
    final double thickness = size * _lineThickness < 1 ? 1 : size * _lineThickness;
    final Widget line = Container(
      width: size * _lineLength,
      height: thickness,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(thickness),
      ),
    );

    // Dans l'ordre, de l'extérieur vers le nom (ou l'inverse à droite)
    final List<Widget> parts = left
        ? [line, SizedBox(width: gap), point, SizedBox(width: gap)]
        : [SizedBox(width: gap), point, SizedBox(width: gap), line];

    return Text.rich(
      TextSpan(
        style: textStyle,
        children: [
          // Espace invisible de largeur nulle : donne à ce petit texte la
          // hauteur de ligne de la police (comme le nom à côté)
          const TextSpan(text: '\u200B'),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Padding(
              // Milieu du dessin = milieu des minuscules
              padding: EdgeInsets.only(bottom: size * _xHeight / 2 - dot / 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: parts, // centrés verticalement entre eux
              ),
            ),
          ),
        ],
      ),
    );
  }
}
