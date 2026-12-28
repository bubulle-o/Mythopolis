import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/utils/enum.dart';

//////////////////////////////////////////////////////
//                     MODÈLE                       //
//////////////////////////////////////////////////////

/// Représente une note textuelle appartenant à un dossier.
/// Le contenu est stocké au format Delta JSON (flutter_quill).
class Note {

  String id;
  String name;
  String parentFolder; // toujours rattachée à un dossier
  String? iconPath;
  String? content;   // Delta JSON produit par flutter_quill
  String? bookmarks; // signets éventuels (non encore implémentés)
  String? bannerPath;         // bannière RECADRÉE (celle qu'on affiche)
  BannerAlignment  bannerAlignment; // plus utilisé (ancien recadrage par alignement)
  /// Image d'ORIGINE de la bannière, gardée pour pouvoir la recadrer
  /// plus tard (menu « Recadrer »). Null si pas de bannière.
  String? bannerOriginalPath;
  /// Dernière modification (création, ouverture), en millisecondes
  /// depuis 1970 : sert au tri.
  int lastModified;
  /// Design de l'icône (images `note_<design>_<couche>.png` ; les
  /// couches manquantes en dessous viennent de note_default : voir
  /// IconCatalog).
  String iconDesign;
  /// Couleur de chaque couche de l'icône, du fond vers l'avant (ARGB).
  /// Vide = couleurs par défaut du thème actif (voir
  /// default_icon_colors.dart).
  List<int> iconColors;

  /// Valeurs par défaut d'une note : design « default » (note_default_1
  /// à _4). Une NOUVELLE note reçoit ses vraies couleurs à la création
  /// (NoteService.createNote), selon le thème de ce moment-là.
  static const String defaultIconDesign = 'default';
  static const List<int> defaultIconColors = [];

  Note(this.id, this.name, this.parentFolder, this.iconPath, this.content, this.bookmarks, this.bannerPath, this.bannerAlignment,
      {this.bannerOriginalPath,
      this.lastModified = 0,
      this.iconDesign = defaultIconDesign,
      this.iconColors = defaultIconColors});

  /// L'apparence de l'icône (design + couleurs).
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);


  //////////////////////////////////////////////////////
  //                  SÉRIALISATION                   //
  //////////////////////////////////////////////////////

  /// Convertit la note en Map pour insertion en base de données.
  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "parentFolder": parentFolder,
      "iconPath": iconPath,
      "content": content,
      "bookmarks": bookmarks,
      "bannerPath": bannerPath,
      "bannerAlignment" : bannerAlignment.name,
      "bannerOriginalPath": bannerOriginalPath,
      "lastModified": lastModified,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  /// Crée un objet Note depuis une Map issue de la base de données.
  static Note fromMap(Map<String, dynamic> data) {
    return Note(
      data["id"],
      data["name"],
      data["parentFolder"],
      data["iconPath"],
      data["content"],
      data["bookmarks"],
      data["bannerPath"],
      BannerAlignment.values.firstWhere((e) => e.name == data["bannerAlignment"]),
      bannerOriginalPath: data["bannerOriginalPath"],
      lastModified: (data["lastModified"] as int?) ?? 0,
      // NULL en base = valeurs par défaut
      iconDesign: (data["iconDesign"] as String?) ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}