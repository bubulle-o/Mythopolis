import 'package:mythopolis/services/choice_zone_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// Déplacement d'une zone dans l'ordre d'empilement de son type.
enum ZoneMove {
  forward,  // avancer d'un niveau
  backward, // reculer d'un niveau
  front,    // premier plan (tout devant)
  back,     // arrière-plan (tout derrière)
}

/// Change l'ordre d'empilement (zOrder) des zones, et les duplique.
///
/// Chaque type de zone a SON propre ordre (les photos entre elles, les
/// textes entre eux, les jauges entre elles, les menus déroulants entre
/// eux) : on ne compare une zone qu'aux zones de la même table et de la
/// même page.
/// Les quatre tables ont les mêmes colonnes de position (topLeftCornerX/Y,
/// width, height, zOrder) : un seul code sert aux quatre.
class ZoneOrderService {

  static final ZoneOrderService _instance = ZoneOrderService._internal();
  factory ZoneOrderService() => _instance;
  ZoneOrderService._internal();

  /// Déplace la zone [zoneId] de la table [table] ("textZones",
  /// "photoZones", "ratingZones" ou "choiceZones"), puis renumérote toutes les zones
  /// de sa page 0, 1, 2… dans une transaction.
  Future<void> move({
    required String table,
    required String zoneId,
    required ZoneMove move,
  }) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      // Page de la zone
      final rows = await txn.rawQuery(
          'SELECT parentPage FROM $table WHERE id = ?', [zoneId]);
      if (rows.isEmpty) return;
      final String pageId = rows.first['parentPage'] as String;

      // Zones de la même page, de la plus en arrière à la plus en avant
      final List<String> ids = (await txn.rawQuery(
        'SELECT id FROM $table WHERE parentPage = ? ORDER BY zOrder ASC',
        [pageId],
      )).map((row) => row['id'] as String).toList();

      // Nouvelle position dans la liste (bornée aux extrémités)
      final int index = ids.indexOf(zoneId);
      final int newIndex = switch (move) {
        ZoneMove.forward => index + 1,
        ZoneMove.backward => index - 1,
        ZoneMove.front => ids.length - 1,
        ZoneMove.back => 0,
      }.clamp(0, ids.length - 1);
      if (newIndex == index) return; // déjà au bout

      ids.removeAt(index);
      ids.insert(newIndex, zoneId);

      // zOrder = position dans la liste
      final Batch batch = txn.batch();
      for (int i = 0; i < ids.length; i++) {
        batch.update(table, {'zOrder': i.toDouble()},
            where: 'id = ?', whereArgs: [ids[i]]);
      }
      await batch.commit(noResult: true);
    });
  }

  /// Duplique la zone [zoneId] de la table [table] (IDs "[prefix]00000001")
  /// sur la même page : mêmes valeurs, décalée de [offset] (fraction de la
  /// page, vers le bas à droite) sans sortir de la page, au premier plan de
  /// son type. Retourne l'ID de la copie.
  ///
  /// Une photo déjà choisie n'est pas copiée (photoPath vidé) : la
  /// duplication sert dans la template, où les zones n'ont pas de photo.
  Future<String> duplicate({
    required String table,
    required String prefix,
    required String zoneId,
    double offset = 0.02,
  }) async {
    final db = await DatabaseHelper().database;
    return db.transaction((txn) async {
      final rows = await txn.rawQuery('SELECT * FROM $table WHERE id = ?', [zoneId]);
      if (rows.isEmpty) throw Exception('Zone introuvable');
      final Map<String, Object?> copy = Map.of(rows.first);

      // Nouvel ID : le numéro suivant le plus grand de la table
      final String? lastId = (await txn.rawQuery('SELECT MAX(id) FROM $table $notTutorial'))
          .first['MAX(id)'] as String?;
      final int next = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
      final String newId = prefix + next.toString().padLeft(8, '0');

      // Décalage, en gardant la zone entière dans la page
      final double width = (copy['width'] as num).toDouble();
      final double height = (copy['height'] as num).toDouble();
      final double x = (copy['topLeftCornerX'] as num).toDouble() + offset;
      final double y = (copy['topLeftCornerY'] as num).toDouble() + offset;

      // Premier plan : au-dessus des zones du même type sur la page
      final num? maxZ = (await txn.rawQuery(
        'SELECT MAX(zOrder) FROM $table WHERE parentPage = ?',
        [copy['parentPage']],
      )).first['MAX(zOrder)'] as num?;

      copy
        ..['id'] = newId
        ..['topLeftCornerX'] = x.clamp(0.0, (1 - width).clamp(0.0, 1.0))
        ..['topLeftCornerY'] = y.clamp(0.0, (1 - height).clamp(0.0, 1.0))
        ..['zOrder'] = (maxZ ?? 0) + 1;
      if (copy.containsKey('photoPath')) copy['photoPath'] = null;

      await txn.insert(table, copy);
      // Menu déroulant : ses choix sont copiés avec lui
      if (table == 'choiceZones') await ChoiceZoneService.copyChoices(txn, zoneId, newId);
      return newId;
    });
  }
}
