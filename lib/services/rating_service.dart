import 'package:flutter/services.dart';
import 'package:mythopolis/models/rating.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:sqflite/sqflite.dart';

/// Service des modèles de jauges (table `ratings`).
///
/// Deux sortes de jauges dans la même table (voir Rating) :
/// - PRÉDÉFINIES : recopiées depuis les fichiers de lib/graphism/rating/
///   par [syncBuiltInRatings] ;
/// - PERSONNALISÉES : créées par l'utilisateur (images dans
///   user_graphism/rating, voir UserGraphism.saveRating).
class RatingService {

  static final RatingService _instance = RatingService._internal();
  factory RatingService() => _instance;
  RatingService._internal();

  static const String _folder = 'lib/graphism/rating/';

  /// Couleur par défaut des jauges prédéfinies (aperçu, premier choix).
  static const String defaultColor = 'jaune';

  // La synchronisation ne se fait qu'une fois par lancement de l'appli
  Future<void>? _syncDone;


  //////////////////////////////////////////////////////
  //              JAUGES PRÉDÉFINIES                  //
  //////////////////////////////////////////////////////

  /// Recopie les jauges prédéfinies dans la table (une seule fois par
  /// lancement ; les appels suivants attendent le même résultat).
  Future<void> syncBuiltInRatings() => _syncDone ??= _sync();

  /// Lit les fichiers et insère/met à jour une ligne par jauge à colorier
  /// (voir Rating). Nom des fichiers : `<nom>_<état>.png`, avec l'état
  ///   - full  : le fond de l'icône pleine ;
  ///   - line  : le contour de l'icône pleine ;
  ///   - empty : l'icône vide.
  /// Ex. star_full.png + star_line.png + star_empty.png → jauge "star".
  /// Nom en plusieurs mots : séparés par des "_" (round_star_full.png →
  /// jauge "round star") ; c'est le DERNIER "_" qui sépare l'état.
  /// L'id est fixe ("builtin_round_star") : relancer ne crée pas de doublon.
  /// Une jauge dont le fichier disparaît n'est PAS supprimée de la table,
  /// sinon les zones qui l'utilisent seraient supprimées en cascade.
  Future<void> _sync() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final Set<String> assets =
        manifest.listAssets().where((a) => a.startsWith(_folder)).toSet();

    final db = await DatabaseHelper().database;
    final Batch batch = db.batch();

    for (final String fullPath in assets) {
      final String fileName = fullPath.substring(_folder.length);

      // On part du fichier "full" ; les deux autres doivent exister.
      // "round_star_full.png" → base "round_star"
      if (!fileName.endsWith('_full.png')) continue;
      final String base = fileName.substring(0, fileName.length - '_full.png'.length);
      if (base.isEmpty) continue;

      final String outlinePath = '$_folder${base}_line.png';
      final String emptyPath = '$_folder${base}_empty.png';
      // Il manque une des 3 images : ignorée
      if (!assets.contains(outlinePath) || !assets.contains(emptyPath)) continue;

      final Rating rating = Rating(
        id: 'builtin_$base',
        // Nom affiché : les "_" deviennent des espaces ("round star")
        name: base.replaceAll('_', ' '),
        color: null,
        emptyPath: emptyPath,
        fullPath: fullPath, // le fond
        outlinePath: outlinePath,
        isBuiltIn: true,
      );
      // ATTENTION : surtout PAS « insert … replace ». Pour SQLite,
      // remplacer = SUPPRIMER l'ancienne ligne puis en insérer une neuve,
      // et la suppression efface en cascade toutes les jauges posées avec
      // cette jauge (templates et fiches) à chaque lancement.
      // Donc : 1. on l'ajoute si elle n'existe pas encore (sinon rien) ;
      batch.insert('ratings', rating.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore);
      // 2. on met à jour la ligne existante, SANS la supprimer.
      batch.update('ratings', rating.toMap(),
          where: 'id = ?', whereArgs: [rating.id]);
    }
    await batch.commit(noResult: true);
  }


  //////////////////////////////////////////////////////
  //                    LECTURE                       //
  //////////////////////////////////////////////////////

  /// Toutes les jauges, triées par type puis couleur.
  Future<List<Rating>> getAllRatings() async {
    await syncBuiltInRatings();
    final db = await DatabaseHelper().database;
    final maps = await db.rawQuery('SELECT * FROM ratings ORDER BY name, color');
    return maps.map((data) => Rating.fromMap(data)).toList();
  }

  /// Charge une jauge par son ID. Lève une exception si introuvable.
  Future<Rating> loadRating(String id) async {
    await syncBuiltInRatings();
    final db = await DatabaseHelper().database;
    final maps = await db.rawQuery('SELECT * FROM ratings WHERE id = ?', [id]);
    if (maps.isEmpty) throw Exception("Cette jauge n'existe plus.");
    return Rating.fromMap(maps.first);
  }
}
