import 'dart:convert';

import 'package:mythopolis/utils/enum.dart';

/// Un TABLEAU d'une catégorie de rubrique (appelé « grille » dans le
/// code et la base, son ancien nom) : des colonnes côte à côte, chacune
/// avec un champ (ou rien) qui donne son libellé et son type. Il se
/// range parmi les champs simples de sa catégorie, comme un champ.
/// Ses LIGNES sont propres à chaque rubrique (voir RubricRow) : on en
/// ajoute autant qu'on veut dans l'édition de la rubrique.
/// Les champs du tableau le désignent par leur gridId et leur numéro de
/// colonne (cell, voir RubricField).
/// En base : table `rubricGrids` (supprimée avec sa catégorie, et ses
/// champs avec elle).
class RubricGrid {
  /// Nombre de colonnes minimal.
  static const int minColumns = 2;

  /// Nombre de colonnes maximal selon la largeur de la carte : 2 par
  /// part (1/3 → 4, 1/2 → 6, 2/3 → 8, pleine → 12).
  static int maxColumnsFor(RubricCardWidth width) => width.parts * 2;

  /// Largeur minimale d'une case, en part de la ligne (quand on règle les
  /// largeurs en glissant un trait).
  static const double minWidth = 0.08;

  String id;
  /// Catégorie qui la contient.
  String parentCategory;
  /// Nombre de colonnes (de minColumns à maxColumnsFor la carte).
  int columns;
  /// Largeur de chaque case, en part de la ligne (total = 1).
  /// Null = toutes les cases ont la même largeur.
  List<double>? widths;
  /// Position dans la catégorie, parmi les champs simples (la plus petite
  /// valeur est en haut).
  double zOrder;

  RubricGrid({
    required this.id,
    required this.parentCategory,
    required this.columns,
    this.widths,
    required this.zOrder,
  });

  /// La largeur de chaque case, en part de la ligne : celles réglées, ou
  /// des cases égales (pas de réglage, ou réglage qui ne correspond plus
  /// au nombre de cases).
  List<double> get cellWidths {
    final List<double>? set = widths;
    if (set != null && set.length == columns) return set;
    return List.filled(columns, 1 / columns);
  }

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentCategory": parentCategory,
      "columns": columns,
      "widths": widths == null ? null : jsonEncode(widths),
      "zOrder": zOrder,
    };
  }

  static RubricGrid fromMap(Map<String, dynamic> data) {
    final String? widths = data["widths"];
    return RubricGrid(
      id: data["id"],
      parentCategory: data["parentCategory"],
      columns: data["columns"],
      widths: widths == null
          ? null
          : [for (final w in jsonDecode(widths) as List) (w as num).toDouble()],
      zOrder: (data["zOrder"] as num).toDouble(),
    );
  }
}
