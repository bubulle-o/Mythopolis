import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/export_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/folder_service.dart';
import 'package:mythopolis/services/rating_service.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/utils/dictionary_links.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';


/// Une catégorie de template de rubrique, telle que comparée à l'import :
/// son id, son nom (avec son onglet, la largeur de sa carte et sa
/// présentation), ses grilles dans l'ordre (id + « signature » = nombre
/// de cases, largeurs) et ses champs dans l'ordre (id + « signature » =
/// libellé, type, unité, style, grille et case ; puis les petites
/// valeurs). Voir ImportService._matchRubricTemplates.
typedef _CategoryShape = ({
  String id,
  String name,
  List<({String id, String signature})> grids,
  List<({String id, String signature})> fields,
});

/// Toute une template de rubrique, telle que comparée à l'import : ses
/// onglets dans l'ordre (id + nom), puis ses catégories (onglet par
/// onglet, de haut en bas).
typedef _TemplateShape = ({
  List<({String id, String name})> tabs,
  List<_CategoryShape> categories,
});

//////////////////////////////////////////////////////
//              IMPORT (FICHIER .mytho)             //
//////////////////////////////////////////////////////

/// Relit un fichier `.mytho` (voir ExportService) et ajoute son contenu
/// là où l'on se trouve.
///
/// Étapes :
/// 1. **Nouveaux ids** : une table « ancien id → nouvel id » pour chaque
///    objet du fichier (dossiers, notes, fiches, pages, zones…).
/// 2. **Liens** : chaque lien vers un autre objet (dossier parent, page
///    d'une fiche, lien interne dans un texte…) prend le nouvel id. Un
///    lien interne vers un objet qui n'est PAS dans le fichier est retiré
///    (le texte reste). Une fiche n'a plus de template.
/// 3. **Noms** : l'objet de départ prend un nom libre à son arrivée
///    (« Royaume » déjà pris → « Royaume 2 », « Royaume 3 »…). Pareil
///    pour les designs perso et les jauges perso, en « rayures (2) ».
///    Templates de rubrique venues avec des rubriques : une template d'ici
///    de même nom et de même structure est réutilisée ; sinon la template
///    du fichier est ajoutée (« nom 2 » si le nom est pris).
/// 4. **Images** : copiées dans le dossier de l'appli (une image déjà
///    présente n'est pas copiée deux fois, voir FileStore).
/// 5. **Rangement** : l'objet de départ va dans le dossier [destination].
///    À l'accueil (null) : un dossier ou une template y va directement ;
///    une note, une fiche ou une carte va dans le dossier « Import » de
///    l'accueil (créé s'il n'existe pas). Une template (de fiche ou de
///    rubrique) va toujours dans la liste des templates ; un dictionnaire,
///    dans l'onglet « Dictionnaires » de l'accueil. Dictionnaires venus
///    avec d'autres objets : fusionnés avec un dictionnaire d'ici de même
///    nom (voir _matchDictionaries).
/// La date de dernière modification est celle de l'import.
class ImportService {
  /// Nom du dossier de l'accueil qui reçoit les notes, fiches et cartes
  /// importées seules.
  static const String homeImportFolder = 'Import';

  /// Début de l'id et nombre de chiffres de chaque table
  /// (ex. « folder_00012 », « textZone_00000034 »).
  static const Map<String, (String, int)> _idFormats = {
    'folders': ('folder_', 5),
    'notes': ('note_', 5),
    'sheets': ('sheet_', 5),
    'templates': ('template_', 5),
    'rubricTemplates': ('rubricTemplate_', 5),
    'rubricTabs': ('rubricTab_', 5),
    'rubricCategories': ('rubricCategory_', 5),
    'rubricGrids': ('rubricGrid_', 5),
    'rubricFields': ('rubricField_', 5),
    'rubrics': ('rubric_', 5),
    'rubricRows': ('rubricRow_', 5),
    'maps': ('map_', 5),
    'pins': ('pin_', 5),
    'pages': ('page_', 5),
    'textZones': ('textZone_', 8),
    'photoZones': ('photoZone_', 8),
    'ratingZones': ('ratingZone_', 8),
    'choiceZones': ('choiceZone_', 8),
    'zoneChoices': ('zoneChoice_', 8),
    'dictionaries': ('dictionary_', 5),
    'dictionaryWords': ('word_', 5),
  };

  /// Ordre d'ajout dans la base : un objet après celui dont il dépend
  /// (les clés étrangères sont vérifiées).
  static const List<String> _insertOrder = [
    'dictionaries', 'dictionaryWords',
    'templates', 'rubricTemplates', 'rubricTabs', 'rubricCategories', 'rubricGrids', 'rubricFields',
    'folders', 'notes', 'sheets', 'rubrics', 'maps',
    'pages', 'textZones', 'photoZones', 'ratingZones', 'choiceZones', 'zoneChoices',
    'pins', 'rubricRows', 'rubricValues',
  ];

  /// Tables dont les objets sont rangés dans un dossier (parentFolder) et
  /// ont une date de dernière modification.
  static const Set<String> _inFolder = {'folders', 'notes', 'sheets', 'rubrics', 'maps'};

  // ── État d'un import (remis à zéro à chaque fichier) ──
  late Map<String, Uint8List> _entries;      // fichiers du ZIP
  final Map<String, String> _newIds = {};    // ancien id → nouvel id
  final Map<String, String?> _newFiles = {}; // chemin dans le ZIP → chemin sur le disque
  final Map<ObjectKind, Map<String, String>> _newDesigns = {}; // ancien nom → nouveau

  // ── Ajouts à annuler si l'import échoue (voir importFile) ──
  final List<File> _addedDesignFiles = []; // images des designs et formes perso copiées
  final List<String> _addedRatingIds = [];  // jauges perso ajoutées
  bool _objectsAdded = false; // true dès que les objets sont dans la base


