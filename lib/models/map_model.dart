import 'package:mythopolis/models/icon_style.dart';

// ─────────────────────── MODÈLE ───────────────────────

/// Une carte : une image de fond sur laquelle on pose des pins (MapPin).
/// Rangée dans un dossier, comme les notes et les fiches.
///
/// (« MapModel » et pas « Map » : Map est déjà un type de Dart.)
class MapModel {
  String id;           // "map_00001"
  String name;
  String parentFolder; // toujours rattachée à un dossier
  /// Image de la carte, dans le stockage partagé (FileStore).
  String imagePath;
  /// Taille de l'image en pixels : sert à placer les pins et à cadrer
  /// la carte à l'écran avant même que l'image soit chargée.
  int imageWidth;
  int imageHeight;
  String? iconPath;
  /// Dernière modification (création, ouverture), en millisecondes
  /// depuis 1970 : sert au tri.
  int lastModified;
  /// Icône : le nom du design (« default » = le pied seul, voir
  /// IconCatalog) et une couleur (ou texture) par couche coloriable.
  String iconDesign;
  List<int> iconColors;

  /// Valeurs par défaut d'une carte. Couleurs vides = couleur par défaut
  /// du thème actif (voir default_icon_colors.dart).
  /// Une NOUVELLE carte reçoit ses vraies couleurs à la création
  /// (MapService.createMap), selon le thème de ce moment-là.
  /// (Le nom du design = celui de son image, map_Europe_et_Afrique_2x.png.)
  static const String defaultIconDesign = 'Europe_et_Afrique';
  static const List<int> defaultIconColors = [];

  /// Le pied sans globe : l'icône des cartes d'avant les globes. Elles la
  /// gardent, mais on ne peut plus la choisir (voir IconCatalog.designs).
  static const String standOnlyDesign = 'default';

  /// L'apparence de l'icône (design + couleurs), d'un bloc.
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);

  MapModel({
    required this.id,
    required this.name,
    required this.parentFolder,
    required this.imagePath,
    required this.imageWidth,
    required this.imageHeight,
    this.iconPath,
    this.lastModified = 0,
    this.iconDesign = defaultIconDesign,
    this.iconColors = defaultIconColors,
  });


  //////////////////////////////////////////////////////
  //                  SÉRIALISATION                   //
  //////////////////////////////////////////////////////

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "parentFolder": parentFolder,
      "imagePath": imagePath,
      "imageWidth": imageWidth,
      "imageHeight": imageHeight,
      "iconPath": iconPath,
      "lastModified": lastModified,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  /// (Pas de design enregistré = ancienne carte → le pied seul ; pas de
  /// couleurs → liste vide, complétée à l'affichage.)
  static MapModel fromMap(Map<String, dynamic> data) {
    return MapModel(
      id: data["id"],
      name: data["name"],
      parentFolder: data["parentFolder"],
      imagePath: data["imagePath"],
      imageWidth: data["imageWidth"],
      imageHeight: data["imageHeight"],
      iconPath: data["iconPath"],
      lastModified: (data["lastModified"] as int?) ?? 0,
      iconDesign: (data["iconDesign"] as String?) ?? standOnlyDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
