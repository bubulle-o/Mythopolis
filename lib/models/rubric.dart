import 'package:mythopolis/models/icon_style.dart';

/// Une rubrique : un formulaire rempli, rangé dans un dossier, créé à
/// partir d'une template de rubrique (voir RubricTemplate).
///
/// Elle ne copie PAS la structure de sa template : elle la lit à chaque
/// affichage (catégories et champs). Elle ne garde que ses [values].
/// En base : table `rubrics`, et ses valeurs dans `rubricValues`.
class Rubric {
  String id;
  /// Nom de la rubrique, affiché en grand titre en haut.
  String name;
  String parentFolder; // toujours rattachée à un dossier
  /// Template de rubrique utilisée (ne peut pas être supprimée tant que
  /// cette rubrique existe).
  String templateId;
  /// Dernière modification (création, ouverture), en millisecondes
  /// depuis 1970 : sert au tri.
  int lastModified;
  /// Design de l'icône : le SCEAU, posé sur le rouleau et le ruban (images
  /// `rubric_sceau_<design>.png`, voir IconCatalog).
  String iconDesign;
  /// Couleurs de l'icône (ARGB ou texture) : rouleau, ruban, puis les
  /// couches coloriables du sceau. Vide = couleurs par défaut du thème.
  List<int> iconColors;

  /// Ce qui est écrit dans chaque champ : clé (voir [valueKey]) → texte
  /// saisi. Un champ absent (ou vide) est caché en mode lecture. Pas dans
  /// toMap : les valeurs ont leur propre table (rubricValues).
  Map<String, String> values;

  /// La clé d'une valeur dans [values] :
  /// - champ seul : l'id du champ (« rubricField_00003 ») ;
  /// - case d'un tableau : l'id du champ, « @ », l'id de la ligne
  ///   (« rubricField_00003@rubricRow_00012 »).
  static String valueKey(String fieldId, [String? rowId]) =>
      rowId == null || rowId.isEmpty ? fieldId : '$fieldId@$rowId';

  static const String defaultIconDesign = 'default';
  static const List<int> defaultIconColors = [];

  Rubric({
    required this.id,
    required this.name,
    required this.parentFolder,
    required this.templateId,
    this.lastModified = 0,
    this.iconDesign = defaultIconDesign,
    this.iconColors = defaultIconColors,
    Map<String, String>? values,
  }) : values = values ?? {};

  /// L'apparence de l'icône (design + couleurs), d'un bloc.
  IconStyle get iconStyle => IconStyle(iconDesign, iconColors);

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "parentFolder": parentFolder,
      "templateId": templateId,
      "lastModified": lastModified,
      "iconDesign": iconDesign,
      "iconColors": IconStyle.encodeColors(iconColors),
    };
  }

  static Rubric fromMap(Map<String, dynamic> data) {
    return Rubric(
      id: data["id"],
      name: data["name"],
      parentFolder: data["parentFolder"],
      templateId: data["templateId"],
      lastModified: (data["lastModified"] as int?) ?? 0,
      iconDesign: (data["iconDesign"] as String?) ?? defaultIconDesign,
      iconColors: IconStyle.decodeColors(data["iconColors"]),
    );
  }
}
