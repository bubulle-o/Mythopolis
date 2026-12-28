import 'package:mythopolis/utils/icon_textures.dart';

/// Une étiquette (« PNJ », « Ville », « Secret MJ »…). La liste des
/// étiquettes est commune à toute l'appli ; on en pose autant qu'on veut
/// sur un dossier, une note, une fiche ou une carte (table objectTags).
/// Elle s'affiche en pastille de sa couleur (voir TagPill).
class Tag {
  /// ID au format « tag_00001 ».
  final String id;

  /// Nom affiché.
  final String name;

  /// Couleur de la pastille : ARGB en entier, ou le nombre d'une texture
  /// (doré, marbre clair, marbre sombre : voir IconTextures).
  final int color;

  /// Couleur proposée pour une nouvelle étiquette : le doré.
  static final int defaultColor = IconTextures.gold.value;

  const Tag({required this.id, required this.name, required this.color});

  /// Ligne de la table tags → étiquette.
  factory Tag.fromMap(Map<String, Object?> map) => Tag(
        id: map['id'] as String,
        name: map['name'] as String,
        color: map['color'] as int,
      );

  /// Étiquette → ligne de la table tags.
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'color': color};
}
