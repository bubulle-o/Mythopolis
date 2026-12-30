import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// Service des étiquettes :
/// - la liste commune des étiquettes (créer, renommer, supprimer) ;
/// - les étiquettes posées sur chaque objet (ajouter, retirer, lire).
///
/// Un « objet » est un dossier, une note, une fiche ou une carte, désigné
/// par son ID (« note_00012 »…).
class TagService {

  static final TagService _instance = TagService._internal();
  factory TagService() => _instance;
  TagService._internal();

  static const String _prefix = 'tag_';


  //////////////////////////////////////////////////////
  //                LISTE DES ÉTIQUETTES              //
  //////////////////////////////////////////////////////

  /// Toutes les étiquettes, de A à Z (sans tenir compte des majuscules ; même
  /// nom : la première créée d'abord).
  Future<List<Tag>> getAllTags() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('tags');
    return sortRows(rows).map(Tag.fromMap).toList();
  }

  /// Crée l'étiquette [name] de couleur [color] et la retourne. Refusée
  /// si le nom est vide, ou s'il existe déjà avec la même couleur (message
  /// d'erreur).
  Future<Tag> createTag(String name, int color) async {
    name = await _checkName(name, color);
    final db = await DatabaseHelper().database;
    final Tag tag = Tag(id: await _generateId(), name: name, color: color);
    await db.insert('tags', tag.toMap());
    return tag;
  }

  /// Change le nom et la couleur de l'étiquette [id] (mêmes règles qu'à la
  /// création).
  Future<void> updateTag(String id, String name, int color) async {
    name = await _checkName(name, color, exceptId: id);
    final db = await DatabaseHelper().database;
    await db.update('tags', {'name': name, 'color': color},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Nombre d'objets qui portent l'étiquette [id] (pour l'alerte de
  /// suppression).
  Future<int> countUses(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM objectTags WHERE tagId = ?', [id]);
    return rows.first['n'] as int;
  }

  /// Supprime l'étiquette [id] : elle disparaît aussi de tous les objets.
  Future<void> deleteTag(String id) async {
    final db = await DatabaseHelper().database;
    // (La cascade de la base le ferait aussi ; écrit en clair ici)
    await db.delete('objectTags', where: 'tagId = ?', whereArgs: [id]);
    await db.delete('tags', where: 'id = ?', whereArgs: [id]);
  }

  /// Nom nettoyé (espaces au bout retirés). Erreur s'il est vide, ou si une
  /// AUTRE étiquette que [exceptId] a déjà ce nom ET cette couleur : on ne
  /// pourrait pas les distinguer (majuscules ignorées : « pnj » et « PNJ »
  /// sont le même nom). Même nom, autre couleur : accepté.
  Future<String> _checkName(String name, int color, {String? exceptId}) async {
    final String clean = name.trim();
    if (clean.isEmpty) throw Exception("Le nom de l'étiquette est vide.");
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'tags',
      where: 'name = ? COLLATE NOCASE AND color = ? AND id != ?',
      whereArgs: [clean, color, exceptId ?? ''],
    );
    if (rows.isNotEmpty) throw Exception('« $clean » existe déjà avec cette couleur.');
    return clean;
  }

  /// Génère un ID unique incrémental au format « tag_00001 ».
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    final String? lastId = (await db.rawQuery('SELECT MAX(id) FROM tags $notTutorial'))
        .first['MAX(id)'] as String?;
    final int nextId =
        lastId == null ? 1 : int.parse(lastId.substring(_prefix.length)) + 1;
    return _prefix + nextId.toString().padLeft(5, '0');
  }


  //////////////////////////////////////////////////////
  //              ÉTIQUETTES D'UN OBJET               //
  //////////////////////////////////////////////////////

  /// Les étiquettes posées sur l'objet [objectId], de A à Z.
  Future<List<Tag>> tagsOf(String objectId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT tags.id, tags.name, tags.color FROM tags
      JOIN objectTags ON objectTags.tagId = tags.id
      WHERE objectTags.objectId = ?
    ''', [objectId]);
    return sortRows(rows).map(Tag.fromMap).toList();
  }

  /// Pose l'étiquette [tagId] sur l'objet [objectId] (rien si déjà posée).
  Future<void> addTagTo(String objectId, String tagId) async {
    final db = await DatabaseHelper().database;
    await db.insert(
      'objectTags',
      {'objectId': objectId, 'tagId': tagId},
      conflictAlgorithm: ConflictAlgorithm.ignore, // déjà posée : rien
    );
  }

  /// Retire l'étiquette [tagId] de l'objet [objectId].
  Future<void> removeTagFrom(String objectId, String tagId) async {
    final db = await DatabaseHelper().database;
    await db.delete(
      'objectTags',
      where: 'objectId = ? AND tagId = ?',
      whereArgs: [objectId, tagId],
    );
  }

  /// Duplication : pose sur la copie [toId] les mêmes étiquettes que
  /// l'original [fromId].
  Future<void> copyTags(String fromId, String toId) async {
    final db = await DatabaseHelper().database;
    // Une seule requête : chaque ligne de l'original, recopiée avec le
    // nouvel ID (OR IGNORE : déjà posée → rien)
    await db.rawInsert('''
      INSERT OR IGNORE INTO objectTags(objectId, tagId)
      SELECT ?, tagId FROM objectTags WHERE objectId = ?
    ''', [toId, fromId]);
  }

  /// Toutes les étiquettes de tous les objets, en une seule lecture :
  /// ID de l'objet → ses étiquettes (de A à Z). Un objet sans étiquette
  /// n'est pas dans le tableau. Sert à la recherche.
  Future<Map<String, List<Tag>>> tagsByObject() async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT objectTags.objectId, tags.id, tags.name, tags.color FROM objectTags
      JOIN tags ON tags.id = objectTags.tagId
    ''');
    final Map<String, List<Tag>> result = {};
    for (final row in sortRows(rows)) {
      final String objectId = row['objectId'] as String;
      // putIfAbsent : crée la liste de l'objet la 1re fois
      result.putIfAbsent(objectId, () => []).add(Tag.fromMap(row));
    }
    return result;
  }
}
