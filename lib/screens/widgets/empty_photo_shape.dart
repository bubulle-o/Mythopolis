import 'package:material_ui/material_ui.dart';


//////////////////////////////////////////////////////
//          ZONE PHOTO VIDE : RENDU COMMUN          //
//////////////////////////////////////////////////////

/// Gris de toutes les formes de zone photo vides (templates de fiche,
/// fiches, rubriques, templates de rubrique, « Gestion des designs »).
/// = Colors.grey (9E9E9E), opaque.
const Color kEmptyPhotoGrey = Color(0xFF9E9E9E);

/// L'icône posée au centre d'une forme vide : une image avec un « + ».
/// Elle occupe 30 % de la zone (elle grandit et rétrécit avec elle).
class EmptyPhotoIcon extends StatelessWidget {
  const EmptyPhotoIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FractionallySizedBox(
        widthFactor: 0.3,
        heightFactor: 0.3,
        // FittedBox : l'icône remplit ces 30 % sans être déformée
        child: FittedBox(
          child: Icon(
            Icons.add_photo_alternate_outlined,
            color: Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ),
    );
  }
}

/// Une forme de zone photo vide : la forme coloriée en gris, avec
/// l'icône photo au milieu. Sans contour.
///
/// [image] : le PNG de la forme (MemoryImage, FileImage…). Ses couleurs
/// sont ignorées : seule sa transparence compte (la forme est un masque).
class EmptyPhotoShape extends StatelessWidget {
  final ImageProvider image;

  /// Remplace l'image si elle est introuvable (ex. ImageNotFound).
  /// null : rien.
  final ImageErrorWidgetBuilder? errorBuilder;

  const EmptyPhotoShape({super.key, required this.image, this.errorBuilder});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // srcIn : chaque pixel prend le gris, en gardant sa transparence
        Image(
          image: image,
          fit: BoxFit.fill,
          color: kEmptyPhotoGrey,
          colorBlendMode: BlendMode.srcIn,
          gaplessPlayback: true, // pas de clignotement au rebuild
          errorBuilder: errorBuilder,
        ),
        const EmptyPhotoIcon(),
      ],
    );
  }
}
