/// Un choix d'un champ « Menu déroulant » d'une template de rubrique :
/// un texte ET/OU une image (au moins l'un des deux). Dans la rubrique,
/// l'image s'affiche au-dessus du texte.
/// La valeur d'un menu déroulant dans une rubrique = l'id du choix : le
/// renommer change donc toutes les rubriques qui l'ont choisi.
/// En base : table `rubricChoices` (supprimé avec son champ).
class RubricChoice {
  String id;
  /// Le champ menu déroulant qui le propose.
  String parentField;
  /// Texte du choix (null = pas de texte, image seule).
  String? label;
  /// Image du choix, recadrée en carré (stockage partagé, voir
  /// FileStore). Null = pas d'image, texte seul.
  String? imagePath;
  /// Position dans la liste : la plus petite valeur est en haut.
  double zOrder;

  /// Côté de l'image d'un choix à l'écran (en px).
  static const double imageSize = 48;

  RubricChoice({
    required this.id,
    required this.parentField,
    this.label,
    this.imagePath,
    required this.zOrder,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentField": parentField,
      "label": label,
      "imagePath": imagePath,
      "zOrder": zOrder,
    };
  }

  static RubricChoice fromMap(Map<String, dynamic> data) {
    return RubricChoice(
      id: data["id"],
      parentField: data["parentField"],
      label: data["label"],
      imagePath: data["imagePath"],
      zOrder: (data["zOrder"] as num).toDouble(),
    );
  }
}