  /// Importe le fichier .mytho [bytes] dans le dossier [destination]
  /// (null = accueil). Retourne le nom final de l'objet importé.
  ///
  /// Si l'import échoue, les designs et jauges perso déjà copiés depuis le
  /// fichier sont retirés : rien ne reste de l'import raté. (Les images
  /// partagées copiées, elles, partent au ménage du démarrage.)
  Future<String> importFile(Uint8List bytes, String? destination) async {
    _addedDesignFiles.clear();
    _addedRatingIds.clear();
    _objectsAdded = false;
    try {
      return await _runImport(bytes, destination);
    } catch (_) {
      // Objets déjà ajoutés : l'import a réussi, on ne retire rien
      if (!_objectsAdded) await _undoGraphism();
      rethrow; // l'erreur est affichée à l'utilisateur comme avant
    }
  }

  /// Retire les designs et jauges perso ajoutés par un import raté.
  Future<void> _undoGraphism() async {
    try {
      for (final File file in _addedDesignFiles) {
        if (await file.exists()) await file.delete();
      }
      for (final String id in _addedRatingIds) {
        // Supprime la ligne ET ses images (aucune zone ne l'utilise encore)
        await UserGraphism.deleteRating(await RatingService().loadRating(id));
      }
      // Les menus ne proposent plus ces designs
      await IconCatalog.load();
      UserGraphism.refreshImages();
    } catch (_) {
      // Retrait au mieux : on garde l'erreur d'origine pour l'utilisateur
    }
  }

  /// L'import lui-même (voir importFile).
  Future<String> _runImport(Uint8List bytes, String? destination) async {
    _newIds.clear();
    _newFiles.clear();
    _newDesigns.clear();

    // ── Lecture du ZIP (dans un autre fil : l'appli ne se fige pas) ──
    try {
      _entries = await Isolate.run(() => {
            for (final ArchiveFile file in ZipDecoder().decodeBytes(bytes).files)
              if (file.isFile) file.name: file.content,
          });
    } catch (_) {
      throw Exception("Ce fichier n'est pas un fichier .mytho valide.");
    }
    final Map<String, Object?> manifest = _readJson('manifest.json');
    if (manifest['format'] != 'mythopolis') {
      throw Exception("Ce fichier n'est pas un fichier .mytho valide.");
    }
    if ((manifest['formatVersion'] as int? ?? 0) > ExportService.formatVersion) {
      throw Exception('Ce fichier vient d\'une version plus récente de '
          'Mythopolis : mets l\'appli à jour pour l\'ouvrir.');
    }
    final Map<String, Object?> root = (manifest['root'] as Map).cast<String, Object?>();
    final String rootTable = root['table'] as String;
    final String rootId = root['id'] as String;

    // Les lignes, table par table
    final Map<String, Object?> data = _readJson('data.json');
    final Map<String, List<Map<String, Object?>>> tables = {
      for (final MapEntry entry in (data['tables'] as Map).entries)
        entry.key as String: [
          for (final Object? row in entry.value as List)
            Map<String, Object?>.from(row as Map),
        ],
    };

    final Database db = await DatabaseHelper().database;

    // Fichier d'avant les onglets : chaque template reçoit son onglet
    // « Général » avec toutes ses catégories (comme la mise à jour de la base)
    _addMissingTabs(tables);

    // Champs Date : les calendriers ne sont pas (encore) dans les fichiers
    // exportés. Le champ arrive sans calendrier, et ses dates sont retirées
    // (elles seraient fausses dans un autre calendrier)
    final Set<Object?> dateFields = {
      for (final row in tables['rubricFields'] ?? const <Map<String, Object?>>[])
        if (row['type'] == 'date') row['id'],
    };
    for (final row in tables['rubricFields'] ?? const <Map<String, Object?>>[]) {
      row['calendarId'] = null;
    }
    tables['rubricValues']?.removeWhere((row) => dateFields.contains(row['fieldId']));

    // ── Où va l'objet de départ ──
    String? parent = destination;
    // (Un dictionnaire n'est jamais dans un dossier : onglet de l'accueil)
    if (parent == null &&
        rootTable != 'folders' &&
        rootTable != 'templates' &&
        rootTable != 'rubricTemplates' &&
        rootTable != 'dictionaries') {
      // Note, fiche ou carte à l'accueil : dans le dossier « Import »
      parent = await _homeImportFolder(db);
    }

    // ── 0. Templates de rubrique venues AVEC des rubriques : réutilisées
    //    si une template identique existe déjà ici (voir
    //    _matchRubricTemplates). Une template exportée seule, elle, arrive
    //    toujours comme une nouvelle template. ──
    if (rootTable != 'rubricTemplates') await _matchRubricTemplates(db, tables);

    // ── 0 bis. Dictionnaires venus AVEC d'autres objets : fusionnés avec
    //    un dictionnaire d'ici de même nom (voir _matchDictionaries). Un
    //    dictionnaire exporté seul arrive toujours comme un nouveau. ──
    await _matchDictionaries(db, tables, rootTable == 'dictionaries' ? rootId : null);

    // Les petites valeurs (parentField) sont ajoutées APRÈS les champs
    // auxquels elles sont accrochées (la base le vérifie)
    final List<Map<String, Object?>>? rubricFields = tables['rubricFields'];
    if (rubricFields != null) {
      tables['rubricFields'] = [
        ...rubricFields.where((row) => row['parentField'] == null),
        ...rubricFields.where((row) => row['parentField'] != null),
      ];
    }

    // ── 1. Nouveaux ids ──
    for (final MapEntry<String, (String, int)> format in _idFormats.entries) {
      final List<Map<String, Object?>> rows = tables[format.key] ?? [];
      if (rows.isEmpty) continue;
      int next = await _nextNumber(db, format.key, format.value.$1);
      for (final row in rows) {
        _newIds[row['id'] as String] =
            format.value.$1 + (next++).toString().padLeft(format.value.$2, '0');
      }
    }

    // ── 2. Designs perso, jauges perso, formes perso (renommés si besoin) ──
    await _importDesigns(manifest);
    final Map<String, String> newRatings = await _importRatings(db, tables['ratings'] ?? []);
    final String fallbackRating = await _fallbackRating(db);

    // ── 3. Nom libre pour l'objet de départ ──
    final Map<String, Object?> rootRow =
        tables[rootTable]!.firstWhere((row) => row['id'] == rootId);
    final String rootName =
        await _freeName(db, rootTable, rootRow['name'] as String, parent);

    // ── 4. Lignes transformées, puis ajoutées à la base ──
    final int now = DateTime.now().millisecondsSinceEpoch;
    final Map<String, List<Map<String, Object?>>> ready = {};
    for (final String table in _insertOrder) {
      final List<Map<String, Object?>> rows = [];
      for (final Map<String, Object?> row in tables[table] ?? []) {
        rows.add(await _prepareRow(
          table,
          row,
          isRoot: table == rootTable && row['id'] == rootId,
          rootName: rootName,
          parent: parent,
          now: now,
          newRatings: newRatings,
          fallbackRating: fallbackRating,
        ));
      }
      ready[table] = rows;
    }

    // Tout ou rien : en cas d'erreur, rien n'est ajouté à la base
    await db.transaction((txn) async {
      for (final String table in _insertOrder) {
        final Set<String> columns = await _columnsOf(txn, table);
        for (final Map<String, Object?> row in ready[table]!) {
          // Seulement les colonnes qui existent ici (fichier d'une autre
          // version de l'appli)
          row.removeWhere((column, _) => !columns.contains(column));
          await txn.insert(table, row);
        }
      }
    });
    _objectsAdded = true; // à partir d'ici, plus rien à annuler

    // Les nouveaux designs apparaissent dans les menus
    await IconCatalog.load();
    UserGraphism.refreshImages();
    return rootName;
  }


