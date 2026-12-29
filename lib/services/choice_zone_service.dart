import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/choice_zone.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/rubric_template_service.dart' show ChoiceImage;
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// Service responsable des menus déroulants posés sur une page (table
/// `choiceZones`) et de leurs choix (table `zoneChoices`).
class ChoiceZoneService {

  static final ChoiceZoneService _instance = ChoiceZoneService._internal();
  factory ChoiceZoneService() => _instance;
  ChoiceZoneService._internal();

  static const String _zonePrefix = "choiceZone_";
  static const String _choicePrefix = "zoneChoice_";

  /// Côté (en px) de l'image enregistrée d'un choix. Plus grand que pour
  /// les rubriques (96) : sur une page, le cadre peut être grand.
  static const int choiceImagePixels = 512;

  static const String _emptyChoice = "Un choix a besoin d'un texte ou d'une image.";


  //////////////////////////////////////////////////////
  //                    LES ZONES                     //
  //////////////////////////////////////////////////////

  /// Crée un menu déroulant (sans choix) sur une page, retourne son ID.
  /// [zone.id] et [zone.zOrder] sont ignorés : calculés ici.
  Future<String> addChoiceZone(ChoiceZone zone) async {
    final db = await DatabaseHelper().database;
    zone.id = _formatId(_zonePrefix, await _nextNumber(db, 'choiceZones', _zonePrefix));
    // Au-dessus des menus déroulants existants de la page
    zone.zOrder = await _nextZOrder(db, 'choiceZones', 'parentPage', zone.parentPage);
    await db.insert('choiceZones', zone.toMap());
    return zone.id;
  }

  /// Enregistre la position, la taille et le style de [zone] (pas ses
  /// choix, qui ont leurs propres méthodes plus bas).
  Future<void> updateChoiceZone(ChoiceZone zone) async {
    final db = await DatabaseHelper().database;
    await db.update('choiceZones', zone.toMap(), where: 'id = ?', whereArgs: [zone.id]);
  }

  /// Supprime un menu déroulant et ses choix (cascade), puis libère les
  /// images qui ne servent plus ailleurs.
  Future<void> deleteChoiceZone(String id) async {
    final db = await DatabaseHelper().database;
    final List<ZoneChoice> choices = await _getChoices(id); // AVANT la cascade
    await db.delete('choiceZones', where: 'id = ?', whereArgs: [id]);
    await FileStore.releaseAllIfUnused(choices.map((choice) => choice.imagePath));
  }

  /// Les menus déroulants d'une page, dans l'ordre d'empilement, avec
  /// leurs choix.
  Future<List<ChoiceZone>> getChoiceZonesFromPage(String pageId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('choiceZones',
        where: 'parentPage = ?', whereArgs: [pageId], orderBy: 'zOrder ASC');
    return [
      for (final row in rows)
        ChoiceZone.fromMap(row, await _getChoices(row['id'] as String)),
    ];
  }


  //////////////////////////////////////////////////////
  //                    LES CHOIX                     //
  //////////////////////////////////////////////////////

  /// Les choix d'une zone, de haut en bas.
  Future<List<ZoneChoice>> _getChoices(String zoneId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('zoneChoices',
        where: 'parentZone = ?', whereArgs: [zoneId], orderBy: 'zOrder ASC');
    return rows.map(ZoneChoice.fromMap).toList();
  }

  /// Ajoute un choix tout en bas de la liste. Lève une exception s'il n'a
  /// ni texte ni image.
  Future<void> addChoice(String zoneId, {required String label, ChoiceImage? image}) async {
    final db = await DatabaseHelper().database;
    final String cleanLabel = label.trim();
    if (cleanLabel.isEmpty && image == null) throw Exception(_emptyChoice);

    final String? imagePath = image == null ? null : await _saveImage(image);
    await db.insert('zoneChoices', ZoneChoice(
      id: _formatId(_choicePrefix, await _nextNumber(db, 'zoneChoices', _choicePrefix)),
      parentZone: zoneId,
      label: cleanLabel.isEmpty ? null : cleanLabel,
      imagePath: imagePath,
      zOrder: await _nextZOrder(db, 'zoneChoices', 'parentZone', zoneId),
    ).toMap());
  }

