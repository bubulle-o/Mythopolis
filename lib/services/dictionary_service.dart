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
/// dictionnaire, et un mot ne peut pas être deux fois dans le même
/// dictionnaire (majuscules ignorées : « Elfe » = « elfe »). Le même mot
/// peut être dans deux dictionnaires différents.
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
        where: 'parentDictionary = ?', whereArgs: [dictionaryId]);
    return rows.map(DictionaryWord.fromMap).toList()
      ..sort((a, b) => compareText(a.name, b.name));
  }

  /// Tous les mots de tous les dictionnaires, de A à Z (sert à la fenêtre
  /// de choix d'un mot et à la recherche de l'accueil).
  Future<List<DictionaryWord>> getAllWords() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('dictionaryWords');
    return rows.map(DictionaryWord.fromMap).toList()
      ..sort((a, b) => compareText(a.name, b.name));
  }

  /// Le mot [id]. Erreur s'il n'existe plus.
  Future<DictionaryWord> loadWord(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('dictionaryWords', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Ce mot n'existe plus.");
    return DictionaryWord.fromMap(rows.first);
  }

  /// Ajoute le mot [draft] (mot, définition, et les champs facultatifs)
  /// au dictionnaire [dictionaryId]. Refusé si le mot est vide ou déjà
  /// dans ce dictionnaire.
  Future<DictionaryWord> createWord(String dictionaryId, WordDraft draft) async {
    final String name = await _checkWordName(dictionaryId, draft.name);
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
  Future<void> updateWord(DictionaryWord word, WordDraft draft) async {
    final String name = await _checkWordName(word.parentDictionary, draft.name, exceptId: word.id);
    final db = await DatabaseHelper().database;
    await db.update(
      'dictionaryWords',
      {
        'name': name,
        'definition': draft.definition,
        'pronunciation': draft.pronunciation,
        'wordType': draft.wordType,
        'gender': draft.gender?.code,
      },
      where: 'id = ?',
      whereArgs: [word.id],
    );
  }

  /// Supprime le mot [id]. Là où il était placé, il redevient du texte
  /// simple et son repère ✦ disparaît (voir LinkCleaner).
  Future<void> deleteWord(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('dictionaryWords', where: 'id = ?', whereArgs: [id]);
    await LinkCleaner.removeDeadLinks();
  }

  /// Mot nettoyé (espaces au bout retirés). Erreur s'il est vide, ou déjà
  /// dans le dictionnaire [dictionaryId] (sous un autre ID que [exceptId]).
  Future<String> _checkWordName(String dictionaryId, String name, {String? exceptId}) async {
    final String clean = name.trim();
    if (clean.isEmpty) throw Exception('Le mot est vide.');
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'dictionaryWords',
      where: 'parentDictionary = ? AND name = ? COLLATE NOCASE AND id != ?',
      whereArgs: [dictionaryId, clean, exceptId ?? ''],
    );
    if (rows.isNotEmpty) throw Exception('« $clean » est déjà dans ce dictionnaire.');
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