  //////////////////////////////////////////////////////
  //              UNE LIGNE À AJOUTER                 //
  //////////////////////////////////////////////////////

  /// Prépare une ligne du fichier pour la base : nouveaux ids, liens,
  /// chemins d'images, nom et rangement de l'objet de départ.
  Future<Map<String, Object?>> _prepareRow(
    String table,
    Map<String, Object?> row, {
    required bool isRoot,
    required String rootName,
    required String? parent,
    required int now,
    required Map<String, String> newRatings,
    required String fallbackRating,
  }) async {
    row['id'] = _newIds[row['id']];

    // Objet de départ : son nom libre, rangé à destination
    if (isRoot) {
      row['name'] = rootName;
      if (_inFolder.contains(table)) row['parentFolder'] = parent;
    } else if (_inFolder.contains(table)) {
      row['parentFolder'] = _newIds[row['parentFolder']];
    }
    if (_inFolder.contains(table)) row['lastModified'] = now;

    // Design d'icône renommé (si un design du même nom existait déjà)
    final ObjectKind? kind = _kindOfTable[table];
    if (kind != null && row['iconDesign'] is String) {
      row['iconDesign'] = _newDesigns[kind]?[row['iconDesign']] ?? row['iconDesign'];
    }

    switch (table) {
      case 'notes':
        row['bannerPath'] = await _importFile(row['bannerPath'] as String?);
        row['bannerOriginalPath'] = await _importFile(row['bannerOriginalPath'] as String?);
        row['content'] = await _fixQuill(row['content'] as String?);
      case 'sheets':
        // Importée sans sa template
        row['templateId'] = null;
      case 'maps':
        row['imagePath'] = await _importFile(row['imagePath'] as String?);
      case 'pages':
        row['parentSheet'] = _newIds[row['parentSheet']];
        row['parentTemplate'] = _newIds[row['parentTemplate']];
        row['backgroundPath'] = await _importFile(row['backgroundPath'] as String?);
      case 'textZones':
        row['parentPage'] = _newIds[row['parentPage']];
        row['content'] = await _fixQuill(row['content'] as String?);
        row['placeholder'] = await _fixQuill(row['placeholder'] as String?);
      case 'photoZones':
        row['parentPage'] = _newIds[row['parentPage']];
        row['photoPath'] = await _importFile(row['photoPath'] as String?);
        row['shapePath'] = await _importShape(row['shapePath'] as String?);
      case 'ratingZones':
        row['parentPage'] = _newIds[row['parentPage']];
        final String ratingId = row['ratingId'] as String;
        // Jauge perso importée → son nouvel id ; jauge de l'appli gardée ;
        // jauge inconnue ici → la jauge par défaut
        row['ratingId'] = newRatings[ratingId] ??
            (await _ratingExists(ratingId) ? ratingId : fallbackRating);
      case 'choiceZones':
        row['parentPage'] = _newIds[row['parentPage']];
      case 'zoneChoices':
        // Choix d'un menu déroulant : sa zone importée, et son image
        row['parentZone'] = _newIds[row['parentZone']];
        row['imagePath'] = await _importFile(row['imagePath'] as String?);
      case 'pins':
        row['parentMap'] = _newIds[row['parentMap']];
        row['content'] = await _fixQuill(row['content'] as String?);
      case 'rubricTabs':
        row['parentTemplate'] = _newIds[row['parentTemplate']];
      case 'rubricCategories':
        row['parentTemplate'] = _newIds[row['parentTemplate']];
        row['tabId'] = _newIds[row['tabId']];
      case 'rubricGrids':
        row['parentCategory'] = _newIds[row['parentCategory']];
      case 'rubricFields':
        row['parentCategory'] = _newIds[row['parentCategory']];
        // Champ dans une grille : la grille importée (null reste null)
        row['gridId'] = _newIds[row['gridId']];
        // Petite valeur : le champ importé auquel elle est accrochée
        row['parentField'] = _newIds[row['parentField']];
        // Ancien style « selon la catégorie » (fichier d'avant) : ligne
        if (row['style'] == 'auto') row['style'] = 'line';
      case 'rubrics':
        // Template importée, ou template identique déjà présente ici
        row['templateId'] = _newIds[row['templateId']];
      case 'rubricRows':
        // Ligne de tableau : sa rubrique et son tableau importés
        row['rubricId'] = _newIds[row['rubricId']];
        row['gridId'] = _newIds[row['gridId']];
      case 'rubricValues':
        // (Pas de colonne « id » : la ligne « id » ajoutée plus haut est
        // retirée à l'ajout, car la table ne l'a pas)
        row['rubricId'] = _newIds[row['rubricId']];
        row['fieldId'] = _newIds[row['fieldId']];
        // Case de tableau : sa ligne importée ('' = champ seul, gardé)
        final Object? rowId = row['rowId'];
        if (rowId is String && rowId.isNotEmpty) row['rowId'] = _newIds[rowId];
        row['value'] = await _fixQuill(row['value'] as String?);
      case 'dictionaryWords':
        // Son dictionnaire : importé, ou dictionnaire d'ici de même nom
        row['parentDictionary'] = _newIds[row['parentDictionary']];
        row['definition'] = await _fixQuill(row['definition'] as String?);
    }
    return row;
  }


