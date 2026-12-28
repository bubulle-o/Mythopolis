/// Un modèle de jauge : une image "pleine" et une image "vide".
///
/// Deux sortes de jauges :
/// - jauges prédéfinies, À COLORIER : déduites des fichiers de
///   lib/graphism/rating/, 3 images en nuances de gris
///   (`<nom>_full.png` = fond, `<nom>_line.png` = contour,
///   `<nom>_empty.png` = vide), id fixe `builtin_<nom>`, images lues dans
///   les assets. Les couleurs sont choisies dans chaque jauge posée
///   (voir RatingZone) ;
/// - jauges personnalisées : créées par l'utilisateur, une seule couleur
///   ([color] null), images copiées dans le dossier de l'appli.
/// [color] ne sert plus qu'aux anciennes jauges (une image par couleur).
/// Pour les jauges à colorier : Pour elles : [fullPath] = le FOND, [emptyPath] =
///   l'image vide, [outlinePath] = le contour.
class Rating {
  String id;
  /// Nom du type (ex. "rond"). Toutes les couleurs d'un type ont le même.
  String name;
  /// Couleur (ex. "jaune"), ou null pour une jauge personnalisée ou à
  /// colorier.
  String? color;
  String emptyPath;
  String fullPath;
  /// Contour d'une jauge à colorier ; null pour les autres jauges.
  String? outlinePath;
  /// true : chemins d'assets (AssetImage) ; false : fichiers (FileImage).
  bool isBuiltIn;

  Rating({
    required this.id,
    required this.name,
    this.color,
    required this.emptyPath,
    required this.fullPath,
    this.outlinePath,
    required this.isBuiltIn,
  });

  /// Jauge à colorier (contour + fond coloriés par l'appli) ?
  bool get isTintable => outlinePath != null;

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "name": name,
      "color": color,
      "emptyPath": emptyPath,
      "fullPath": fullPath,
      "outlinePath": outlinePath,
      "isBuiltIn": isBuiltIn ? 1 : 0, // bool -> INTEGER
    };
  }

  static Rating fromMap(Map<String, dynamic> data) {
    return Rating(
      id: data["id"],
      name: data["name"],
      color: data["color"],
      emptyPath: data["emptyPath"],
      fullPath: data["fullPath"],
      outlinePath: data["outlinePath"],
      isBuiltIn: data["isBuiltIn"] == 1, // INTEGER -> bool
    );
  }
}
