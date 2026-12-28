import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/utils/icon_textures.dart';


//////////////////////////////////////////////////////
//               PASTILLE D'ÉTIQUETTE               //
//////////////////////////////////////////////////////

/// Une étiquette en pastille : un rectangle aux deux bouts ronds, rempli
/// de la couleur de l'étiquette (ou de sa texture : doré, marbres), avec
/// son nom écrit en noir ou en blanc selon ce qui se lit le mieux.
///
/// - [small] : version réduite (sous le nom des objets, dans la grille) ;
/// - [onTap] : clic sur la pastille (facultatif) ;
/// - [onRemove] : si donné, un petit × à droite pour la retirer.
class TagPill extends StatelessWidget {
  final String name;
  final int color;
  final bool small;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  const TagPill({
    super.key,
    required this.name,
    required this.color,
    this.small = false,
    this.onTap,
    this.onRemove,
  });

  /// Pastille d'une étiquette [tag].
  TagPill.of(Tag tag, {Key? key, bool small = false, VoidCallback? onTap, VoidCallback? onRemove})
      : this(key: key, name: tag.name, color: tag.color, small: small, onTap: onTap, onRemove: onRemove);

  /// Couleur d'écriture sur le fond [color] : blanc sur un fond foncé,
  /// noir sur un fond clair.
  /// - textures : blanc sur le marbre sombre, noir sur le doré et le
  ///   marbre clair ;
  /// - vraies couleurs : selon leur luminosité (0 = noir, 1 = blanc).
  static Color textColorOn(int color) {
    final IconTexture? texture = IconTextures.of(color);
    if (texture != null) {
      return texture == IconTextures.darkMarble ? Colors.white : Colors.black;
    }
    return Color(color).computeLuminance() > 0.45 ? Colors.black : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final IconTexture? texture = IconTextures.of(color);
    final Color text = textColorOn(color);
    final double fontSize = small ? 10 : 13;

    final Widget pill = Container(
      padding: small
          ? const EdgeInsets.symmetric(horizontal: 7, vertical: 1)
          : EdgeInsets.fromLTRB(10, 3, onRemove == null ? 10 : 4, 3),
      decoration: BoxDecoration(
        // Bouts ronds : rayon plus grand que la moitié de la hauteur
        borderRadius: BorderRadius.circular(100),
        // Fond : la couleur unie, ou l'image de la texture
        color: texture == null ? Color(color) : null,
        image: texture == null
            ? null
            : DecorationImage(
                // Décodée petite : une pastille ne fait que quelques px
                image: ResizeImage(AssetImage(texture.asset), width: 256),
                fit: BoxFit.cover,
              ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: text, fontSize: fontSize),
            ),
          ),
          // Le ×, dans un petit rond cliquable
          if (onRemove != null) ...[
            const SizedBox(width: 2),
            Tooltip(
              message: 'Retirer',
              child: InkWell(
                onTap: onRemove,
                customBorder: const CircleBorder(),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.close, size: fontSize + 1, color: text),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return pill;
    // Cliquable : curseur main au survol
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: pill),
    );
  }
}
