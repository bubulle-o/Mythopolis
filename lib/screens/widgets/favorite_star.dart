import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/icon_textures.dart';

/// L'étoile des favoris : la jauge « étoile ronde » des fiches, peinte avec
/// la texture dorée des menus.
/// - [filled] : pleine, sans contour (l'objet est dans les favoris) ;
/// - sinon : vide (seulement son trait).
class FavoriteStar extends StatelessWidget {
  final bool filled;
  final double size;

  const FavoriteStar({super.key, this.filled = true, required this.size});

  @override
  Widget build(BuildContext context) {
    const IconTexture gold = IconTextures.gold;
    final bool isLoaded = IconTextures.isLoaded(gold);
    final Widget image = Image.asset(
      'lib/graphism/rating/etoile_ronde_${filled ? 'full' : 'empty'}.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      // Texture pas (encore) chargée : le doré uni
      color: isLoaded ? null : Color(gold.plain),
      colorBlendMode: BlendMode.modulate,
    );
    if (!isLoaded) return image;
    // La texture, posée sur l'image blanche (comme les icônes des objets)
    return ShaderMask(
      blendMode: BlendMode.modulate,
      shaderCallback: (bounds) => IconTextures.shaderFor(gold, bounds)!,
      child: image,
    );
  }
}
