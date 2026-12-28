import 'package:mythopolis/services/database_helper.dart';

/// Date de « dernière modification » des dossiers, notes, fiches et
/// cartes (colonne lastModified, en millisecondes depuis 1970).
/// Sert au tri « Dernière modification » des dossiers.
class LastModified {
  LastModified._();

  /// Maintenant, au format de la colonne.
  static int now() => DateTime.now().millisecondsSinceEpoch;

  /// Met la date de l'élément [id] de [table] à maintenant. Appelé à
  /// l'ouverture d'une note, d'une fiche ou d'une carte (lecture ou
  /// édition). Une erreur ici n'empêche jamais d'ouvrir l'élément.
  static Future<void> touch(String table, String id) async {
    try {
      final db = await DatabaseHelper().database;
      await db.update(table, {'lastModified': now()}, where: 'id = ?', whereArgs: [id]);
    } catch (_) {
      // Tri seulement : pas grave si la date n'est pas mise à jour
    }
  }
}