  //////////////////////////////////////////////////////
  //        DICTIONNAIRES (FUSIONNÉS PAR NOM ?)       //
  //////////////////////////////////////////////////////

  /// Dictionnaires du fichier venus AVEC d'autres objets (parce que leurs
  /// mots y sont cités), sauf [rootDictionaryId] (le dictionnaire exporté
  /// seul, qui arrive toujours comme un nouveau) :
  /// - un dictionnaire d'ici porte le même nom (majuscules ignorées) → il
  ///   est réutilisé : celui du fichier n'est pas ajouté ;
  ///   - ses mots déjà là (même mot) sont réutilisés, avec LEUR définition
  ///     d'ici ;
  ///   - ses autres mots sont ajoutés au dictionnaire d'ici ;
  /// - sinon, il est ajouté normalement.
  /// « Réutilisé » : l'ancien id pointe vers celui d'ici (_newIds), et la
  /// ligne est retirée de [tables] (elle n'aura pas de nouvel id).
  Future<void> _matchDictionaries(
    Database db,
    Map<String, List<Map<String, Object?>>> tables,
    String? rootDictionaryId,
  ) async {
    final List<Map<String, Object?>> dictionaries = tables['dictionaries'] ?? [];
    final List<Map<String, Object?>> words = tables['dictionaryWords'] ?? [];

    for (final Map<String, Object?> dictionary in List.of(dictionaries)) {
      final String oldId = dictionary['id'] as String;
      if (oldId == rootDictionaryId) continue; // exporté seul : nouveau

      // Un dictionnaire d'ici de même nom ?
      final local = await db.rawQuery(
          'SELECT id FROM dictionaries WHERE name = ? COLLATE NOCASE', [dictionary['name']]);
      if (local.isEmpty) continue; // non : ajouté normalement
      final String localId = local.first['id'] as String;
      _newIds[oldId] = localId;
      dictionaries.remove(dictionary);

      // Ses mots : réutilisés s'ils sont déjà là, sinon ajoutés ici
      for (final Map<String, Object?> word in List.of(words)) {
        if (word['parentDictionary'] != oldId) continue;
        final localWord = await db.rawQuery(
          'SELECT id FROM dictionaryWords WHERE parentDictionary = ? AND name = ? COLLATE NOCASE',
          [localId, word['name']],
        );
        if (localWord.isEmpty) continue; // mot nouveau : ajouté (voir _prepareRow)
        _newIds[word['id'] as String] = localWord.first['id'] as String;
        words.remove(word);
      }
    }
  }


  //////////////////////////////////////////////////////
  //       TEMPLATES DE RUBRIQUE (RÉUTILISÉES ?)      //
  //////////////////////////////////////////////////////

