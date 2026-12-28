/// Un choix d'une zone « Menu déroulant » : un texte ET/OU une image (au
/// moins l'un des deux). L'image s'affiche au-dessus du texte.
/// En base : table `zoneChoices` (supprimé avec sa zone).
///
/// Différence avec les rubriques (RubricChoice) : une fiche est une COPIE
/// de sa template, donc chaque zone a ses propres choix. Le choix fait
/// dans la fiche est simplement celui dont [isSelected] est vrai.
class ZoneChoice {
  String id;
  /// La zone menu déroulant qui le propose.
  String parentZone;
  /// Texte du choix (null = image seule).
  String? label;
  /// Image du choix, recadrée en carré (stockage partagé, voir FileStore).
  /// Null = texte seul.
  String? imagePath;
  /// true : c'est le choix affiché (un seul au plus par zone).
  bool isSelected;
  /// Position dans la liste : la plus petite valeur est en haut.
  double zOrder;

  ZoneChoice({
    required this.id,
    required this.parentZone,
    this.label,
    this.imagePath,
    this.isSelected = false,
    required this.zOrder,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentZone": parentZone,
      "label": label,
      "imagePath": imagePath,
      "isSelected": isSelected ? 1 : 0, // bool -> INTEGER
      "zOrder": zOrder,
    };
  }

  static ZoneChoice fromMap(Map<String, dynamic> data) {
    return ZoneChoice(
      id: data["id"],
      parentZone: data["parentZone"],
      label: data["label"],
      imagePath: data["imagePath"],
      isSelected: data["isSelected"] == 1, // INTEGER -> bool
      zOrder: (data["zOrder"] as num).toDouble(),
    );
  }
}


/// Un menu déroulant posé sur une page (template ou fiche).
///
/// Comme les autres zones, position et taille du cadre sont en fractions
/// de la page (0 → 1). [textSize] est en pixels de la page.
class ChoiceZone {
  String id;
  String parentPage;
  double width;
  double height;
  double topLeftCornerX;
  double topLeftCornerY;
  double textSize;
  int textColor; // couleur ARGB en entier, comme Color.toARGB32()
  double zOrder;

  /// Ses choix, de haut en bas. Pas dans cette table : lus à part dans
  /// `zoneChoices` (voir ChoiceZoneService).
  List<ZoneChoice> choices;

  /// Taille du texte : valeur de départ et limites.
  static const double defaultTextSize = 40;
  static const double minTextSize = 8;
  static const double maxTextSize = 200;

  /// Couleur du texte de départ : noir.
  static const int defaultTextColor = 0xFF000000;

  ChoiceZone({
    required this.id,
    required this.parentPage,
    required this.width,
    required this.height,
    required this.topLeftCornerX,
    required this.topLeftCornerY,
    this.textSize = defaultTextSize,
    this.textColor = defaultTextColor,
    required this.zOrder,
    this.choices = const [],
  });

  /// Le choix fait dans la fiche (null = vide).
  ZoneChoice? get selectedChoice =>
      choices.where((choice) => choice.isSelected).firstOrNull;

  /// Copie de la zone où seules les valeurs données changent.
  ChoiceZone copyWith({
    double? width,
    double? height,
    double? topLeftCornerX,
    double? topLeftCornerY,
    double? textSize,
    int? textColor,
  }) {
    return ChoiceZone(
      id: id,
      parentPage: parentPage,
      width: width ?? this.width,
      height: height ?? this.height,
      topLeftCornerX: topLeftCornerX ?? this.topLeftCornerX,
      topLeftCornerY: topLeftCornerY ?? this.topLeftCornerY,
      textSize: textSize ?? this.textSize,
      textColor: textColor ?? this.textColor,
      zOrder: zOrder,
      choices: choices,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentPage": parentPage,
      "width": width,
      "height": height,
      "topLeftCornerX": topLeftCornerX,
      "topLeftCornerY": topLeftCornerY,
      "textSize": textSize,
      "textColor": textColor,
      "zOrder": zOrder,
    };
  }

  static ChoiceZone fromMap(Map<String, dynamic> data, List<ZoneChoice> choices) {
    return ChoiceZone(
      id: data["id"],
      parentPage: data["parentPage"],
      width: (data["width"] as num).toDouble(),
      height: (data["height"] as num).toDouble(),
      topLeftCornerX: (data["topLeftCornerX"] as num).toDouble(),
      topLeftCornerY: (data["topLeftCornerY"] as num).toDouble(),
      textSize: (data["textSize"] as num).toDouble(),
      textColor: data["textColor"],
      zOrder: (data["zOrder"] as num).toDouble(),
      choices: choices,
    );
  }
}
