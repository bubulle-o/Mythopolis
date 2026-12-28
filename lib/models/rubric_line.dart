import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_grid.dart';

/// Une ligne d'une catégorie de rubrique, telle qu'elle s'affiche :
/// - RubricFieldLine : un champ seul sur sa ligne ;
/// - RubricGridLine : une grille, avec le champ de chaque case.
/// (Pas en base telle quelle : construite par RubricTemplateService.getLines
/// d'après les tables rubricFields et rubricGrids.)
sealed class RubricLine {}

/// Un champ seul sur sa ligne.
class RubricFieldLine extends RubricLine {
  final RubricField field;
  RubricFieldLine(this.field);
}

/// Une grille : [cells] a autant de places que de colonnes ; null = case
/// vide.
class RubricGridLine extends RubricLine {
  final RubricGrid grid;
  final List<RubricField?> cells;
  RubricGridLine(this.grid, this.cells);

  /// Les champs de la grille (cases vides sautées), de gauche à droite.
  List<RubricField> get fields => cells.whereType<RubricField>().toList();
}

/// Les lignes d'une catégorie, de haut en bas (pour enregistrer un ordre).
typedef RubricCategoryLines = ({String categoryId, List<RubricLine> lines});
