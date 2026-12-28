/// Une ligne d'un tableau (voir RubricGrid) dans UNE rubrique : chaque
/// rubrique a ses propres lignes, qu'on ajoute, supprime et déplace dans
/// l'édition de la rubrique.
/// Les valeurs de ses cases sont dans rubricValues, avec son id (rowId).
/// En base : table `rubricRows` (supprimée avec sa rubrique ou avec son
/// tableau).
class RubricRow {
  String id;
  /// Rubrique à laquelle elle appartient.
  String rubricId;
  /// Tableau (RubricGrid) dont elle est une ligne.
  String gridId;
  /// Position dans le tableau : la plus petite valeur est en haut.
  double zOrder;

  RubricRow({
    required this.id,
    required this.rubricId,
    required this.gridId,
    required this.zOrder,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "rubricId": rubricId,
      "gridId": gridId,
      "zOrder": zOrder,
    };
  }

  static RubricRow fromMap(Map<String, dynamic> data) {
    return RubricRow(
      id: data["id"],
      rubricId: data["rubricId"],
      gridId: data["gridId"],
      zOrder: (data["zOrder"] as num).toDouble(),
    );
  }
}
