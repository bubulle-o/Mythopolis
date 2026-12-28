import 'package:mythopolis/models/rubric_choice.dart';
import 'package:mythopolis/utils/enum.dart';

/// Un champ d'une catégorie de rubrique : un libellé à gauche (« Âge : »)
/// et la case à remplir à droite, selon son [type]. Il est soit sur sa
/// propre ligne, soit dans une case d'une grille ([gridId], [cell]).
/// Un champ court (nombre) peut s'afficher en TUILE ([style]) et avoir une
/// « petite valeur » sous sa valeur ([small]).
/// En base : table `rubricFields` (supprimé avec sa catégorie ; ses
/// valeurs dans les rubriques sont alors supprimées aussi).
class RubricField {
  String id;
  /// Catégorie qui le contient.
  String parentCategory;
  /// Texte affiché à gauche de la case (ex. « Âge »).
  String label;
  RubricFieldType type;
  /// Unité affichée après un nombre (ex. « ans »). Null = pas d'unité.
  /// Ne sert que pour le type nombre.
  String? unit;
  /// Position dans la catégorie : la plus petite valeur est en haut.
  /// (Champ dans une grille : c'est la place de la GRILLE qui compte.)
  double zOrder;
  /// Grille qui le contient (voir RubricGrid). Null = ligne simple.
  String? gridId;
  /// Case de la grille (0 = la plus à gauche). Null hors grille.
  int? cell;
  /// Ligne ou tuile (tuile : seulement pour un type court).
  RubricFieldStyle style;
  /// Petite valeur : le champ auquel celle-ci est accrochée. Null = champ
  /// normal.
  String? parentField;
  /// Champ photo : forme de la photo (chemin, comme PhotoZone.shapePath).
  /// Null = la forme par défaut ([defaultShape]).
  String? shapePath;
  /// Champ photo : largeur de la photo, en px (la hauteur suit la forme).
  /// Null = [defaultPhotoWidth]. Plus étroite si la place manque.
  int? photoWidth;

  /// Forme par défaut d'une photo : le carré aux coins arrondis.
  static const String defaultShape = 'lib/graphism/photo_zone/square.png';
  /// Largeur par défaut d'une photo, et ses limites (en px).
  static const int defaultPhotoWidth = 150;
  static const int minPhotoWidth = 40;
  static const int maxPhotoWidth = 1000;

  /// Jauge : y, le maximum (entier). Null = [defaultGaugeMax].
  int? gaugeMax;

  /// Maximum par défaut d'une jauge, et ses limites.
  static const int defaultGaugeMax = 10;
  static const int minGaugeMax = 1;
  static const int maxGaugeMax = 999999;

  /// Le maximum de la jauge (celui par défaut si aucun n'est choisi).
  int get gaugeMaxValue => gaugeMax ?? defaultGaugeMax;

  /// Date : le calendrier où l'on choisit la date. Null = aucun (il a été
  /// supprimé depuis, ou le champ vient d'un fichier importé).
  String? calendarId;

  /// Date : le nom de ce calendrier. Pas en base dans cette ligne : rempli
  /// au chargement (voir RubricTemplateService.getLines).
  String? calendarName;

  /// La forme de la photo (celle par défaut si aucune n'est choisie).
  String get photoShape => shapePath ?? defaultShape;

  /// La largeur de la photo (celle par défaut si aucune n'est choisie).
  int get photoWidthPx => photoWidth ?? defaultPhotoWidth;

  /// La petite valeur de ce champ (un autre champ, de type nombre ou texte
  /// simple), null s'il n'en a pas. Pas en base dans cette ligne :
  /// remplie au chargement (voir RubricTemplateService.getLines).
  RubricField? small;

  /// Menu déroulant : ses choix, de haut en bas. Pas en base dans cette
  /// ligne (table rubricChoices) : remplis au chargement (voir
  /// RubricTemplateService.getLines).
  List<RubricChoice> choices = [];

  /// Le choix [id] de ce menu déroulant (null s'il n'existe pas).
  RubricChoice? choiceById(String? id) {
    for (final RubricChoice choice in choices) {
      if (choice.id == id) return choice;
    }
    return null;
  }

  RubricField({
    required this.id,
    required this.parentCategory,
    required this.label,
    required this.type,
    this.unit,
    required this.zOrder,
    this.gridId,
    this.cell,
    this.style = RubricFieldStyle.line,
    this.parentField,
    this.shapePath,
    this.photoWidth,
    this.gaugeMax,
    this.calendarId,
    this.small,
  });

  /// S'affiche-t-il en tuile ? Style « Tuile », et seulement pour un type
  /// court (voir RubricFieldType.canBeTile : un champ passé à un autre
  /// type garde son style en base, mais s'affiche en ligne).
  bool get isTile => type.canBeTile && style == RubricFieldStyle.tile;

  /// La petite valeur, seulement si ce champ peut en avoir une (un champ
  /// passé de nombre à texte garde la sienne en base, mais ne l'affiche
  /// plus).
  RubricField? get shownSmall => type.canHaveSmall ? small : null;

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentCategory": parentCategory,
      "label": label,
      "type": type.name, // ex. "text"
      "unit": unit,
      "zOrder": zOrder,
      "gridId": gridId,
      "cell": cell,
      "style": style.name, // ex. "tile"
      "parentField": parentField,
      "shapePath": shapePath,
      "photoWidth": photoWidth,
      "gaugeMax": gaugeMax,
      "calendarId": calendarId,
    };
  }

  static RubricField fromMap(Map<String, dynamic> data) {
    return RubricField(
      id: data["id"],
      parentCategory: data["parentCategory"],
      label: data["label"],
      // Type inconnu (ex. ancien « shortText » / « longText » venu d'un
      // fichier importé) : texte
      type: RubricFieldType.values.asNameMap()[data["type"]] ?? RubricFieldType.text,
      unit: data["unit"],
      zOrder: (data["zOrder"] as num).toDouble(),
      gridId: data["gridId"],
      cell: data["cell"],
      // Style inconnu (ex. ancien « auto » venu d'un fichier importé) : ligne
      style: RubricFieldStyle.values.asNameMap()[data["style"]] ?? RubricFieldStyle.line,
      parentField: data["parentField"],
      shapePath: data["shapePath"],
      photoWidth: data["photoWidth"],
      gaugeMax: data["gaugeMax"],
      calendarId: data["calendarId"],
    );
  }
}