  /// Les templates de rubrique du fichier (venues avec des rubriques) :
  /// - si une template ICI a le même nom ET la même structure (mêmes
  ///   catégories dans le même ordre, mêmes grilles : nombre de cases et
  ///   largeurs, mêmes champs : libellé, type, unité, ordre, grille et
  ///   case), c'est elle que les rubriques importées utiliseront : la
  ///   template du fichier n'est pas ajoutée (ses lignes sont retirées de
  ///   [tables], ses ids pointent vers ceux d'ici dans _newIds) ;
  /// - sinon la template du fichier est ajoutée, avec un nom libre
  ///   (« nom 2 », « nom 3 »… si le nom est déjà pris).
  Future<void> _matchRubricTemplates(
      Database db, Map<String, List<Map<String, Object?>>> tables) async {
    final List<Map<String, Object?>> templates = tables['rubricTemplates'] ?? [];
    if (templates.isEmpty) return;
    final List<Map<String, Object?>> tabs = tables['rubricTabs'] ?? [];
    final List<Map<String, Object?>> categories = tables['rubricCategories'] ?? [];
    final List<Map<String, Object?>> grids = tables['rubricGrids'] ?? [];
    final List<Map<String, Object?>> fields = tables['rubricFields'] ?? [];

    // Noms déjà pris ici (en minuscules), complétés au fur et à mesure
    final Set<String> taken = {
      for (final row in await db.rawQuery('SELECT name FROM rubricTemplates'))
        (row['name'] as String).toLowerCase(),
    };
    // Ids (du fichier) des lignes à NE PAS ajouter : template réutilisée
    final Set<String> reused = {};

    for (final Map<String, Object?> template in templates) {
      final String fileId = template['id'] as String;
      final String name = template['name'] as String;

      // Structure de la template du fichier
      final _TemplateShape fileShape = _templateShapeOf(
        _sortByZOrder(tabs.where((row) => row['parentTemplate'] == fileId)),
        categories.where((row) => row['parentTemplate'] == fileId),
        (categoryId) => (
          grids.where((row) => row['parentCategory'] == categoryId),
          fields.where((row) => row['parentCategory'] == categoryId),
        ),
      );

      // Une template ici, même nom, même structure ?
      final localTemplates = await db.rawQuery(
          'SELECT id FROM rubricTemplates WHERE name = ?', [name]);
      _TemplateShape? match;
      String? localId;
      for (final row in localTemplates) {
        final _TemplateShape localShape = await _localShape(db, row['id'] as String);
        if (_sameShape(fileShape, localShape)) {
          match = localShape;
          localId = row['id'] as String;
          break;
        }
      }

      if (match != null && localId != null) {
        // Réutilisée : les ids du fichier pointent vers ceux d'ici
        _newIds[fileId] = localId;
        reused.add(fileId);
        for (int t = 0; t < fileShape.tabs.length; t++) {
          _newIds[fileShape.tabs[t].id] = match.tabs[t].id;
          reused.add(fileShape.tabs[t].id);
        }
        final List<_CategoryShape> fileCategories = fileShape.categories;
        final List<_CategoryShape> localCategories = match.categories;
        for (int c = 0; c < fileCategories.length; c++) {
          _newIds[fileCategories[c].id] = localCategories[c].id;
          reused.add(fileCategories[c].id);
          for (int g = 0; g < fileCategories[c].grids.length; g++) {
            _newIds[fileCategories[c].grids[g].id] = localCategories[c].grids[g].id;
            reused.add(fileCategories[c].grids[g].id);
          }
          for (int f = 0; f < fileCategories[c].fields.length; f++) {
            _newIds[fileCategories[c].fields[f].id] = localCategories[c].fields[f].id;
            reused.add(fileCategories[c].fields[f].id);
          }
        }
      } else {
        // Ajoutée : nom libre (« nom 2 »…)
        String free = name;
        for (int n = 2; taken.contains(free.toLowerCase()); n++) {
          free = '$name $n';
        }
        template['name'] = free;
        taken.add(free.toLowerCase());
      }
    }

    // Les lignes réutilisées ne sont pas ajoutées (ni nouvel id, ni ligne)
    for (final String table in [
      'rubricTemplates', 'rubricTabs', 'rubricCategories', 'rubricGrids', 'rubricFields',
    ]) {
      tables[table]?.removeWhere((row) => reused.contains(row['id']));
    }
  }

  /// Fichier exporté avant les onglets : ses templates de rubrique n'ont
  /// pas d'onglet. Chacune en reçoit un, « Général », qui prend toutes ses
  /// catégories (comme pour la mise à jour de la base, v26). Son id
  /// provisoire est remplacé par un vrai plus loin, comme les autres.
  void _addMissingTabs(Map<String, List<Map<String, Object?>>> tables) {
    final List<Map<String, Object?>> templates = tables['rubricTemplates'] ?? [];
    if (templates.isEmpty) return;
    final List<Map<String, Object?>> tabs = tables.putIfAbsent('rubricTabs', () => []);
    final List<Map<String, Object?>> categories = tables['rubricCategories'] ?? [];
    for (final Map<String, Object?> template in templates) {
      final Object? templateId = template['id'];
      if (tabs.any((tab) => tab['parentTemplate'] == templateId)) continue; // a ses onglets
      final String tabId = 'ongletImport_$templateId';
      tabs.add({'id': tabId, 'parentTemplate': templateId, 'name': 'Général', 'zOrder': 0.0});
      for (final category in categories.where((row) => row['parentTemplate'] == templateId)) {
        category['tabId'] = tabId;
      }
    }
  }

  /// Structure d'une template de rubrique d'ici (onglets, puis catégories,
  /// grilles et champs dans leur ordre).
  Future<_TemplateShape> _localShape(Database db, String templateId) async {
    final tabRows = await db.rawQuery(
        'SELECT id, name, zOrder FROM rubricTabs WHERE parentTemplate = ? ORDER BY zOrder',
        [templateId]);
    final categoryRows = await db.rawQuery(
        'SELECT id, tabId, name, zOrder, width FROM rubricCategories '
        'WHERE parentTemplate = ?',
        [templateId]);
    // Grilles et champs de chaque catégorie, lus d'avance
    final Map<Object?, (List<Map<String, Object?>>, List<Map<String, Object?>>)> lines = {
      for (final category in categoryRows)
        category['id']: (
          await db.rawQuery('SELECT id, columns, widths, zOrder FROM rubricGrids '
              'WHERE parentCategory = ?', [category['id']]),
          await db.rawQuery('SELECT id, label, type, unit, zOrder, gridId, cell, style, parentField '
              'FROM rubricFields WHERE parentCategory = ?', [category['id']]),
        ),
    };
    return _templateShapeOf(tabRows, categoryRows, (categoryId) => lines[categoryId]!);
  }

  /// La structure d'une template, d'après ses lignes de base (venues du
  /// fichier ou d'ici, pareil) : [tabRows] déjà triés de gauche à droite ;
  /// ses catégories rangées onglet par onglet, puis par place ;
  /// [linesOf] donne les grilles et les champs d'une catégorie.
  _TemplateShape _templateShapeOf(
    List<Map<String, Object?>> tabRows,
    Iterable<Map<String, Object?>> categoryRows,
    (Iterable<Map<String, Object?>>, Iterable<Map<String, Object?>>) Function(Object? categoryId)
        linesOf,
  ) {
    // Rang de chaque onglet (une catégorie sans onglet connu va à la fin)
    final Map<Object?, int> tabRank = {
      for (int t = 0; t < tabRows.length; t++) tabRows[t]['id']: t,
    };
    int rankOf(Map<String, Object?> category) => tabRank[category['tabId']] ?? tabRows.length;
    final List<Map<String, Object?>> sorted = _sortByZOrder(categoryRows)
      ..sort((a, b) => rankOf(a).compareTo(rankOf(b))); // (tri stable : l'ordre reste)

    return (
      tabs: [
        for (final tab in tabRows) (id: tab['id'] as String, name: tab['name'] as String),
      ],
      categories: [
        for (final category in sorted)
          _shapeOf(category, rankOf(category), linesOf(category['id']).$1, linesOf(category['id']).$2),
      ],
    );
  }

