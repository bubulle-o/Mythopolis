import 'package:material_ui/material_ui.dart';

//////////////////////////////////////////////////////
//               IMAGE INTROUVABLE                  //
//////////////////////////////////////////////////////

/// Image affichée à la place d'une image qu'on ne trouve plus (fichier
/// supprimé ou déplacé hors de l'appli) : fond de page, photo, bannière,
/// carte, image d'une note, miniature, design d'icône, jauge…
/// Image commune aux deux thèmes (directement dans lib/graphism/).
const String kImageNotFoundAsset = 'lib/graphism/image_not_found.jpeg';

/// L'image « introuvable », toujours ENTIÈRE et centrée dans la place
/// disponible (BoxFit.contain : jamais rognée ni déformée ; du vide
/// autour si la place n'est pas carrée).
/// [width] / [height] : taille voulue (sinon : la place donnée par le
/// parent).
class ImageNotFound extends StatelessWidget {
  final double? width;
  final double? height;

  const ImageNotFound({super.key, this.width, this.height});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      kImageNotFoundAsset,
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
  }
}

/// À donner tel quel au paramètre `errorBuilder` d'un Image.file : en cas
/// de fichier introuvable, affiche [ImageNotFound] au lieu d'une erreur.
///   Image.file(File(path), errorBuilder: imageNotFoundBuilder)
Widget imageNotFoundBuilder(BuildContext context, Object error, StackTrace? stackTrace) =>
    const ImageNotFound();
