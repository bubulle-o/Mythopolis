import 'package:mythopolis/services/database_helper.dart';

//////////////////////////////////////////////////////
//            NOMS UNIQUES (PAS DE DOUBLON)          //
//////////////////////////////////////////////////////

/// Vérifie qu'un nom est utilisable, et le retourne nettoyé.
///
/// Règles (les mêmes pour dossiers, notes, fiches, cartes et templates) :
/// - les espaces au début et à la fin sont retirés (« Lieux  » → « Lieux ») ;
/// - le nom ne peut pas être vide ;
/// - il doit être unique parmi les objets du MÊME type ([table]) au même
///   endroit : même dossier parent ([parentFolder] ; null = la racine,
///   pour les dossiers). Un objet d'un autre type peut porter le même nom
///   (une note et une fiche « Lieux » dans le même dossier : accepté).
/// - [everywhere] : unique dans toute la table, sans tenir compte du
///   dossier (templates : ils ne sont rangés dans aucun dossier).
/// - les majuscules comptent : « Lieux » et « lieux » sont deux noms
///   différents.
/// - [exceptId] : l'objet qu'on renomme ou déplace, qui ne se gêne pas
///   lui-même (renommer « Lieux » en « Lieux » est accepté). En revanche,
///   le déplacer dans un dossier qui a déjà un « Lieux » est refusé.
///
/// Lève une exception avec un message lisible si le nom est vide ou pris.
Future<String> checkFreeName({
  required String table,
  required String name,
  String? parentFolder,
  bool everywhere = false,
  String? exceptId,
}) async {
  final String cleanName = name.trim();
  if (cleanName.isEmpty) throw Exception('Le nom est obligatoire.');

  // Objets du même type, au même endroit, qui ont déjà ce nom
  final db = await DatabaseHelper().database;
  final List<Map<String, Object?>> rows;
  if (everywhere) {
    rows = await db.rawQuery('SELECT id FROM $table WHERE name = ?', [cleanName]);
  } else if (parentFolder == null) {
    rows = await db.rawQuery(
        'SELECT id FROM $table WHERE name = ? AND parentFolder IS NULL', [cleanName]);
  } else {
    rows = await db.rawQuery(
        'SELECT id FROM $table WHERE name = ? AND parentFolder = ?', [cleanName, parentFolder]);
  }

  // L'objet lui-même ne compte pas
  if (rows.any((row) => row['id'] != exceptId)) {
    throw Exception('Ce nom est déjà pris ici : « $cleanName ».');
  }
  return cleanName;
}