  /// La structure d'une catégorie, d'après ses lignes de base (venues du
  /// fichier ou d'ici, pareil) : [tabRank] = rang de son onglet ; grilles
  /// triées par place, champs triés par place puis par case.
  _CategoryShape _shapeOf(
    Map<String, Object?> category,
    int tabRank,
    Iterable<Map<String, Object?>> gridRows,
    Iterable<Map<String, Object?>> fieldRows,
  ) {
    final List<Map<String, Object?>> grids = _sortByZOrder(gridRows);
    // Rang de chaque grille dans la catégorie (pour la signature des champs)
    final Map<Object?, int> gridRank = {
      for (int g = 0; g < grids.length; g++) grids[g]['id']: g,
    };
    // Les champs normaux, par place puis par case…
    final List<Map<String, Object?>> mainFields =
        _sortByZOrder(fieldRows.where((row) => row['parentField'] == null))
          ..sort((a, b) {
            final int byZ = ((a['zOrder'] as num?) ?? 0).compareTo((b['zOrder'] as num?) ?? 0);
            if (byZ != 0) return byZ;
            return ((a['cell'] as int?) ?? -1).compareTo((b['cell'] as int?) ?? -1);
          });
    final Map<Object?, int> fieldRank = {
      for (int f = 0; f < mainFields.length; f++) mainFields[f]['id']: f,
    };
    // … puis les petites valeurs, dans l'ordre de leur champ
    final List<Map<String, Object?>> smalls = fieldRows
        .where((row) => row['parentField'] != null)
        .toList()
      ..sort((a, b) => (fieldRank[a['parentField']] ?? -1).compareTo(fieldRank[b['parentField']] ?? -1));

    return (
      id: category['id'] as String,
      // Rang de son onglet, nom et largeur de la carte (absente d'un
      // ancien fichier = pleine). (Plus de présentation : chaque champ a
      // son style.)
      name: '$tabRank\u0000${category['name']}\u0000${category['width'] ?? 'full'}',
      grids: [
        for (final grid in grids)
          (id: grid['id'] as String, signature: '${grid['columns']}\u0000${grid['widths'] ?? ''}'),
      ],
      fields: [
        for (final field in mainFields)
          (
            id: field['id'] as String,
            signature: '${_fieldSignature(field)}\u0000${field['style'] ?? 'line'}\u0000'
                '${gridRank[field['gridId']] ?? -1}\u0000${field['cell'] ?? -1}',
          ),
        // Petite valeur : son type, et le rang du champ auquel elle est
        // accrochée
        for (final small in smalls)
          (
            id: small['id'] as String,
            signature: 'petite\u0000${small['type']}\u0000${fieldRank[small['parentField']] ?? -1}',
          ),
      ],
    );
  }

  /// Lignes triées par zOrder (lignes du fichier).
  List<Map<String, Object?>> _sortByZOrder(Iterable<Map<String, Object?>> rows) =>
      rows.toList()
        ..sort((a, b) => ((a['zOrder'] as num?) ?? 0).compareTo((b['zOrder'] as num?) ?? 0));

  /// Ce qui doit être identique pour qu'un champ « soit le même » :
  /// libellé, type et unité (pas d'unité = unité vide).
  String _fieldSignature(Map<String, Object?> field) =>
      '${field['label']}\u0000${field['type']}\u0000${field['unit'] ?? ''}';

  /// true si les deux structures sont identiques (onglets, noms des
  /// catégories, grilles, champs et ordre). Les ids, eux, ne comptent pas.
  bool _sameShape(_TemplateShape first, _TemplateShape second) {
    // Mêmes onglets, dans le même ordre
    if (first.tabs.length != second.tabs.length) return false;
    for (int t = 0; t < first.tabs.length; t++) {
      if (first.tabs[t].name != second.tabs[t].name) return false;
    }
    final List<_CategoryShape> a = first.categories;
    final List<_CategoryShape> b = second.categories;
    if (a.length != b.length) return false;
    for (int c = 0; c < a.length; c++) {
      if (a[c].name != b[c].name) return false;
      if (a[c].grids.length != b[c].grids.length) return false;
      for (int g = 0; g < a[c].grids.length; g++) {
        if (a[c].grids[g].signature != b[c].grids[g].signature) return false;
      }
      if (a[c].fields.length != b[c].fields.length) return false;
      for (int f = 0; f < a[c].fields.length; f++) {
        if (a[c].fields[f].signature != b[c].fields[f].signature) return false;
      }
    }
    return true;
  }

  /// La sorte d'objet (pour les designs) de chaque table qui en a.
  static const Map<String, ObjectKind> _kindOfTable = {
    'folders': ObjectKind.folder,
    'notes': ObjectKind.note,
    'sheets': ObjectKind.sheet,
    'rubrics': ObjectKind.rubric,
    'pins': ObjectKind.pin,
    // (Pas les cartes : elles n'ont plus de designs)
  };


  //////////////////////////////////////////////////////
  //                 TEXTE (QUILL)                    //
  //////////////////////////////////////////////////////

  /// Un id d'objet vers lequel un lien interne peut pointer (word_… : un
  /// mot du dictionnaire).
  static final RegExp _internalId = RegExp(r'^(folder|note|sheet|map|rubric|word)_\d+$');