  /// Modifie un choix : son texte, et son image ([newImage] la remplace,
  /// [removeImage] la retire, sinon elle est gardée).
  Future<void> updateChoice(ZoneChoice choice,
      {required String label, ChoiceImage? newImage, bool removeImage = false}) async {
    final db = await DatabaseHelper().database;
    final String cleanLabel = label.trim();
    final bool keepsImage = !removeImage && choice.imagePath != null;
    if (cleanLabel.isEmpty && newImage == null && !keepsImage) throw Exception(_emptyChoice);

    final String? imagePath = newImage != null
        ? await _saveImage(newImage)
        : (removeImage ? null : choice.imagePath);
    await db.update(
      'zoneChoices',
      {'label': cleanLabel.isEmpty ? null : cleanLabel, 'imagePath': imagePath},
      where: 'id = ?',
      whereArgs: [choice.id],
    );
    // L'ancienne image n'est supprimée que si plus personne ne l'utilise
    if (imagePath != choice.imagePath) await FileStore.releaseIfUnused(choice.imagePath);
  }

  /// Supprime un choix et libère son image.
  Future<void> deleteChoice(ZoneChoice choice) async {
    final db = await DatabaseHelper().database;
    await db.delete('zoneChoices', where: 'id = ?', whereArgs: [choice.id]);
    await FileStore.releaseIfUnused(choice.imagePath);
  }

  /// Enregistre un nouvel ordre des choix ([choiceIds] de haut en bas).
  Future<void> saveChoiceOrder(List<String> choiceIds) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (int i = 0; i < choiceIds.length; i++) {
        await txn.update('zoneChoices', {'zOrder': i.toDouble()},
            where: 'id = ?', whereArgs: [choiceIds[i]]);
      }
    });
  }

  /// Fiche : [choiceId] devient LE choix de la zone (null = vide).
  Future<void> selectChoice(String zoneId, String? choiceId) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      // 1. Plus aucun choix sélectionné…
      await txn.update('zoneChoices', {'isSelected': 0},
          where: 'parentZone = ?', whereArgs: [zoneId]);
      // 2. …puis seulement celui demandé
      if (choiceId != null) {
        await txn.update('zoneChoices', {'isSelected': 1},
            where: 'id = ? AND parentZone = ?', whereArgs: [choiceId, zoneId]);
      }
    });
  }

  /// Copie tous les choix de la zone [fromZone] vers la zone [toZone].
  /// Appelé quand une zone est copiée (page copiée, zone dupliquée), dans
  /// la même transaction. Les images sont partagées, pas recopiées.
  static Future<void> copyChoices(Transaction txn, String fromZone, String toZone) async {
    final rows = await txn.query('zoneChoices',
        where: 'parentZone = ?', whereArgs: [fromZone], orderBy: 'zOrder ASC');
    int next = await _nextNumber(txn, 'zoneChoices', _choicePrefix);
    for (final row in rows) {
      await txn.insert('zoneChoices', {
        ...row,
        'id': _formatId(_choicePrefix, next++),
        'parentZone': toZone,
      });
    }
  }


  //////////////////////////////////////////////////////
  //                     OUTILS                       //
  //////////////////////////////////////////////////////

  /// Recadre l'image choisie en carré, la compresse et l'enregistre dans
  /// le stockage partagé. Retourne son chemin.
  Future<String> _saveImage(ChoiceImage image) async {
    final Uint8List bytes = await File(image.sourcePath).readAsBytes();
    // Dans un autre fil (isolate) : l'appli ne se fige pas
    final EncodedImage? encoded = await Isolate.run(
        () => processImage(bytes, image.crop, choiceImagePixels, choiceImagePixels));
    if (encoded == null) throw Exception("Impossible de lire l'image sélectionnée.");
    return FileStore.save(encoded.bytes, FileStore.photosFolder, encoded.extension);
  }

  /// ID au format "choiceZone_00000001".
  static String _formatId(String prefix, int number) =>
      prefix + number.toString().padLeft(8, '0');

  /// Prochain numéro d'ID libre de [table] (1 si elle est vide).
  static Future<int> _nextNumber(DatabaseExecutor db, String table, String prefix) async {
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS id FROM $table $notTutorial')).first['id'] as String?;
    return lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
  }

  /// zOrder juste après le dernier élément de même parent.
  static Future<double> _nextZOrder(
      DatabaseExecutor db, String table, String parentColumn, String parentId) async {
    final num? last = (await db.rawQuery(
      'SELECT MAX(zOrder) AS z FROM $table WHERE $parentColumn = ?', [parentId],
    )).first['z'] as num?;
    return last == null ? 0 : last.toDouble() + 1;
  }
}
