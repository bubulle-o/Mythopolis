import 'package:mythopolis/utils/enum.dart';

/// Une catégorie d'une template de rubrique (ex. « Identité »,
/// « Apparence ») : dans la rubrique, une carte avec son titre jaune et
/// ses lignes (champs et grilles, voir RubricLine).
/// En base : table `rubricCategories` (supprimée avec sa template).
class RubricCategory {
  String id;
  /// Template de rubrique qui la contient.
  String parentTemplate;
  /// Onglet de la template qui la contient (voir RubricTab).
  String tabId;
  String name;
  /// Position dans son onglet : la plus petite valeur est en haut.
  double zOrder;
  /// Largeur de sa carte dans la rubrique (pleine par défaut).
  /// (Plus de présentation par défaut : chaque champ choisit ligne ou
  /// tuile, voir RubricField.style. La colonne « presentation » reste en
  /// base, inutilisée.)
  RubricCardWidth width;

  RubricCategory({
    required this.id,
    required this.parentTemplate,
    required this.tabId,
    required this.name,
    required this.zOrder,
    this.width = RubricCardWidth.full,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentTemplate": parentTemplate,
      "tabId": tabId,
      "name": name,
      "zOrder": zOrder,
      "width": width.name, // ex. "half"
    };
  }

  static RubricCategory fromMap(Map<String, dynamic> data) {
    return RubricCategory(
      id: data["id"],
      parentTemplate: data["parentTemplate"],
      // (ne devrait jamais être vide : chaque catégorie a son onglet)
      tabId: data["tabId"] as String? ?? '',
      name: data["name"],
      zOrder: (data["zOrder"] as num).toDouble(),
      // Largeur inconnue (ou absente : ancien fichier importé) → pleine
      width: RubricCardWidth.values.asNameMap()[data["width"]] ?? RubricCardWidth.full,
    );
  }
}
