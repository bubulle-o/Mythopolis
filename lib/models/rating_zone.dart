/// Disposition des icônes d'une jauge dans son cadre.
enum RatingLayout {
  line,   // une seule ligne
  rows,   // plusieurs lignes (rowCount)
  circle, // en cercle, départ en haut, sens horaire
}

/// Une jauge posée sur une page.
///
/// Comme les autres zones, position et taille du CADRE sont en fractions
/// de la page (0 → 1). [iconSize] est la LARGEUR d'une icône, en fraction
/// de la largeur de la page (la hauteur suit les proportions de l'image).
class RatingZone {
  String id;
  String parentPage;
  String ratingId;
  double width;        // largeur du cadre
  double height;       // hauteur du cadre
  double iconSize;     // largeur d'une icône
  double topLeftCornerX;
  double topLeftCornerY;
  int currentValue;    // valeur initiale = nombre d'icônes pleines
  int maxValue;        // nombre d'icônes (1 à 20)
  /// Fiche : icônes affichées (pleines + vides), parmi maxValue.
  /// null = toutes (cas de la template). Voir [visibleIcons].
  int? visibleCount;
  RatingLayout layout;
  int rowCount;        // nombre de lignes si layout == rows
  bool showEmpty;      // icônes vides visibles en lecture de fiche
  double zOrder;

  // ── Couleurs d'une jauge À COLORIER (ignorées pour les autres) ──
  // Couleurs ARGB en entier (ex. 0xFFFFC107), comme Color.toARGB32().
  // Choisies dans la template, modifiables ensuite dans chaque fiche.
  int fillColor;       // fond de l'icône pleine
  int outlineColor;    // contour de l'icône pleine
  int emptyColor;      // icône vide

  /// Couleurs d'une nouvelle jauge : fond jaune (ambre), contour noir,
  /// vide noir.
  static const int defaultFillColor = 0xFFFFC107;
  static const int defaultOutlineColor = 0xFF000000;
  static const int defaultEmptyColor = 0xFF000000;

  RatingZone({
    required this.id,
    required this.parentPage,
    required this.ratingId,
    required this.width,
    required this.height,
    required this.iconSize,
    required this.topLeftCornerX,
    required this.topLeftCornerY,
    required this.currentValue,
    required this.maxValue,
    this.visibleCount,
    required this.layout,
    required this.rowCount,
    required this.showEmpty,
    required this.zOrder,
    this.fillColor = defaultFillColor,
    this.outlineColor = defaultOutlineColor,
    this.emptyColor = defaultEmptyColor,
  });

  /// Nombre d'icônes réellement affichées (toujours entre 1 et maxValue).
  int get visibleIcons => (visibleCount ?? maxValue).clamp(1, maxValue);

  /// Copie de la jauge où seules les valeurs données changent.
  /// Ex. zone.copyWith(maxValue: 8) : même jauge, 8 icônes.
  RatingZone copyWith({
    double? width,
    double? height,
    double? iconSize,
    double? topLeftCornerX,
    double? topLeftCornerY,
    int? currentValue,
    int? maxValue,
    int? visibleCount,
    RatingLayout? layout,
    int? rowCount,
    bool? showEmpty,
    int? fillColor,
    int? outlineColor,
    int? emptyColor,
  }) {
    return RatingZone(
      id: id,
      parentPage: parentPage,
      ratingId: ratingId,
      width: width ?? this.width,
      height: height ?? this.height,
      iconSize: iconSize ?? this.iconSize,
      topLeftCornerX: topLeftCornerX ?? this.topLeftCornerX,
      topLeftCornerY: topLeftCornerY ?? this.topLeftCornerY,
      currentValue: currentValue ?? this.currentValue,
      maxValue: maxValue ?? this.maxValue,
      visibleCount: visibleCount ?? this.visibleCount,
      layout: layout ?? this.layout,
      rowCount: rowCount ?? this.rowCount,
      showEmpty: showEmpty ?? this.showEmpty,
      zOrder: zOrder,
      fillColor: fillColor ?? this.fillColor,
      outlineColor: outlineColor ?? this.outlineColor,
      emptyColor: emptyColor ?? this.emptyColor,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentPage": parentPage,
      "ratingId": ratingId,
      "width": width,
      "height": height,
      "iconSize": iconSize,
      "topLeftCornerX": topLeftCornerX,
      "topLeftCornerY": topLeftCornerY,
      "currentValue": currentValue,
      "maxValue": maxValue,
      "visibleCount": visibleCount,
      "layout": layout.name,          // enum -> TEXT ("line"…)
      "rowCount": rowCount,
      "showEmpty": showEmpty ? 1 : 0, // bool -> INTEGER
      "zOrder": zOrder,
      "fillColor": fillColor,
      "outlineColor": outlineColor,
      "emptyColor": emptyColor,
    };
  }

  static RatingZone fromMap(Map<String, dynamic> data) {
    return RatingZone(
      id: data["id"],
      parentPage: data["parentPage"],
      ratingId: data["ratingId"],
      width: data["width"],
      height: data["height"],
      iconSize: data["iconSize"],
      topLeftCornerX: data["topLeftCornerX"],
      topLeftCornerY: data["topLeftCornerY"],
      currentValue: data["currentValue"],
      maxValue: data["maxValue"],
      visibleCount: data["visibleCount"],
      // TEXT -> enum (valeur inconnue : une ligne)
      layout: RatingLayout.values.asNameMap()[data["layout"]] ?? RatingLayout.line,
      rowCount: data["rowCount"],
      showEmpty: data["showEmpty"] == 1, // INTEGER -> bool
      zOrder: data["zOrder"],
      fillColor: data["fillColor"],
      outlineColor: data["outlineColor"],
      emptyColor: data["emptyColor"],
    );
  }
}
