import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//             ICÔNES DES ONGLETS (RUBANS)          //
//////////////////////////////////////////////////////

/// L'icône posée au bout d'un ruban (voir FramedPage). Trois sortes :
/// - [TabIcon.image] : une image de lib/graphism/onglet/ ;
/// - [TabIcon.folder] : l'icône dossier par défaut de l'appli ;
/// - [TabIcon.text] : des lettres, dans la police des grands titres
///   (« Dd » : dictionnaires).
///
/// Elle remplit la place que lui donne le ruban, sans être déformée. Une image
/// qui paraît trop grosse ou mal centrée se règle avec [scale] et [shift] ;
/// trop large ou trop basse, avec [stretchX] et [stretchY].
class TabIcon extends StatelessWidget {
  /// Le violet foncé des icônes (celui des anciens rubans).
  static const Color color = Color(0xFF313575);

  /// Nom de l'image dans lib/graphism/onglet/ (null = pas une image).
  final String? asset;

  /// Les lettres à écrire (null = pas des lettres).
  final String? text;

  /// Image ou lettres : leur taille (1 = toute la place).
  final double scale;

  /// Image : son décalage, en fraction de la largeur de la place (négatif =
  /// vers la gauche).
  final double shift;

  /// Image : étirement en largeur et en hauteur, après [scale] (1 = dessin
  /// non déformé ; 0.9 = 10 % plus étroit ; 1.1 = 10 % plus haut).
  final double stretchX;
  final double stretchY;

  const TabIcon.image(
    String this.asset, {
    super.key,
    this.scale = 1,
    this.shift = 0,
    this.stretchX = 1,
    this.stretchY = 1,
  }) : text = null;

  const TabIcon.text(String this.text, {super.key, this.scale = 1})
      : asset = null,
        shift = 0,
        stretchX = 1,
        stretchY = 1;

  /// Ni image, ni lettres : le dossier par défaut.
  const TabIcon.folder({super.key})
      : asset = null,
        text = null,
        scale = 1,
        shift = 0,
        stretchX = 1,
        stretchY = 1;

  @override
  Widget build(BuildContext context) {
    // Image dessinée. Coloriée par multiplication, comme les autres icônes
    // de l'appli : blanc → violet, gris → violet plus sombre
    final String? asset = this.asset;
    if (asset != null) {
      return FractionalTranslation(
        translation: Offset(shift, 0),
        child: FractionallySizedBox(
          widthFactor: scale,
          heightFactor: scale,
          // Étirée autour de son milieu : elle reste centrée
          child: Transform.scale(
            scaleX: stretchX,
            scaleY: stretchY,
            child: Image.asset(
              'lib/graphism/onglet/$asset',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              color: color,
              colorBlendMode: BlendMode.modulate,
            ),
          ),
        ),
      );
    }

    // Lettres : aussi grandes que la place le permet (FittedBox les agrandit
    // ou les réduit sans les déformer ; la taille 40 ne compte donc pas)
    final String? text = this.text;
    if (text != null) {
      return FractionalTranslation(
        // Un peu plus bas : la police laisse du vide sous les lettres
        translation: const Offset(0, 0.07),
        child: FractionallySizedBox(
          widthFactor: scale,
          heightFactor: scale,
          child: FittedBox(
            child: Text(
              text,
              // (Toujours la même taille, même si Windows agrandit les textes)
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                  color: color, fontFamily: kTitleFont, fontSize: 40, height: 1),
            ),
          ),
        ),
      );
    }

    // Le dossier, carré : aussi haut que la place disponible
    return LayoutBuilder(
      builder: (context, constraints) => Center(
        child: ObjectIcon(
          kind: ObjectKind.folder,
          style: IconStyle(Folder.defaultIconDesign, [color.toARGB32()]),
          size: constraints.biggest.shortestSide,
        ),
      ),
    );
  }
}
