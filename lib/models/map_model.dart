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
  /// Icône : une boussole (icône Flutter, voir object_icons.dart) d'une
  /// seule couleur. [iconDesign] ne sert pas (pas de designs pour les
  /// cartes) ; [iconColors] = [la couleur de la boussole] (couleur ou
  /// texture).
  String iconDesign;
  List<int> iconColors;

  /// Valeurs par défaut d'une carte. Couleurs vides = couleur par défaut
  /// du thème actif (voir default_icon_colors.dart).
  /// Une NOUVELLE carte reçoit ses vraies couleurs à la création
  /// (MapService.createMap), selon le thème de ce moment-là.
  static const String defaultIconDesign = 'default';
  static const List<int> defaultIconColors = [];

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

  /// (Pas encore de design enregistré → design par défaut ; pas de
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
      iconDesign: (data["iconDesign"] as String?) ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
