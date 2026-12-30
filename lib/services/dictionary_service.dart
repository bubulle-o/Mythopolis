import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

/// Service des dictionnaires et de leurs mots :
/// - les dictionnaires (créer, renommer, colorier, supprimer) ;
/// - les mots d'un dictionnaire (créer, modifier, supprimer, lire).
///
/// Noms : un dictionnaire ne peut pas porter le nom d'un autre
/// dictionnaire. Un mot, lui, peut avoir PLUSIEURS DÉFINITIONS : une ligne
/// de la table par définition, avec le même mot (majuscules ignorées :
/// « Elfe » = « elfe »), numérotées dans l'ordre d'ajout (elfe₁, elfe₂).
/// L'écran prévient quand un mot existe déjà (voir [findWord]).
class DictionaryService {

  static final DictionaryService _instance = DictionaryService._internal();
  factory DictionaryService() => _instance;
  DictionaryService._internal();

  static const String _dictionaryPrefix = 'dictionary_';
  static const String _wordPrefix = 'word_';


  //////////////////////////////////////////////////////
  //                  DICTIONNAIRES                   //
  //////////////////////////////////////////////////////

  /// Tous les dictionnaires, de A à Z (sans tenir compte des majuscules
  /// ni des accents).
  Future<List<Dictionary>> getAllDictionaries() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('dictionaries');
    return rows.map(Dictionary.fromMap).toList()
      ..sort((a, b) => compareText(a.name, b.name));
  }

  /// Le dictionnaire [id]. Erreur s'il n'existe plus.
  Future<Dictionary> loadDictionary(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('dictionaries', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Ce dictionnaire n'existe plus.");
    return Dictionary.fromMap(rows.first);
  }

  /// Crée le dictionnaire [name] (plume de la couleur par défaut) et le
  /// retourne. Refusé si le nom est vide ou déjà pris.
  Future<Dictionary> createDictionary(String name) async {
    name = await _checkDictionaryName(name);
    final db = await DatabaseHelper().database;
    final Dictionary dictionary = Dictionary(
      id: await _generateId('dictionaries', _dictionaryPrefix),
      name: name,
    );
    await db.insert('dictionaries', dictionary.toMap());
    return dictionary;
  }

  /// Renomme le dictionnaire [id] (mêmes règles qu'à la création).
  Future<void> renameDictionary(String id, String name) async {
    name = await _checkDictionaryName(name, exceptId: id);
    final db = await DatabaseHelper().database;
    await db.update('dictionaries', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  /// Change la couleur de la plume de l'icône du dictionnaire [id].
  Future<void> setColor(String id, int color) async {
    final db = await DatabaseHelper().database;
    await db.update('dictionaries', {'color': color}, where: 'id = ?', whereArgs: [id]);
  }

  /// Supprime le dictionnaire [id] et tous ses mots. Les mots placés dans
  /// les textes redeviennent du texte simple (voir LinkCleaner).
  Future<void> deleteDictionary(String id) async {
    final db = await DatabaseHelper().database;
    // (La cascade de la base le ferait aussi ; écrit en clair ici)
    await db.delete('dictionaryWords', where: 'parentDictionary = ?', whereArgs: [id]);
    await db.delete('dictionaries', where: 'id = ?', whereArgs: [id]);
    await LinkCleaner.removeDeadLinks();
  }

  /// Nom nettoyé (espaces au bout retirés). Erreur s'il est vide, ou déjà
  /// pris par un AUTRE dictionnaire que [exceptId].
  Future<String> _checkDictionaryName(String name, {String? exceptId}) async {
    final String clean = name.trim();
    if (clean.isEmpty) throw Exception('Le nom du dictionnaire est vide.');
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'dictionaries',
      where: 'name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [clean, exceptId ?? ''],
    );
    if (rows.isNotEmpty) throw Exception('Le dictionnaire « $clean » existe déjà.');
    return clean;
  }


  //////////////////////////////////////////////////////
  //                      MOTS                        //
  //////////////////////////////////////////////////////

  /// Les mots du dictionnaire [dictionaryId], de A à Z (sans tenir compte
  /// des majuscules ni des accents : « écureuil » est avec les « e »).
  Future<List<DictionaryWord>> getWords(String dictionaryId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('dictionaryWords',
        where: 'parentDictionary = ?', whereArgs: [dictionaryId], orderBy: 'id');
    return _numberedAndSorted(rows);
  }

  /// Lignes de la base (dans l'ordre des IDs, donc d'ajout) → mots de A à Z,
  /// avec le numéro des définitions de ceux qui en ont plusieurs (elles se
  /// suivent toujours dans la liste).
  List<DictionaryWord> _numberedAndSorted(List<Map<String, Object?>> rows) {
    // Même dictionnaire et même mot, majuscules ignorées
    String keyOf(Map<String, Object?> row) =>
        '${row['parentDictionary']} ${(row['name'] as String).toLowerCase()}';

    // 1. Combien de fois chaque mot est là
    final Map<String, int> totals = {};
    for (final row in rows) {
      totals.update(keyOf(row), (total) => total + 1, ifAbsent: () => 1);
    }
    // 2. Les numéros : seulement s'il y est au moins deux fois
    final Map<String, int> seen = {};
    final List<DictionaryWord> words = [
      for (final row in rows)
        DictionaryWord.fromMap(
          row,
          definitionNumber: totals[keyOf(row)] == 1
              ? null
              : seen.update(keyOf(row), (n) => n + 1, ifAbsent: () => 1),
        ),
    ];
    // 3. De A à Z, sans les accents ; puis avec (« cote » et « côte » ne se
    //    mélangent pas) ; puis par dictionnaire, et dans l'ordre d'ajout
    return words
      ..sort((a, b) {
        final int byName = compareText(a.name, b.name);
        if (byName != 0) return byName;
        final int byAccents = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        if (byAccents != 0) return byAccents;
        final int byDictionary = a.parentDictionary.compareTo(b.parentDictionary);
        return byDictionary != 0 ? byDictionary : a.id.compareTo(b.id);
      });
  }

  /// Tous les mots de tous les dictionnaires, de A à Z (sert à la fenêtre
  /// de choix d'un mot et à la recherche de l'accueil).
  Future<List<DictionaryWord>> getAllWords() async {
    final db = await DatabaseHelper().database;
    return _numberedAndSorted(await db.query('dictionaryWords', orderBy: 'id'));
  }

  /// Le mot [id]. Erreur s'il n'existe plus.
  Future<DictionaryWord> loadWord(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('dictionaryWords',
        columns: ['parentDictionary'], where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Ce mot n'existe plus.");
    // Lu avec tout son dictionnaire, pour connaître le numéro de sa
    // définition
    final words = await getWords(rows.first['parentDictionary'] as String);
    return words.firstWhere((word) => word.id == id);
  }

  /// Le mot [name] du dictionnaire [dictionaryId] (sa 1re définition), ou
  /// null s'il n'y est pas (majuscules et espaces au bout ignorés).
  Future<DictionaryWord?> findWord(String dictionaryId, String name) async =>
      (await getWords(dictionaryId)).where((word) => _isSameWord(word.name, name)).firstOrNull;

  /// « Elfe » et « elfe  » : le même mot.
  bool _isSameWord(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

  /// Ajoute le mot [draft] (mot, définition, et les champs facultatifs)
  /// au dictionnaire [dictionaryId]. Refusé si le mot est vide. S'il y est
  /// déjà, c'est une définition de plus, écrite avec les mêmes majuscules.
  Future<DictionaryWord> createWord(String dictionaryId, WordDraft draft) async {
    final String cleanName = _checkWordName(draft.name);
    final String name = (await findWord(dictionaryId, cleanName))?.name ?? cleanName;
    final db = await DatabaseHelper().database;
    final DictionaryWord word = DictionaryWord(
      id: await _generateId('dictionaryWords', _wordPrefix),
      parentDictionary: dictionaryId,
      name: name,
      definition: draft.definition,
      pronunciation: draft.pronunciation,
      wordType: draft.wordType,
      gender: draft.gender,
    );
    await db.insert('dictionaryWords', word.toMap());
    return word;
  }

  /// Remplace tout le contenu du mot [word] par [draft] (mêmes règles
  /// qu'à la création). Les textes qui le citent gardent leur texte à eux
  /// (ex. « elfes ») : seule la fenêtre de définition change.
  ///
  /// Si le mot lui-même change et qu'il a plusieurs définitions, elles
  /// changent toutes de mot : elles restent ensemble.
  Future<void> updateWord(DictionaryWord word, WordDraft draft) async {
    String name = _checkWordName(draft.name);
    final List<DictionaryWord> words = await getWords(word.parentDictionary);
    // Il devient un AUTRE mot, déjà là : mêmes majuscules que lui
    if (!_isSameWord(word.name, name)) {
      name = words.where((other) => _isSameWord(other.name, name)).firstOrNull?.name ?? name;
    }

    final db = await DatabaseHelper().database;
    // Tout ou rien : le mot ne peut pas être changé à moitié
    await db.transaction((txn) async {
      // 1. Le mot, dans toutes ses définitions
      for (final DictionaryWord other in words) {
        if (!_isSameWord(other.name, word.name)) continue;
        await txn.update('dictionaryWords', {'name': name},
            where: 'id = ?', whereArgs: [other.id]);
      }
      // 2. Le reste, seulement dans celle qu'on modifie
      await txn.update(
        'dictionaryWords',
        {
          'definition': draft.definition,
          'pronunciation': draft.pronunciation,
          'wordType': draft.wordType,
          'gender': draft.gender?.code,
        },
        where: 'id = ?',
        whereArgs: [word.id],
      );
    });
  }

  /// Supprime le mot [id]. Là où il était placé, il redevient du texte
  /// simple et son repère ✦ disparaît (voir LinkCleaner).
  Future<void> deleteWord(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('dictionaryWords', where: 'id = ?', whereArgs: [id]);
    await LinkCleaner.removeDeadLinks();
  }

  /// Mot nettoyé (espaces au bout retirés). Erreur s'il est vide.
  String _checkWordName(String name) {
    final String clean = name.trim();
    if (clean.isEmpty) throw Exception('Le mot est vide.');
    return clean;
  }


  //////////////////////////////////////////////////////
  //                      OUTILS                      //
  //////////////////////////////////////////////////////

  /// Génère un ID unique incrémental au format « prefix00001 » pour la
  /// table [table] (le plus grand numéro + 1).
  Future<String> _generateId(String table, String prefix) async {
    final db = await DatabaseHelper().database;
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS last FROM $table $notTutorial')).first['last'] as String?;
    final int nextId = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
    return prefix + nextId.toString().padLeft(5, '0');
  }
}
