import 'package:mythopolis/models/icon_style.dart';

/// Une template de RUBRIQUE : un nom et des catégories (voir
/// RubricCategory), elles-mêmes faites de champs (voir RubricField).
/// Pas de canevas ni de taille : c'est un formulaire.
///
/// Les rubriques créées avec elle la SUIVENT en direct (contrairement aux
/// fiches, qui sont des copies) : un champ ajouté apparaît dans toutes ses
/// rubriques. Elle ne peut donc pas être supprimée tant qu'une rubrique
/// l'utilise.
/// En base : table `rubricTemplates`.
class RubricTemplate {
  String id;
  String name;
  /// Design de l'icône : « default » (le timbre vide) ou une icône globale
  /// au centre du timbre (« global:potion », voir IconCatalog).
  String iconDesign;
  /// La couleur du timbre (ARGB). Vide = couleur par défaut du thème.
  List<int> iconColors;

  /// Valeurs par défaut : timbre vide, couleur par défaut.
  static const String defaultIconDesign = 'default';

  RubricTemplate({
    required this.id,
    required this.name,
    this.iconDesign = defaultIconDesign,
    this.iconColors = const [],
  });

  /// L'apparence de l'icône (design + couleur), d'un bloc.
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  static RubricTemplate fromMap(Map<String, dynamic> data) {
    return RubricTemplate(
      id: data["id"],
      name: data["name"],
      iconDesign: (data["iconDesign"] as String?) ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