  /// Texte Quill (Delta JSON) d'une note, d'une zone de texte ou d'un pin :
  /// - liens internes (`https://<id>`) : nouvel id si l'objet est importé,
  ///   sinon lien retiré (le texte reste) ;
  /// - images insérées (notes) : copiées, avec leur nouveau chemin.
  Future<String?> _fixQuill(String? content) async {
    if (content == null || content.isEmpty) return content;
    final Object? ops;
    try {
      ops = jsonDecode(content);
    } catch (_) {
      return content; // pas du Delta JSON : laissé tel quel
    }
    if (ops is! List) return content;

    // Repères ✦ de mots du dictionnaire non importés : retirés du texte
    final List<Object?> markersToRemove = [];
    for (final Object? op in ops) {
      if (op is! Map) continue;
      // Image insérée
      if (op['insert'] is Map) {
        final Map insert = op['insert'] as Map;
        if (insert['image'] case final String path) {
          insert['image'] = await _importFile(path);
        }
      }
      // Lien interne
      if (op['attributes'] is Map) {
        final Map attributes = op['attributes'] as Map;
        final Object? link = attributes['link'];
        if (link is String && link.startsWith('https://')) {
          final String id = link.substring('https://'.length);
          if (_internalId.hasMatch(id)) {
            final String? newId = _newIds[id];
            if (newId != null) {
              attributes['link'] = 'https://$newId';
            } else if (DictionaryLinks.isWordId(id) && DictionaryLinks.isMarkerOp(op)) {
              markersToRemove.add(op); // ✦ d'un mot absent : retiré
            } else {
              attributes.remove('link'); // la cible n'est pas importée
              if (attributes.isEmpty) op.remove('attributes');
            }
          }
        }
      }
    }
    ops.removeWhere(markersToRemove.contains);
    return jsonEncode(ops);
  }


  //////////////////////////////////////////////////////
  //                    IMAGES                        //
  //////////////////////////////////////////////////////

  /// Copie l'image [zipPath] (« files/backgrounds/x.png ») dans le dossier
  /// de l'appli et retourne son chemin sur le disque. Les images de
  /// l'appli (« lib/… ») gardent leur chemin. Image absente du fichier :
  /// null.
  Future<String?> _importFile(String? zipPath) async {
    if (zipPath == null || !zipPath.startsWith('files/')) return zipPath;
    if (_newFiles.containsKey(zipPath)) return _newFiles[zipPath];

    final Uint8List? bytes = _entries[zipPath];
    String? path;
    if (bytes != null) {
      // « files/<dossier>/<nom> » : même dossier ici (photos si inconnu)
      final List<String> parts = zipPath.split('/');
      final String folder = parts.length > 2 && _sharedFolders.contains(parts[1])
          ? parts[1]
          : FileStore.photosFolder;
      final String extension = p.extension(zipPath).replaceFirst('.', '');
      path = await FileStore.save(bytes, folder, extension.isEmpty ? 'png' : extension);
    }
    _newFiles[zipPath] = path;
    return path;
  }

  /// Dossiers d'images partagées (voir FileStore).
  static const Set<String> _sharedFolders = {
    FileStore.backgroundsFolder,
    FileStore.photosFolder,
    FileStore.bannersFolder,
    FileStore.noteImagesFolder,
    FileStore.mapsFolder,
  };

  /// Forme d'une zone photo : forme de l'appli gardée ; forme perso
  /// copiée dans user_graphism/photo_zone (renommée « nom_(2) » si le nom
  /// est déjà pris) ; absente → le cercle.
  Future<String?> _importShape(String? zipPath) async {
    if (zipPath == null || !zipPath.startsWith('files/')) return zipPath;
    if (_newFiles.containsKey(zipPath)) return _newFiles[zipPath];

    final Uint8List? bytes = _entries[zipPath];
    String path = UserGraphism.defaultShape;
    if (bytes != null) {
      final Directory dir = await UserGraphism.folder(UserGraphism.shapeKind);
      final String base = p.basenameWithoutExtension(zipPath);
      String name = base;
      for (int n = 2; await File(p.join(dir.path, '$name.png')).exists(); n++) {
        name = '${base}_($n)';
      }
      path = await UserGraphism.saveShape(name, bytes);
      _addedDesignFiles.add(File(path)); // à retirer si l'import échoue
    }
    _newFiles[zipPath] = path;
    return path;
  }


  //////////////////////////////////////////////////////
  //              DESIGNS ET JAUGES PERSO             //
  //////////////////////////////////////////////////////

  /// Copie les designs d'icônes perso du fichier dans user_graphism.
  /// Un nom déjà pris (design de l'appli ou perso) devient
  /// « rayures_(2) » (affiché « Rayures (2) »).
  Future<void> _importDesigns(Map<String, Object?> manifest) async {
    for (final Object? item in manifest['designs'] as List? ?? const []) {
      final Map design = item as Map;
      final ObjectKind kind = ObjectKind.values.byName(design['kind'] as String);
      // (Ancien fichier : sceaux de CARTES, qui n'ont plus de designs →
      // ignorés)
      if (!IconCatalog.hasDesigns(kind)) continue;
      final String oldName = design['name'] as String;

      // Nom libre (sans tenir compte des majuscules)
      final Set<String> taken = {
        for (final String name in IconCatalog.designs(kind)) name.toLowerCase(),
      };
      String newName = oldName;
      for (int n = 2; taken.contains(newName.toLowerCase()); n++) {
        newName = '${oldName}_($n)';
      }
      _newDesigns.putIfAbsent(kind, () => {})[oldName] = newName;

      // Ses images : « files/user_graphism/<kind>/<fichier> », renommées
      final Directory dir = await UserGraphism.folder(kind.name);
      final String prefix = 'files/user_graphism/${kind.name}/';
      for (final MapEntry<String, Uint8List> entry in _entries.entries) {
        if (!entry.key.startsWith(prefix)) continue;
        final String fileName = p.basenameWithoutExtension(entry.key);
        if (!UserGraphism.isDesignFile(kind, oldName, fileName)) continue;
        // Seul le nom du design change (le début du nom du fichier)
        final String renamed = fileName.startsWith('rubric_sceau_$oldName')
            ? 'rubric_sceau_$newName${fileName.substring('rubric_sceau_$oldName'.length)}'
            : '${kind.name}_$newName${fileName.substring('${kind.name}_$oldName'.length)}';
        final File file = File(p.join(dir.path, '$renamed${p.extension(entry.key)}'));
        await file.writeAsBytes(entry.value);
        _addedDesignFiles.add(file); // à retirer si l'import échoue
      }
    }
  }

