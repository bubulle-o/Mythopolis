import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/utils/enum.dart';

//////////////////////////////////////////////////////
//                     MODÈLE                       //
//////////////////////////////////////////////////////

/// Un pin posé sur une carte.
///
/// Sa position est en FRACTION de l'image (0 = bord gauche / haut,
/// 1 = bord droit / bas) : si on change l'image de la carte, les pins
/// restent au même endroit relatif.
class MapPin {
  String id;        // "pin_00001"
  String parentMap; // carte qui le contient (supprimé avec elle)
  double x;         // 0..1, de gauche à droite
  double y;         // 0..1, de haut en bas
  String name;      // obligatoire, affiché au survol et en titre de la bulle
  /// Texte facultatif (Delta JSON de flutter_quill), affiché dans la bulle.
  String? content;
  PinSize size;
  /// Design de l'icône (images `pin_<design>_<couche>.png`, même système
  /// que les dossiers, voir IconCatalog).
  String iconDesign;
  /// Couleur de chaque couche coloriable, du fond vers l'avant (ARGB).
  List<int> iconColors;

  /// Valeurs par défaut d'un pin : design « default ». Couleurs vides =
  /// couleurs par défaut du thème actif (voir default_icon_colors.dart).
  /// Un NOUVEAU pin reçoit ses vraies couleurs à la création
  /// (MapService.createPin), selon le thème de ce moment-là.
  static const String defaultIconDesign = 'default';
  static const List<int> defaultIconColors = [];

  MapPin({
    required this.id,
    required this.parentMap,
    required this.x,
    required this.y,
    required this.name,
    this.content,
    this.size = PinSize.normal,
    this.iconDesign = defaultIconDesign,
    this.iconColors = defaultIconColors,
  });

  /// L'apparence de l'icône (design + couleurs), d'un bloc.
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);


  //////////////////////////////////////////////////////
  //                  SÉRIALISATION                   //
  //////////////////////////////////////////////////////

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentMap": parentMap,
      "x": x,
      "y": y,
      "name": name,
      "content": content,
      "size": size.name,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  static MapPin fromMap(Map<String, dynamic> data) {
    return MapPin(
      id: data["id"],
      parentMap: data["parentMap"],
      x: (data["x"] as num).toDouble(),
      y: (data["y"] as num).toDouble(),
      name: data["name"],
      content: data["content"],
      // Taille inconnue (ne devrait pas arriver) : normale
      size: PinSize.values.firstWhere(
        (s) => s.name == data["size"],
        orElse: () => PinSize.normal,
      ),
      // Pas encore de design (pin d'avant la v15) : design par défaut ;
      // pas de couleurs : liste vide, complétée à l'affichage
      iconDesign: data["iconDesign"] ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
