import 'package:mythopolis/models/icon_style.dart';

/// Une fiche : un ensemble de pages remplies, créé à partir d'une template.
///
/// Une fois créées, ses pages ne dépendent plus de la template (ce sont
/// des copies). [templateId] sert seulement à piocher de NOUVELLES pages
/// dans la version actuelle de la template ; il devient null si la
/// template est supprimée (la fiche reste, sans pouvoir ajouter de pages).
class Sheet {
  String id;
  String name;
  String parentFolder; // toujours rattachée à un dossier
  String? templateId;
  /// Taille des pages (copiée de la template à la création).
  int canvasWidth;
  int canvasHeight;
  String? iconPath;
  /// Dernière modification (création, ouverture), en millisecondes
  /// depuis 1970 : sert au tri.
  int lastModified;
  /// Design de l'icône (images `sheet_<design>_<couche>.png` ; les
  /// couches manquantes en dessous viennent de sheet_default : voir
  /// IconCatalog).
  String iconDesign;
  /// Couleur de chaque couche de l'icône, du fond vers l'avant (ARGB).
  /// Vide = couleurs par défaut du thème actif (voir
  /// default_icon_colors.dart).
  List<int> iconColors;

  /// Valeurs par défaut d'une fiche : design « default » (sheet_default_1,
  /// _2, _3). Une NOUVELLE fiche reçoit ses vraies couleurs à la création
  /// (SheetService.createSheet), selon le thème de ce moment-là.
  static const String defaultIconDesign = 'default';
  static const List<int> defaultIconColors = [];

  Sheet({
    required this.id,
    required this.name,
    required this.parentFolder,
    this.templateId,
    required this.canvasWidth,
    required this.canvasHeight,
    this.iconPath,
    this.lastModified = 0,
    this.iconDesign = defaultIconDesign,
    this.iconColors = defaultIconColors,
  });

  /// L'apparence de l'icône (design + couleurs), d'un bloc.
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "parentFolder": parentFolder,
      "templateId": templateId,
      "canvasWidth": canvasWidth,
      "canvasHeight": canvasHeight,
      "iconPath": iconPath,
      "lastModified": lastModified,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  static Sheet fromMap(Map<String, dynamic> data) {
    return Sheet(
      id: data["id"],
      name: data["name"],
      parentFolder: data["parentFolder"],
      templateId: data["templateId"],
      canvasWidth: data["canvasWidth"],
      canvasHeight: data["canvasHeight"],
      iconPath: data["iconPath"],
      lastModified: (data["lastModified"] as int?) ?? 0,
      iconDesign: (data["iconDesign"] as String?) ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