  /// Copie les jauges perso (types de jauge) du fichier. Un nom déjà pris
  /// devient « nom_(2) » (affiché « Nom (2) »). Retourne
  /// « ancien id → nouvel id ».
  Future<Map<String, String>> _importRatings(
    Database db,
    List<Map<String, Object?>> ratings,
  ) async {
    final Map<String, String> newIds = {};
    final Directory dir = await UserGraphism.folder(UserGraphism.ratingKind);
    for (final Map<String, Object?> rating in ratings) {
      final String? emptyZip = rating['emptyPath'] as String?;
      final String? fullZip = rating['fullPath'] as String?;
      final Uint8List? empty = emptyZip == null ? null : _entries[emptyZip];
      final Uint8List? full = fullZip == null ? null : _entries[fullZip];
      if (empty == null || full == null) continue; // images manquantes
      final String? lineZip = rating['outlinePath'] as String?;
      final Uint8List? line = lineZip == null ? null : _entries[lineZip];

      // Nom de fichier d'origine : « …/<base>_empty.png » → « <base> »
      final String base = p
          .basenameWithoutExtension(emptyZip!)
          .replaceFirst(RegExp(r'_empty$'), '');
      final String displayBase = rating['name'] as String? ?? base;

      // Nom libre : ni fichier, ni id « user_<nom> » déjà pris
      String fileName = base;
      String displayName = displayBase;
      for (int n = 2;
          await File(p.join(dir.path, '${fileName}_empty.png')).exists() ||
              await _ratingExists('user_$fileName');
          n++) {
        fileName = '${base}_($n)';
        displayName = '$displayBase ($n)';
      }

      final String newId = await UserGraphism.saveRating(
        displayName: displayName,
        fileName: fileName,
        empty: empty,
        full: full,
        line: line,
      );
      newIds[rating['id'] as String] = newId;
      _addedRatingIds.add(newId); // à retirer si l'import échoue
    }
    return newIds;
  }

  /// Une jauge (type) existe-t-elle ici ?
  Future<bool> _ratingExists(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM ratings WHERE id = ?', [id]);
    return (rows.first['n'] as int) > 0;
  }

  /// La jauge de l'appli utilisée à la place d'une jauge inconnue ici
  /// (la première par ordre de nom, comme à la suppression d'une jauge).
  Future<String> _fallbackRating(Database db) async {
    await RatingService().syncBuiltInRatings(); // jauges de l'appli en base
    final rows = await db.rawQuery(
        'SELECT id FROM ratings WHERE isBuiltIn = 1 ORDER BY name LIMIT 1');
    return rows.isEmpty ? '' : rows.first['id'] as String;
  }


  //////////////////////////////////////////////////////
  //                   OUTILS                         //
  //////////////////////////////////////////////////////

  /// Lit un fichier JSON du ZIP.
  Map<String, Object?> _readJson(String name) {
    final Uint8List? bytes = _entries[name];
    if (bytes == null) throw Exception("Ce fichier n'est pas un fichier .mytho valide.");
    return (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
  }

  /// Prochain numéro libre pour les ids de [table] (« prefix00012 » → 13).
  Future<int> _nextNumber(Database db, String table, String prefix) async {
    final rows = await db.rawQuery('SELECT id FROM $table WHERE id LIKE ?', ['$prefix%']);
    int max = 0;
    for (final row in rows) {
      final int? number = int.tryParse((row['id'] as String).substring(prefix.length));
      if (number != null && number > max) max = number;
    }
    return max + 1;
  }

  /// Colonnes d'une table de la base.
  Future<Set<String>> _columnsOf(DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return {for (final row in rows) row['name'] as String};
  }

  /// Nom libre pour l'objet de départ : [name] s'il n'est pas déjà pris
  /// par un objet de même sorte au même endroit, sinon « name 2 »,
  /// « name 3 »… (Templates : toutes les templates de la même sorte,
  /// fiche ou rubrique.)
  Future<String> _freeName(Database db, String table, String name, String? parent) async {
    final List<Map<String, Object?>> rows = switch (table) {
      'templates' => await db.rawQuery('SELECT name FROM templates'),
      'rubricTemplates' => await db.rawQuery('SELECT name FROM rubricTemplates'),
      // Dictionnaires : tous, pas de dossier
      'dictionaries' => await db.rawQuery('SELECT name FROM dictionaries'),
      _ when parent == null =>
        await db.rawQuery('SELECT name FROM $table WHERE parentFolder IS NULL'),
      _ => await db.rawQuery('SELECT name FROM $table WHERE parentFolder = ?', [parent]),
    };
    final Set<String> taken = {for (final row in rows) (row['name'] as String).toLowerCase()};
    String free = name;
    for (int n = 2; taken.contains(free.toLowerCase()); n++) {
      free = '$name $n';
    }
    return free;
  }

  /// Le dossier « Import » de l'accueil (créé s'il n'existe pas).
  Future<String> _homeImportFolder(Database db) async {
    Future<String?> find() async {
      final rows = await db.rawQuery(
          'SELECT id FROM folders WHERE parentFolder IS NULL AND name = ?', [homeImportFolder]);
      return rows.isEmpty ? null : rows.first['id'] as String;
    }

    final String? existing = await find();
    if (existing != null) return existing;
    await FolderService().createFolder(homeImportFolder, null, null);
    return (await find())!;
  }
}
