/// Une template de FICHE : un canevas (taille en pixels) et ses pages, où
/// l'on place librement des zones (texte, photo, jauge).
/// (À ne pas confondre avec la template de rubrique, voir RubricTemplate.)
/// En base : table `templates`.
class SheetTemplate {
  String id;
  String name;
  int canvasHeight;
  int canvasWidth;
  /// Couleur du canva de l'icône (ARGB en entier). Le chevalet, lui,
  /// garde toujours sa couleur.
  int canvasColor;

  /// Valeur par défaut d'une nouvelle template : canva blanc.
  static const int defaultCanvasColor = 0xFFFFFFFF;

  SheetTemplate({
    required this.id,
    required this.name,
    required this.canvasHeight,
    required this.canvasWidth,
    this.canvasColor = defaultCanvasColor,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "canvasHeight": canvasHeight,
      "canvasWidth": canvasWidth,
      "canvasColor": canvasColor,
    };
  }

  static SheetTemplate fromMap(Map<String, dynamic> data) {
    return SheetTemplate(
      id: data["id"],
      name: data["name"],
      canvasHeight: data["canvasHeight"],
      canvasWidth: data["canvasWidth"],
      canvasColor: (data["canvasColor"] as int?) ?? defaultCanvasColor,
    );
  }
}
