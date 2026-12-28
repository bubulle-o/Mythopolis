/// Un onglet d'une template de rubrique (ex. « Général », « Inventaire ») :
/// il regroupe des catégories. Dans la rubrique, la barre d'onglets n'est
/// montrée que s'il y a au moins 2 onglets à afficher.
/// En base : table `rubricTabs` (supprimé avec sa template ; le supprimer
/// supprime ses catégories).
class RubricTab {
  String id;
  /// Template de rubrique qui le contient.
  String parentTemplate;
  String name;
  /// Position dans la barre d'onglets : la plus petite valeur est à gauche.
  double zOrder;

  RubricTab({
    required this.id,
    required this.parentTemplate,
    required this.name,
    required this.zOrder,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentTemplate": parentTemplate,
      "name": name,
      "zOrder": zOrder,
    };
  }

  static RubricTab fromMap(Map<String, dynamic> data) {
    return RubricTab(
      id: data["id"],
      parentTemplate: data["parentTemplate"],
      name: data["name"],
      zOrder: (data["zOrder"] as num).toDouble(),
    );
  }
}
