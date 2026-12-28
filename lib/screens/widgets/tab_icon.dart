import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';


//////////////////////////////////////////////////////
//             ICÔNES DES ONGLETS (RUBANS)          //
//////////////////////////////////////////////////////

/// L'icône posée au bout d'un ruban (voir FramedPage). Trois sortes :
/// - [TabIcon.image] : une image de lib/graphism/onglet/ ;
/// - [TabIcon.folder] : l'icône dossier par défaut de l'appli ;
/// - [TabIcon.flutter] : une icône Flutter (PROVISOIRE : dictionnaires).
///
/// Elle remplit la place que lui donne le ruban, sans être déformée.
class TabIcon extends StatelessWidget {
  /// Le violet foncé des icônes (celui des anciens rubans).
  static const Color color = Color(0xFF313575);

  /// Nom de l'image dans lib/graphism/onglet/ (null = pas une image).
  final String? asset;

  /// Image blanche / grise à colorier en violet ? (Non pour les livres
  /// des notes, qui ont déjà leurs couleurs.)
  final bool tinted;

  /// Icône Flutter (null = pas une icône Flutter).
  final IconData? icon;

  const TabIcon.image(String this.asset, {super.key, this.tinted = true}) : icon = null;

  const TabIcon.flutter(IconData this.icon, {super.key})
      : asset = null,
        tinted = true;

  /// Ni image, ni icône Flutter : le dossier par défaut.
  const TabIcon.folder({super.key})
      : asset = null,
        icon = null,
        tinted = true;

  @override
  Widget build(BuildContext context) {
    // Image dessinée. Coloriée par multiplication, comme les autres icônes
    // de l'appli : blanc → violet, gris → violet plus sombre
    final String? asset = this.asset;
    if (asset != null) {
      return Image.asset(
        'lib/graphism/onglet/$asset',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        color: tinted ? color : null,
        colorBlendMode: tinted ? BlendMode.modulate : null,
      );
    }

    // Icônes carrées : aussi hautes que la place disponible
    return LayoutBuilder(
      builder: (context, constraints) {
        final double size = constraints.biggest.shortestSide;
        return Center(
          child: icon != null
              ? Icon(icon, size: size, color: color)
              : ObjectIcon(
                  kind: ObjectKind.folder,
                  style: IconStyle(Folder.defaultIconDesign, [color.toARGB32()]),
                  size: size,
                ),
        );
      },
    );
  }
}
