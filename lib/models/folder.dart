import 'package:mythopolis/models/icon_style.dart';

/// Représente un dossier pouvant contenir des notes, des fiches
/// et d'autres dossiers (structure arborescente).
class Folder {

  String id;
  String name;
  String? parentFolder; // null si le dossier est à la racine
  String? iconPath;
  /// Dernière modification (création, renommage, déplacement), en
  /// millisecondes depuis 1970 : sert au tri.
  int lastModified;
  /// Design de l'icône (images `folder_<design>_<couche>.png`).
  String iconDesign;
  /// Couleur de chaque couche de l'icône, du fond vers l'avant (ARGB).
  List<int> iconColors;

  /// Valeurs par défaut d'un dossier : design « default ». Couleurs vides
  /// = couleurs par défaut du thème actif (voir default_icon_colors.dart).
  /// Un NOUVEAU dossier reçoit ses vraies couleurs à la création
  /// (FolderService.createFolder), selon le thème de ce moment-là.
  static const String defaultIconDesign = 'default';
  static const List<int> defaultIconColors = [];

  Folder(this.id, this.name, this.parentFolder, this.iconPath, {
    this.lastModified = 0,
    this.iconDesign = defaultIconDesign,
    this.iconColors = defaultIconColors,
  });

  /// L'apparence de l'icône (design + couleurs), d'un bloc.
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);


  //////////////////////////////////////////////////////
  //                  SÉRIALISATION                   //
  //////////////////////////////////////////////////////

  /// Convertit le dossier en Map pour insertion en base de données.
  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "iconPath": iconPath,
      "parentFolder": parentFolder,
      "lastModified": lastModified,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  /// Crée un objet Folder depuis une Map issue de la base de données.
  /// (Pas encore de design enregistré → design par défaut ; pas de
  /// couleurs → liste vide, complétée à l'affichage.)
  static Folder fromMap(Map<String, dynamic> data) {
    return Folder(
      data["id"],
      data["name"],
      data["parentFolder"],
      data["iconPath"],
      lastModified: (data["lastModified"] as int?) ?? 0,
      iconDesign: (data["iconDesign"] as String?) ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
