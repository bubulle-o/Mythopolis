import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/utils/shape_catalog.dart';


//////////////////////////////////////////////////////
//          PHOTO DÉCOUPÉE DANS UNE FORME           //
//////////////////////////////////////////////////////

/// La photo d'une zone photo (fiches) ou d'un champ Photo (rubriques),
/// découpée dans sa forme (rond, étoile…) au moment de l'affichage.
///
/// Le fichier de la photo est un simple rectangle : un JPEG, bien plus léger
/// qu'un PNG déjà découpé. La forme sert de POCHOIR : on dessine la photo,
/// puis on ne garde que ce qui est sous la partie opaque de la forme.
class PhotoInShape extends StatelessWidget {
  /// Le fichier de la photo.
  final String path;

  /// La forme (null : photo entière, pas découpée).
  final ShapeInfo? shape;

  /// Comment la photo remplit la place (étirée, recadrée…).
  final BoxFit fit;

  /// Une couleur : la photo est remplacée par sa silhouette de cette couleur
  /// (pour le contour des zones). null : la vraie photo.
  final Color? tint;

  const PhotoInShape({
    super.key,
    required this.path,
    required this.shape,
    required this.fit,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final ShapeInfo? shape = this.shape;
    return Image.file(
      File(path),
      fit: fit,
      gaplessPlayback: true, // pas de clignotement quand la photo change
      color: tint,
      colorBlendMode: BlendMode.srcIn,
      // frameBuilder reçoit la photo dessinée : c'est là qu'on la découpe.
      // (Il ne sert pas si la photo est introuvable : l'image de
      // remplacement reste entière.)
      frameBuilder: shape == null
          ? null
          : (context, photo, _, _) => ShaderMask(
                // dstIn : garde la photo là où le pochoir est opaque
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => _stencil(shape, rect),
                child: photo,
              ),
      // Photo introuvable : image « introuvable » (rien pour une silhouette)
      errorBuilder: tint == null ? imageNotFoundBuilder : (_, _, _) => const SizedBox.shrink(),
    );
  }

  /// Le pochoir : l'image de la forme, étirée aux dimensions de la photo.
  static Shader _stencil(ShapeInfo shape, Rect rect) => ImageShader(
        shape.image,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.diagonal3Values(
                rect.width / shape.image.width, rect.height / shape.image.height, 1)
            .storage,
        filterQuality: FilterQuality.medium,
      );
}
