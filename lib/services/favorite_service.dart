import 'package:mythopolis/services/database_helper.dart';
import 'package:sqflite/sqflite.dart';

//////////////////////////////////////////////////////
//                     FAVORIS                      //
//////////////////////////////////////////////////////

/// Les favoris : la liste des IDs des objets marqués d'une étoile (table
/// favorites). Seulement ce qui se range dans un dossier : dossiers, notes,
/// fiches, rubriques, cartes et scènes.
///
/// À l'accueil, ils sont montrés dans un FAUX dossier « Favoris »
/// ([folderId]) : il n'existe pas dans la base, et les objets restent rangés
/// dans leur vrai dossier. Quand un écran demande le contenu du dossier
/// [folderId], les services répondent avec les favoris (voir [inFolder]).
class FavoriteService {

  static final FavoriteService _instance = FavoriteService._internal();
  factory FavoriteService() => _instance;
  FavoriteService._internal();

  /// L'ID du faux dossier. (Les vrais s'appellent « folder_00001 »… : aucun
  /// risque de confusion.)
  static const String folderId = 'favorites';

  /// La condition SQL « est dans le dossier [parentFolder] », et ses valeurs.
  /// Commune aux services des dossiers, notes, fiches, rubriques, cartes et
  /// scènes.
  static ({String where, List<Object?> args}) inFolder(String parentFolder) =>
      parentFolder == folderId
          ? (where: 'id IN (SELECT objectId FROM favorites)', args: const [])
          : (where: 'parentFolder = ?', args: [parentFolder]);

  /// Vrai si l'objet [objectId] est dans les favoris.
  Future<bool> isFavorite(String objectId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('favorites', where: 'objectId = ?', whereArgs: [objectId]);
    return rows.isNotEmpty;
  }

  /// Ajoute l'objet [objectId] aux favoris, ou l'en retire.
  Future<void> setFavorite(String objectId, bool favorite) async {
    final db = await DatabaseHelper().database;
    if (favorite) {
      await db.insert('favorites', {'objectId': objectId},
          conflictAlgorithm: ConflictAlgorithm.ignore); // déjà dedans : rien
    } else {
      await db.delete('favorites', where: 'objectId = ?', whereArgs: [objectId]);
    }
  }
}
