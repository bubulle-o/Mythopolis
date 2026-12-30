import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/rating_service.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// Écrit le dossier « Tutoriel » et ses exemples dans la base, au premier
/// démarrage.
///
/// Son contenu est dans lib/graphism/tutorial/ : les images, et le fichier
/// tutoriel.json. C'est une COPIE du tutoriel corrigé dans l'appli : pour
/// chaque table de la base, ses lignes (table → liste de lignes).
///
/// Si une table de la base change (colonne renommée ou retirée), ce fichier
/// doit changer aussi : sinon le tutoriel n'est plus créé.
///
/// Dans l'appli, le tutoriel est en lecture seule (voir isTutorialId) : on ne
/// peut que le lire, le dupliquer et l'exporter. Il n'est écrit qu'UNE fois :
/// changer tutoriel.json ne change donc pas un tutoriel déjà créé (il faut
/// aussi une étape dans DatabaseHelper, comme pour le globe de sa carte).
class TutorialService {

  static final TutorialService _instance = TutorialService._internal();
  factory TutorialService() => _instance;
  TutorialService._internal();

  static const String _folder = 'lib/graphism/tutorial/';

  /// Une image, dans tutoriel.json : « tuto-image:photos/scene_dino.jpg »
  /// (1 = le dossier où l'appli range l'image, 2 = son nom).
  static final RegExp _image = RegExp(r'tuto-image:(\w+)/([\w.]+)');

  /// Les tables des objets du tutoriel. Le reste (notes, pages, mots…) est
  /// dans un dossier, une template, un dictionnaire…
  static const List<String> _tables = [
    'folders', 'timelines', 'calendars', 'dictionaries', 'templates', 'rubricTemplates',
  ];

  /// Crée le tutoriel, s'il n'en reste aucun objet dans la base.
  Future<void> createIfMissing() async {
    if (!await _exists()) await _create();
  }

  /// Vrai s'il reste au moins un objet du tutoriel.
  Future<bool> _exists() async {
    final db = await DatabaseHelper().database;
    for (final String table in _tables) {
      final rows = await db.query(table,
          columns: ['id'], where: 'instr(id, ?) > 0', whereArgs: [tutorialMark], limit: 1);
      if (rows.isNotEmpty) return true;
    }
    return false;
  }

  Future<void> _create() async {
    // Les jauges de l'appli doivent être dans la base (la fiche en a une)
    await RatingService().syncBuiltInRatings();

    final String file = await rootBundle.loadString('${_folder}tutoriel.json');

    // 1. Les images : copiées avec celles de l'utilisateur (cartes, notes…).
    //    [paths] : le repère « tuto-image:… » → le fichier copié
    final Map<String, String> paths = {};
    for (final RegExpMatch image in _image.allMatches(file)) {
      final String name = image[2]!;
      final bytes = (await rootBundle.load('$_folder$name')).buffer.asUint8List();
      paths[image[0]!] = await FileStore.save(bytes, image[1]!, name.split('.').last);
    }

    // 2. Les lignes. Une transaction : tout est écrit, ou rien du tout
    final Map<String, dynamic> tables = jsonDecode(file);
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      // Les liens entre les lignes sont vérifiés à la fin seulement :
      // l'ordre des tables dans le fichier n'a donc pas d'importance
      await txn.execute('PRAGMA defer_foreign_keys = ON');

      final Map<Object?, Object?> newIds = {}; // voir _insert
      for (final MapEntry(key: table, value: rows) in tables.entries) {
        for (final row in rows) {
          await _insert(txn, table, _fill(row, paths), newIds);
        }
      }
    });
  }

  /// La ligne [row], avec les vrais chemins des images et la date du jour.
  Map<String, Object?> _fill(Map<String, dynamic> row, Map<String, String> paths) => {
        for (final MapEntry(key: column, :value) in row.entries)
          column: switch (value) {
            _ when column == 'lastModified' => LastModified.now(),
            // Une colonne qui contient seulement une image
            String() when paths.containsKey(value) => paths[value],
            // Des images dans un texte (Delta JSON) : les « \ » du chemin
            // y sont doublés (jsonEncode le fait, et ajoute des guillemets
            // qu'on retire)
            String() => value.replaceAllMapped(_image, (image) {
                final String path = jsonEncode(paths[image[0]!]);
                return path.substring(1, path.length - 1);
              }),
            _ => value,
          },
      };

  /// Écrit une ligne. Trois cas à part, pour ne pas gêner ce que
  /// l'utilisateur a déjà dans sa base :
  /// - l'étiquette « Tutoriel » : si elle existe déjà (même nom, ou reste
  ///   d'un ancien tutoriel), on la garde ;
  /// - les participants et les lignes des scènes : leur id est un numéro
  ///   donné par la base, on lui en demande donc un nouveau.
  /// [newIds] : ancien id → nouvel id, pour les lignes qui les citent.
  Future<void> _insert(Transaction txn, String table, Map<String, Object?> row,
      Map<Object?, Object?> newIds) async {
    switch (table) {
      case 'tags':
        final same = await txn.query('tags',
            columns: ['id'],
            where: 'name = ? COLLATE NOCASE OR id = ?',
            whereArgs: [row['name'], row['id']]);
        if (same.isNotEmpty) {
          newIds[row['id']] = same.first['id'];
          return;
        }
      case 'objectTags':
        row['tagId'] = newIds[row['tagId']] ?? row['tagId'];
      case 'sceneParticipants':
        final Object? oldId = row.remove('id');
        newIds[oldId] = await txn.insert(table, row);
        return;
      case 'sceneParticipantLinks':
        row['participantId'] = newIds[row['participantId']];
      case 'sceneFields':
        row.remove('id');
    }
    // Une étiquette peut être restée sur un ancien objet supprimé
    await txn.insert(table, row,
        conflictAlgorithm: table == 'objectTags' ? ConflictAlgorithm.ignore : null);
  }
}
