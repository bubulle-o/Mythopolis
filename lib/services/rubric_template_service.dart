import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/rubric_category.dart';
import 'package:mythopolis/models/rubric_choice.dart';
import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_grid.dart';
import 'package:mythopolis/models/rubric_line.dart';
import 'package:mythopolis/models/rubric_row.dart';
import 'package:mythopolis/models/rubric_tab.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/services/rubric_service.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:sqflite/sqflite.dart';

/// L'image choisie pour un choix de menu déroulant : le fichier d'origine
/// et le recadrage carré fait dans l'outil de recadrage.
typedef ChoiceImage = ({String sourcePath, CropArea crop});

/// Service responsable des templates de RUBRIQUE : la template elle-même,
/// ses catégories, ses champs et ses lignes en grille (tables
/// rubricTemplates, rubricCategories, rubricFields, rubricGrids).
///
/// Une catégorie est une suite de LIGNES (voir RubricLine) : un champ seul,
/// ou une grille de 2 à 5 cases avec un champ par case. Champs simples et
/// grilles d'une catégorie partagent le même zOrder (leur ordre).
///
/// Tout est enregistré tout de suite (pas de bouton « Enregistrer »).
/// Les noms de template sont uniques parmi les templates de rubrique
/// (une template de fiche peut porter le même nom).
class RubricTemplateService {

  static final RubricTemplateService _instance = RubricTemplateService._internal();
  factory RubricTemplateService() => _instance;
  RubricTemplateService._internal();

  // Début des ids de chaque table (ex. « rubricTemplate_00001 »)
  static const String _templatePrefix = 'rubricTemplate_';
  static const String _categoryPrefix = 'rubricCategory_';
  static const String _fieldPrefix = 'rubricField_';
  static const String _gridPrefix = 'rubricGrid_';
  static const String _tabPrefix = 'rubricTab_';
  static const String _choicePrefix = 'rubricChoice_';

  /// Côté de l'image d'un choix enregistrée (2× sa taille à l'écran :
  /// nette, et légère).
  static const int choiceImagePixels = 96;

  /// Nom de l'onglet et de la catégorie créés avec chaque nouvelle template.
  static const String firstTabName = 'Général';
  static const String firstCategoryName = 'Général';


  //////////////////////////////////////////////////////
  //                    TEMPLATES                     //
  //////////////////////////////////////////////////////

  /// Crée une template [name] avec un onglet « Général » qui contient une
  /// catégorie vide « Général ».
  /// Retourne son ID. Lève une exception si le nom est vide ou déjà pris.
  Future<String> createTemplate(String name) async {
    final db = await DatabaseHelper().database;
    // Nom nettoyé, non vide et libre parmi les templates de rubrique
    name = await checkFreeName(table: 'rubricTemplates', name: name, everywhere: true);

    final String id = await _generateId('rubricTemplates', _templatePrefix);
    await db.insert('rubricTemplates', RubricTemplate(
      id: id,
      name: name,
      // Couleur par défaut du thème actif, enregistrée pour de bon
      iconColors: newIconColors(ObjectKind.rubricTemplate, RubricTemplate.defaultIconDesign),
    ).toMap());
    final String tabId = await addTab(id, firstTabName);
    await addCategory(id, tabId, firstCategoryName);
    return id;
  }

  /// Charge une template par son ID. Lève une exception si elle n'existe plus.
  Future<RubricTemplate> loadTemplate(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricTemplates', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Cette template n'existe plus.");
    return RubricTemplate.fromMap(rows.first);
  }

  /// Toutes les templates de rubrique, triées par nom.
  Future<List<RubricTemplate>> getAllTemplates() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricTemplates');
    return sortRows(rows).map(RubricTemplate.fromMap).toList();
  }

  /// Renomme une template. Lève une exception si le nom est vide ou pris
  /// par une AUTRE template de rubrique.
  Future<void> renameTemplate(String id, String newName) async {
    final db = await DatabaseHelper().database;
    final String name = await checkFreeName(
      table: 'rubricTemplates',
      name: newName,
      everywhere: true,
      exceptId: id,
    );
    await db.update('rubricTemplates', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  /// Change l'apparence de l'icône (icône au centre + couleur du timbre).
  /// Les rubriques déjà créées ne changent pas.
  Future<void> setIconStyle(String id, IconStyle style) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'rubricTemplates',
      {'iconDesign': style.design, 'iconColors': IconStyle.encodeColors(style.colors)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Duplique une template : « nom (copie) » (ou « nom (copie 2) »… si
  /// déjà pris), avec tous ses onglets, ses catégories, ses champs et ses
  /// grilles, dans le même ordre. Retourne l'ID de la copie.
  Future<String> duplicateTemplate(String id) async {
    final db = await DatabaseHelper().database;
    final RubricTemplate source = await loadTemplate(id);

    // Premier nom libre
    String name = '${source.name} (copie)';
    int number = 2;
    while ((await db.query('rubricTemplates', where: 'name = ?', whereArgs: [name])).isNotEmpty) {
      name = '${source.name} (copie $number)';
      number++;
    }

    final String copyId = await _generateId('rubricTemplates', _templatePrefix);
    // Transaction : tout est copié, ou rien (pas de copie à moitié faite)
    await db.transaction((txn) async {
      await txn.insert('rubricTemplates', RubricTemplate(
        id: copyId,
        name: name,
        iconDesign: source.iconDesign, // la copie garde la même icône
        iconColors: source.iconColors,
      ).toMap());

      // Les ids des copies sont calculés à la main : dans une transaction,
      // on ne peut pas rappeler _generateId (il attend la base).
      int nextCategory = await _nextNumber(txn, 'rubricCategories', _categoryPrefix);
      int nextField = await _nextNumber(txn, 'rubricFields', _fieldPrefix);
      int nextGrid = await _nextNumber(txn, 'rubricGrids', _gridPrefix);
      int nextTab = await _nextNumber(txn, 'rubricTabs', _tabPrefix);
      int nextChoice = await _nextNumber(txn, 'rubricChoices', _choicePrefix);

      // Les onglets d'abord ; ancien id → id de la copie
      final Map<String, String> tabCopies = {};
      for (final RubricTab tab in await getTabs(id, txn)) {
        final String newTabId = _formatId(_tabPrefix, nextTab++);
        tabCopies[tab.id] = newTabId;
        await txn.insert('rubricTabs', RubricTab(
          id: newTabId,
          parentTemplate: copyId,
          name: tab.name,
          zOrder: tab.zOrder,
        ).toMap());
      }

      // Copie d'un champ (et de sa petite valeur), rangée dans
      // [categoryId] (et une grille/case)
      Future<void> copyField(RubricField field, String categoryId, double zOrder,
          {String? gridId, int? cell}) async {
        final String copyFieldId = _formatId(_fieldPrefix, nextField++);
        await txn.insert('rubricFields', RubricField(
          id: copyFieldId,
          parentCategory: categoryId,
          label: field.label,
          type: field.type,
          unit: field.unit,
          zOrder: zOrder,
          gridId: gridId,
          cell: cell,
          style: field.style,
          shapePath: field.shapePath,
          photoWidth: field.photoWidth,
          gaugeMax: field.gaugeMax,
          calendarId: field.calendarId,
        ).toMap());
        // Les choix d'un menu déroulant (même image : stockage partagé)
        for (final RubricChoice choice in field.choices) {
          await txn.insert('rubricChoices', RubricChoice(
            id: _formatId(_choicePrefix, nextChoice++),
            parentField: copyFieldId,
            label: choice.label,
            imagePath: choice.imagePath,
            zOrder: choice.zOrder,
          ).toMap());
        }
        final RubricField? small = field.small;
        if (small != null) {
          await txn.insert('rubricFields', RubricField(
            id: _formatId(_fieldPrefix, nextField++),
            parentCategory: categoryId,
            label: small.label,
            type: small.type,
            zOrder: zOrder,
            parentField: copyFieldId,
          ).toMap());
        }
      }

      for (final RubricCategory category in await getCategories(id, txn)) {
        final String newCategoryId = _formatId(_categoryPrefix, nextCategory++);
        await txn.insert('rubricCategories', RubricCategory(
          id: newCategoryId,
          parentTemplate: copyId,
          tabId: tabCopies[category.tabId] ?? category.tabId,
          name: category.name,
          zOrder: category.zOrder,
          width: category.width,
        ).toMap());

        // Les lignes dans l'ordre : champ seul, ou grille + ses champs
        final List<RubricLine> lines = await getLines(category.id, txn);
        for (int i = 0; i < lines.length; i++) {
          switch (lines[i]) {
            case RubricFieldLine(:final field):
              await copyField(field, newCategoryId, i.toDouble());
            case RubricGridLine(:final grid, :final cells):
              final String newGridId = _formatId(_gridPrefix, nextGrid++);
              await txn.insert('rubricGrids', RubricGrid(
                id: newGridId,
                parentCategory: newCategoryId,
                columns: grid.columns,
                widths: grid.widths,
                zOrder: i.toDouble(),
              ).toMap());
              for (int c = 0; c < cells.length; c++) {
                final RubricField? field = cells[c];
                if (field != null) {
                  await copyField(field, newCategoryId, i.toDouble(), gridId: newGridId, cell: c);
                }
              }
          }
        }
      }
    });
    return copyId;
  }

  /// Nombre de rubriques qui utilisent la template [id].
  Future<int> countRubricsUsing(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM rubrics WHERE templateId = ?', [id]);
    return rows.first['n'] as int;
  }

  /// Supprime une template, ses catégories, ses champs et ses grilles
  /// (cascade). Refusé (exception avec message) si une rubrique l'utilise
  /// encore.
  Future<void> deleteTemplate(String id) async {
    final int used = await countRubricsUsing(id);
    if (used > 0) {
      throw Exception(used == 1
          ? 'Cette template est utilisée par 1 rubrique.'
          : 'Cette template est utilisée par $used rubriques.');
    }
    final db = await DatabaseHelper().database;
    await db.delete('rubricTemplates', where: 'id = ?', whereArgs: [id]);
  }


  //////////////////////////////////////////////////////
  //                    ONGLETS                       //
  //////////////////////////////////////////////////////

  /// Les onglets d'une template, de gauche à droite.
  /// [executor] : à donner seulement pendant une transaction.
  Future<List<RubricTab>> getTabs(String templateId, [DatabaseExecutor? executor]) async {
    final DatabaseExecutor db = executor ?? await DatabaseHelper().database;
    final rows = await db.query('rubricTabs',
        where: 'parentTemplate = ?', whereArgs: [templateId], orderBy: 'zOrder ASC');
    return rows.map(RubricTab.fromMap).toList();
  }

  /// Ajoute un onglet [name] tout à droite de la barre. Retourne son ID.
  /// Lève une exception si le nom est vide (doublons acceptés).
  Future<String> addTab(String templateId, String name) async {
    final db = await DatabaseHelper().database;
    final String cleanName = _required(name);
    final String id = await _generateId('rubricTabs', _tabPrefix);
    await db.insert('rubricTabs', RubricTab(
      id: id,
      parentTemplate: templateId,
      name: cleanName,
      zOrder: await _nextZOrder('rubricTabs', 'parentTemplate', templateId),
    ).toMap());
    return id;
  }

  /// Renomme un onglet. Lève une exception si le nom est vide.
  Future<void> renameTab(String id, String name) async {
    final db = await DatabaseHelper().database;
    await db.update('rubricTabs', {'name': _required(name)}, where: 'id = ?', whereArgs: [id]);
  }

  /// Supprime un onglet ET ses catégories (cascade), donc leurs champs et
  /// leurs valeurs dans toutes les rubriques.
  /// Refusé (exception avec message) si c'est le dernier onglet de la
  /// template : il en reste toujours au moins un.
  Future<void> deleteTab(RubricTab tab) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM rubricTabs WHERE parentTemplate = ?', [tab.parentTemplate]);
    if ((rows.first['n'] as int) <= 1) {
      throw Exception('Une template garde toujours au moins un onglet.');
    }
    final List<String> photos = await RubricService.photoPaths(
        'f.parentCategory IN (SELECT id FROM rubricCategories WHERE tabId = ?)', [tab.id]);
    await db.delete('rubricTabs', where: 'id = ?', whereArgs: [tab.id]);
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Une rubrique a-t-elle déjà écrit quelque chose dans un champ de cet
  /// onglet ? (Pour demander confirmation avant suppression.)
  Future<bool> tabHasValues(String tabId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT 1 FROM rubricValues v
      JOIN rubricFields f ON f.id = v.fieldId
      JOIN rubricCategories c ON c.id = f.parentCategory
      WHERE c.tabId = ? AND v.value != ''
      LIMIT 1
    ''', [tabId]);
    return rows.isNotEmpty;
  }

  /// Enregistre l'ordre des onglets après un glisser-déposer dans la
  /// barre : [tabIds] de gauche à droite.
  Future<void> saveTabOrder(List<String> tabIds) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (int i = 0; i < tabIds.length; i++) {
        await txn.update('rubricTabs', {'zOrder': i.toDouble()},
            where: 'id = ?', whereArgs: [tabIds[i]]);
      }
    });
  }


  //////////////////////////////////////////////////////
  //                   CATÉGORIES                     //
  //////////////////////////////////////////////////////

  /// Toutes les catégories d'une template : onglet par onglet (de gauche
  /// à droite), puis de haut en bas dans chaque onglet.
  /// [executor] : à donner seulement pendant une transaction.
  Future<List<RubricCategory>> getCategories(String templateId, [DatabaseExecutor? executor]) async {
    final DatabaseExecutor db = executor ?? await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT c.* FROM rubricCategories c
      LEFT JOIN rubricTabs t ON t.id = c.tabId
      WHERE c.parentTemplate = ?
      ORDER BY t.zOrder ASC, c.zOrder ASC
    ''', [templateId]);
    return rows.map(RubricCategory.fromMap).toList();
  }

  /// Ajoute une catégorie [name] tout en bas de l'onglet [tabId]. Retourne
  /// son ID. Lève une exception si le nom est vide (doublons acceptés).
  Future<String> addCategory(String templateId, String tabId, String name) async {
    final db = await DatabaseHelper().database;
    final String cleanName = _required(name);
    final String id = await _generateId('rubricCategories', _categoryPrefix);
    await db.insert('rubricCategories', RubricCategory(
      id: id,
      parentTemplate: templateId,
      tabId: tabId,
      name: cleanName,
      zOrder: await _nextZOrder('rubricCategories', 'tabId', tabId),
    ).toMap());
    return id;
  }

  /// Déplace une catégorie (avec ses champs, ses grilles et leurs valeurs)
  /// tout en bas de l'onglet [tabId].
  Future<void> moveCategoryToTab(String categoryId, String tabId) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'rubricCategories',
      {'tabId': tabId, 'zOrder': await _nextZOrder('rubricCategories', 'tabId', tabId)},
      where: 'id = ?',
      whereArgs: [categoryId],
    );
  }

  /// Renomme une catégorie. Lève une exception si le nom est vide.
  Future<void> renameCategory(String id, String name) async {
    final db = await DatabaseHelper().database;
    await db.update('rubricCategories', {'name': _required(name)},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Change la largeur de la carte d'une catégorie dans la rubrique.
  /// Plus étroite : ses tableaux qui ont trop de colonnes pour la
  /// nouvelle largeur perdent leurs dernières colonnes (et leurs champs,
  /// et leurs valeurs), sans confirmation (voir _trimTables).
  Future<void> setCategoryWidth(String id, RubricCardWidth width) async {
    final db = await DatabaseHelper().database;
    final List<String> photos = [];
    await db.transaction((txn) async {
      await txn.update('rubricCategories', {'width': width.name},
          where: 'id = ?', whereArgs: [id]);
      photos.addAll(await _trimTables(txn, id));
    });
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Les tableaux de la catégorie [categoryId] qui ont plus de colonnes
  /// que sa largeur n'en permet (voir RubricGrid.maxColumnsFor) : les
  /// colonnes en trop (à droite) sont supprimées avec leur champ (et ses
  /// valeurs), les largeurs redeviennent égales.
  /// Retourne les photos des valeurs supprimées, à libérer APRÈS la
  /// transaction.
  Future<List<String>> _trimTables(Transaction txn, String categoryId) async {
    final rows = await txn.query('rubricCategories',
        columns: ['width'], where: 'id = ?', whereArgs: [categoryId]);
    if (rows.isEmpty) return const [];
    final RubricCardWidth width =
        RubricCardWidth.values.asNameMap()[rows.first['width']] ?? RubricCardWidth.full;
    final int max = RubricGrid.maxColumnsFor(width);

    final List<String> photos = [];
    final grids = await txn.query('rubricGrids',
        columns: ['id'], where: 'parentCategory = ? AND columns > ?', whereArgs: [categoryId, max]);
    for (final grid in grids) {
      final Object? gridId = grid['id'];
      photos.addAll(await _photoPathsIn(txn, 'f.gridId = ? AND f.cell >= ?', [gridId, max]));
      await txn.delete('rubricFields', where: 'gridId = ? AND cell >= ?', whereArgs: [gridId, max]);
      await txn.update('rubricGrids', {'columns': max, 'widths': null},
          where: 'id = ?', whereArgs: [gridId]);
    }
    return photos;
  }

  /// Comme RubricService.photoPaths, mais dans la transaction [txn] :
  /// les photos des valeurs qui respectent [where] (sur rubricValues « v »
  /// et rubricFields « f »).
  Future<List<String>> _photoPathsIn(Transaction txn, String where, List<Object?> args) async {
    final rows = await txn.rawQuery('''
      SELECT v.value AS path FROM rubricValues v
      JOIN rubricFields f ON f.id = v.fieldId
      WHERE f.type = 'photo' AND $where
    ''', args);
    return [for (final row in rows) row['path'] as String];
  }

  /// Supprime une catégorie, ses champs et ses grilles (cascade), et donc
  /// leurs valeurs dans toutes les rubriques.
  Future<void> deleteCategory(String id) async {
    final db = await DatabaseHelper().database;
    final List<String> photos = await RubricService.photoPaths('f.parentCategory = ?', [id]);
    await db.delete('rubricCategories', where: 'id = ?', whereArgs: [id]);
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Une rubrique a-t-elle déjà écrit quelque chose dans un des champs de
  /// cette catégorie ? (Pour demander confirmation avant suppression.)
  Future<bool> categoryHasValues(String categoryId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT 1 FROM rubricValues v
      JOIN rubricFields f ON f.id = v.fieldId
      WHERE f.parentCategory = ? AND v.value != ''
      LIMIT 1
    ''', [categoryId]);
    return rows.isNotEmpty;
  }


  //////////////////////////////////////////////////////
  //                LIGNES D'UNE CATÉGORIE            //
  //////////////////////////////////////////////////////

  /// Les lignes d'une catégorie, de haut en bas : champs seuls et grilles
  /// (avec le champ de chaque case).
  /// Un champ dont la case n'existe pas (ou est déjà prise) — ça ne
  /// devrait pas arriver — est montré seul sur une ligne sous sa grille,
  /// pour ne jamais disparaître.
  /// [executor] : à donner seulement pendant une transaction.
  Future<List<RubricLine>> getLines(String categoryId, [DatabaseExecutor? executor]) async {
    final DatabaseExecutor db = executor ?? await DatabaseHelper().database;
    final List<RubricField> allFields = (await db.query('rubricFields',
            where: 'parentCategory = ?', whereArgs: [categoryId], orderBy: 'zOrder ASC'))
        .map(RubricField.fromMap)
        .toList();
    // Les petites valeurs ne sont pas des lignes : on les accroche à leur
    // champ (field.small)
    final List<RubricField> fields = allFields.where((f) => f.parentField == null).toList();
    final Map<String, RubricField> fieldsById = {for (final f in fields) f.id: f};
    for (final RubricField small in allFields.where((f) => f.parentField != null)) {
      fieldsById[small.parentField]?.small = small;
    }
    // Les choix des menus déroulants, accrochés à leur champ (field.choices)
    final choiceRows = await db.rawQuery('''
      SELECT c.* FROM rubricChoices c
      JOIN rubricFields f ON f.id = c.parentField
      WHERE f.parentCategory = ?
      ORDER BY c.zOrder ASC
    ''', [categoryId]);
    for (final row in choiceRows) {
      final RubricChoice choice = RubricChoice.fromMap(row);
      fieldsById[choice.parentField]?.choices.add(choice);
    }
    // Le nom du calendrier des champs Date (field.calendarName)
    final calendarRows = await db.rawQuery('''
      SELECT f.id, c.name FROM rubricFields f
      JOIN calendars c ON c.id = f.calendarId
      WHERE f.parentCategory = ?
    ''', [categoryId]);
    for (final row in calendarRows) {
      fieldsById[row['id']]?.calendarName = row['name'] as String;
    }
    final List<RubricGrid> grids = (await db.query('rubricGrids',
            where: 'parentCategory = ?', whereArgs: [categoryId], orderBy: 'zOrder ASC'))
        .map(RubricGrid.fromMap)
        .toList();

    // Chaque grille, avec ses cases vides au départ
    final Map<String, RubricGridLine> gridLines = {
      for (final RubricGrid grid in grids)
        grid.id: RubricGridLine(grid, List<RubricField?>.filled(grid.columns, null)),
    };
    // Les champs « perdus » de chaque grille (case introuvable)
    final Map<String, List<RubricField>> strays = {};

    // Les lignes, avec leur zOrder pour les trier ensemble
    final List<(double, RubricLine)> sorted = [
      for (final RubricGrid grid in grids) (grid.zOrder, gridLines[grid.id]!),
    ];
    for (final RubricField field in fields) {
      final RubricGridLine? gridLine = field.gridId == null ? null : gridLines[field.gridId];
      if (gridLine == null) {
        sorted.add((field.zOrder, RubricFieldLine(field))); // ligne simple
        continue;
      }
      final int? cell = field.cell;
      if (cell != null && cell >= 0 && cell < gridLine.cells.length && gridLine.cells[cell] == null) {
        gridLine.cells[cell] = field;
      } else {
        strays.putIfAbsent(gridLine.grid.id, () => []).add(field);
      }
    }
    // Tri stable : à zOrder égal, l'ordre d'ajout est gardé
    final List<(int, double, RubricLine)> indexed = [
      for (int i = 0; i < sorted.length; i++) (i, sorted[i].$1, sorted[i].$2),
    ]..sort((a, b) {
        final int byZ = a.$2.compareTo(b.$2);
        return byZ != 0 ? byZ : a.$1.compareTo(b.$1);
      });

    final List<RubricLine> lines = [];
    for (final (_, _, RubricLine line) in indexed) {
      lines.add(line);
      if (line is RubricGridLine) {
        for (final RubricField stray in strays[line.grid.id] ?? const []) {
          lines.add(RubricFieldLine(stray));
        }
      }
    }
    return lines;
  }

  /// Tous les champs d'une catégorie, dans l'ordre d'affichage (de haut en
  /// bas, et de gauche à droite dans une grille). Les petites valeurs n'y
  /// sont pas (voir RubricField.small).
  Future<List<RubricField>> getFields(String categoryId, [DatabaseExecutor? executor]) async {
    return [
      for (final RubricLine line in await getLines(categoryId, executor))
        ...switch (line) {
          RubricFieldLine(:final field) => [field],
          RubricGridLine() => line.fields,
        },
    ];
  }


  //////////////////////////////////////////////////////
  //                     CHAMPS                       //
  //////////////////////////////////////////////////////

  /// Ajoute un champ. Retourne son ID.
  /// - sans [gridId] : sur sa propre ligne, tout en bas de la catégorie ;
  /// - avec [gridId] et [cell] : dans cette case de la grille.
  /// [style] et [smallType] (petite valeur : null = aucune) ne servent
  /// que pour un type qui peut être en tuile (nombre) ; [shapePath] et
  /// [photoWidth] (null = par défaut) que pour une photo.
  /// Lève une exception si le libellé est vide (doublons acceptés).
  Future<String> addField(
    String categoryId, {
    required String label,
    required RubricFieldType type,
    String? unit,
    RubricFieldStyle style = RubricFieldStyle.line,
    RubricFieldType? smallType,
    String? shapePath,
    int? photoWidth,
    int? gaugeMax,
    String? calendarId,
    String? gridId,
    int? cell,
  }) async {
    final db = await DatabaseHelper().database;
    final String id = await _generateId('rubricFields', _fieldPrefix);
    // Dans une grille : la place est celle de la grille
    double zOrder;
    if (gridId != null) {
      final rows = await db.query('rubricGrids', columns: ['zOrder'], where: 'id = ?', whereArgs: [gridId]);
      zOrder = rows.isEmpty ? 0 : (rows.first['zOrder'] as num).toDouble();
    } else {
      zOrder = await _nextLineZOrder(categoryId);
    }
    await db.insert('rubricFields', RubricField(
      id: id,
      parentCategory: categoryId,
      label: _required(label),
      type: type,
      unit: _unitFor(type, unit),
      zOrder: zOrder,
      gridId: gridId,
      cell: gridId != null ? cell : null,
      style: type.canBeTile ? style : RubricFieldStyle.line,
      shapePath: type == RubricFieldType.photo ? shapePath : null,
      photoWidth: type == RubricFieldType.photo ? _checkPhotoWidth(photoWidth) : null,
      gaugeMax: type == RubricFieldType.gauge ? _checkGaugeMax(gaugeMax) : null,
      calendarId: type == RubricFieldType.date ? calendarId : null,
    ).toMap());
    if (type.canHaveSmall && smallType != null) {
      await _addSmall(db, id, categoryId, label, smallType, zOrder);
    }
    return id;
  }

  /// Modifie le libellé, le type et l'unité d'un champ ; pour un type
  /// qui peut être en tuile, son style et sa petite valeur ([smallType] :
  /// null = aucune → la petite valeur et ses valeurs sont supprimées) ;
  /// pour une photo, sa forme et sa largeur.
  /// Changer de type ne touche PAS aux valeurs déjà écrites dans les
  /// rubriques, SAUF vers ou depuis Photo, ou une forme / largeur de photo
  /// changée : voir [updateClearsValues]. (Passé à un type qui ne peut pas
  /// être en tuile : style et petite valeur sont gardés tels quels, juste
  /// plus affichés.)
  Future<void> updateField(
    RubricField field, {
    required String label,
    required RubricFieldType type,
    String? unit,
    RubricFieldStyle style = RubricFieldStyle.line,
    RubricFieldType? smallType,
    String? shapePath,
    int? photoWidth,
    int? gaugeMax,
    String? calendarId,
  }) async {
    final db = await DatabaseHelper().database;
    final String cleanLabel = _required(label);
    final bool isPhoto = type == RubricFieldType.photo;
    final bool clearValues = updateClearsValues(field,
        type: type, shapePath: shapePath, photoWidth: photoWidth, calendarId: calendarId);
    // Les photos à libérer, notées avant d'effacer les valeurs
    final List<String> photos = clearValues
        ? await RubricService.photoPaths('v.fieldId = ?', [field.id])
        : const [];

    await db.transaction((txn) async {
      await txn.update(
        'rubricFields',
        {
          'label': cleanLabel,
          'type': type.name,
          'unit': _unitFor(type, unit),
          if (type.canBeTile) 'style': style.name,
          'shapePath': isPhoto ? shapePath : null,
          'photoWidth': isPhoto ? _checkPhotoWidth(photoWidth) : null,
          // Jauge : y changé, les x déjà réglés restent (une rubrique jamais
          // touchée suit : x = nouveau y)
          'gaugeMax': type == RubricFieldType.gauge ? _checkGaugeMax(gaugeMax) : null,
          'calendarId': type == RubricFieldType.date ? calendarId : null,
        },
        where: 'id = ?',
        whereArgs: [field.id],
      );
      if (clearValues) {
        await txn.delete('rubricValues', where: 'fieldId = ?', whereArgs: [field.id]);
      }
    });
    await FileStore.releaseAllIfUnused(photos);
    // N'est plus un menu déroulant : ses choix disparaissent (et leurs
    // images, si plus rien ne les utilise)
    if (field.type == RubricFieldType.choice && type != RubricFieldType.choice) {
      for (final RubricChoice choice in await getChoices(field.id)) {
        await deleteChoice(choice);
      }
    }
    if (!type.canHaveSmall) return;

    final RubricField? small = field.small;
    if (smallType == null) {
      // Plus de petite valeur
      if (small != null) await deleteField(small.id);
    } else if (small == null) {
      await _addSmall(db, field.id, field.parentCategory, cleanLabel, smallType, field.zOrder);
    } else {
      // Petite valeur gardée : son type (et son nom, qui suit le champ)
      await db.update('rubricFields', {'type': smallType.name, 'label': _smallLabel(cleanLabel)},
          where: 'id = ?', whereArgs: [small.id]);
    }
  }

  /// Ce changement du champ [field] efface-t-il ses valeurs dans les
  /// rubriques ? Oui si :
  /// - il devient une photo, un menu déroulant, une jauge ou une date, ou
  ///   cesse d'en être une (un texte n'est pas une image, ni un choix…) ;
  /// - c'est une photo et sa forme ou sa largeur change (les photos sont
  ///   découpées à la forme et à la taille : elles ne vont plus) ;
  /// - c'est une date et son calendrier change (il a d'autres mois).
  /// (Pour demander confirmation avant, si des rubriques ont une valeur.)
  bool updateClearsValues(
    RubricField field, {
    required RubricFieldType type,
    String? shapePath,
    int? photoWidth,
    String? calendarId,
  }) {
    const RubricFieldType date = RubricFieldType.date;
    if ((field.type == date) != (type == date)) return true;
    if (type == date) return calendarId != field.calendarId;
    const RubricFieldType photo = RubricFieldType.photo;
    const RubricFieldType choice = RubricFieldType.choice;
    if ((field.type == photo) != (type == photo)) return true;
    if ((field.type == choice) != (type == choice)) return true;
    const RubricFieldType gauge = RubricFieldType.gauge;
    if ((field.type == gauge) != (type == gauge)) return true;
    if (type != photo) return false;
    return (shapePath ?? RubricField.defaultShape) != field.photoShape ||
        _checkPhotoWidth(photoWidth) != _checkPhotoWidth(field.photoWidth);
  }

  /// Maximum de jauge ramené entre les limites (null = par défaut).
  int _checkGaugeMax(int? max) => (max ?? RubricField.defaultGaugeMax)
      .clamp(RubricField.minGaugeMax, RubricField.maxGaugeMax);

  /// Largeur de photo ramenée entre les limites (null = par défaut).
  int _checkPhotoWidth(int? width) => (width ?? RubricField.defaultPhotoWidth)
      .clamp(RubricField.minPhotoWidth, RubricField.maxPhotoWidth);

  /// Crée la petite valeur du champ [parentId] (même catégorie, même place).
  Future<void> _addSmall(Database db, String parentId, String categoryId, String parentLabel,
      RubricFieldType type, double zOrder) async {
    await db.insert('rubricFields', RubricField(
      id: await _generateId('rubricFields', _fieldPrefix),
      parentCategory: categoryId,
      label: _smallLabel(parentLabel),
      type: type,
      zOrder: zOrder,
      parentField: parentId,
    ).toMap());
  }

  /// Nom de la petite valeur d'un champ (jamais affiché dans la rubrique,
  /// mais lisible dans la base).
  String _smallLabel(String parentLabel) => '$parentLabel (petite valeur)';

  /// Supprime un champ, et donc ses valeurs dans toutes les rubriques
  /// (cascade ; ses photos sont libérées). Dans une grille, sa case
  /// devient vide.
  Future<void> deleteField(String id) async {
    final db = await DatabaseHelper().database;
    final List<String> photos = await RubricService.photoPaths('f.id = ?', [id]);
    await db.delete('rubricFields', where: 'id = ?', whereArgs: [id]);
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Une rubrique a-t-elle déjà écrit quelque chose dans ce champ (ou dans
  /// sa petite valeur) ? (Pour demander confirmation avant suppression.)
  Future<bool> fieldHasValues(String fieldId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT 1 FROM rubricValues
      WHERE value != ''
        AND (fieldId = ? OR fieldId IN (SELECT id FROM rubricFields WHERE parentField = ?))
      LIMIT 1
    ''', [fieldId, fieldId]);
    return rows.isNotEmpty;
  }


  //////////////////////////////////////////////////////
  //            CHOIX D'UN MENU DÉROULANT             //
  //////////////////////////////////////////////////////

  // Chaque changement est enregistré tout de suite.

  /// Les choix du menu déroulant [fieldId], de haut en bas.
  Future<List<RubricChoice>> getChoices(String fieldId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricChoices',
        where: 'parentField = ?', whereArgs: [fieldId], orderBy: 'zOrder ASC');
    return rows.map(RubricChoice.fromMap).toList();
  }

  /// Ajoute un choix tout en bas du menu déroulant [fieldId] : un texte
  /// [label] et/ou une image [image] (fichier choisi + recadrage carré).
  /// Lève une exception s'il n'a ni texte ni image.
  Future<void> addChoice(String fieldId, {String? label, ChoiceImage? image}) async {
    final db = await DatabaseHelper().database;
    final String? cleanLabel = _optional(label);
    if (cleanLabel == null && image == null) throw Exception(_emptyChoice);
    final String? imagePath = image == null ? null : await _saveChoiceImage(image);
    await db.insert('rubricChoices', RubricChoice(
      id: await _generateId('rubricChoices', _choicePrefix),
      parentField: fieldId,
      label: cleanLabel,
      imagePath: imagePath,
      zOrder: await _nextZOrder('rubricChoices', 'parentField', fieldId),
    ).toMap());
  }

  /// Modifie un choix : son texte [label], et son image : [newImage]
  /// (remplace l'ancienne), ou [removeImage] (plus d'image), ou rien
  /// (gardée). Les rubriques qui l'ont choisi suivent (elles gardent son
  /// id). Lève une exception s'il n'aurait plus ni texte ni image.
  Future<void> updateChoice(RubricChoice choice,
      {String? label, ChoiceImage? newImage, bool removeImage = false}) async {
    final db = await DatabaseHelper().database;
    final String? cleanLabel = _optional(label);
    final bool keepsImage = newImage == null && !removeImage && choice.imagePath != null;
    if (cleanLabel == null && newImage == null && !keepsImage) throw Exception(_emptyChoice);

    final String? imagePath = newImage != null
        ? await _saveChoiceImage(newImage)
        : (removeImage ? null : choice.imagePath);
    await db.update('rubricChoices', {'label': cleanLabel, 'imagePath': imagePath},
        where: 'id = ?', whereArgs: [choice.id]);
    if (imagePath != choice.imagePath) await FileStore.releaseIfUnused(choice.imagePath);
  }

  /// Supprime un choix : les rubriques qui l'avaient choisi redeviennent
  /// vides, et son image est libérée.
  Future<void> deleteChoice(RubricChoice choice) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await txn.delete('rubricValues',
          where: 'fieldId = ? AND value = ?', whereArgs: [choice.parentField, choice.id]);
      await txn.delete('rubricChoices', where: 'id = ?', whereArgs: [choice.id]);
    });
    await FileStore.releaseIfUnused(choice.imagePath);
  }

  /// Combien de rubriques ont choisi [choice] ? (Pour demander
  /// confirmation avant suppression.)
  Future<int> countRubricsWithChoice(RubricChoice choice) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        // DISTINCT : une rubrique qui l'a choisi dans plusieurs lignes de
        // tableau ne compte qu'une fois
        'SELECT COUNT(DISTINCT rubricId) AS n FROM rubricValues WHERE fieldId = ? AND value = ?',
        [choice.parentField, choice.id]);
    return rows.first['n'] as int;
  }

  /// Enregistre un nouvel ordre des choix ([choiceIds] de haut en bas).
  Future<void> saveChoiceOrder(List<String> choiceIds) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (int i = 0; i < choiceIds.length; i++) {
        await txn.update('rubricChoices', {'zOrder': i.toDouble()},
            where: 'id = ?', whereArgs: [choiceIds[i]]);
      }
    });
  }

  static const String _emptyChoice = 'Un choix a besoin d\'un texte ou d\'une image.';

  /// Recadre l'image d'un choix en carré (selon le recadrage choisi),
  /// la compresse à [choiceImagePixels] px de côté, et l'enregistre dans
  /// le stockage partagé. Retourne son chemin.
  Future<String> _saveChoiceImage(ChoiceImage image) async {
    final Uint8List bytes = await File(image.sourcePath).readAsBytes();
    final EncodedImage? encoded = await Isolate.run(() => processImage(
          bytes, image.crop, choiceImagePixels, choiceImagePixels));
    if (encoded == null) throw Exception("Impossible de lire l'image sélectionnée.");
    return FileStore.save(encoded.bytes, FileStore.photosFolder, encoded.extension);
  }

  /// [text] sans espaces autour ; null s'il est vide.
  String? _optional(String? text) {
    final String clean = (text ?? '').trim();
    return clean.isEmpty ? null : clean;
  }


  //////////////////////////////////////////////////////
  //          TABLEAUX (« grilles » en base)          //
  //////////////////////////////////////////////////////

  /// Ajoute un tableau vide de [columns] colonnes (ramené entre 2 et le
  /// maximum permis par la largeur de la catégorie) tout en bas de la
  /// catégorie. Chaque rubrique de la template y reçoit une ligne vide.
  /// Retourne son ID.
  Future<String> addGrid(String categoryId, int columns) async {
    final db = await DatabaseHelper().database;
    final String id = await _generateId('rubricGrids', _gridPrefix);
    final int checked = _checkColumns(columns, await _categoryWidth(categoryId));
    final double zOrder = await _nextLineZOrder(categoryId);
    await db.transaction((txn) async {
      await txn.insert('rubricGrids', RubricGrid(
        id: id,
        parentCategory: categoryId,
        columns: checked,
        zOrder: zOrder,
      ).toMap());
      // Une ligne vide pour chaque rubrique qui utilise cette template
      final rubrics = await txn.rawQuery('''
        SELECT r.id FROM rubrics r
        JOIN rubricCategories c ON c.parentTemplate = r.templateId
        WHERE c.id = ?
      ''', [categoryId]);
      int next = await RubricService.nextRowNumber(txn);
      for (final rubric in rubrics) {
        await txn.insert('rubricRows', RubricRow(
          id: RubricService.rowIdOf(next++),
          rubricId: rubric['id'] as String,
          gridId: id,
          zOrder: 0,
        ).toMap());
      }
    });
    return id;
  }

  /// Change le nombre de colonnes d'un tableau (ramené entre 2 et le
  /// maximum de sa catégorie). En moins : les colonnes retirées (à
  /// droite) sont supprimées avec leur champ et ses valeurs. Les largeurs
  /// redeviennent égales.
  Future<void> setGridColumns(RubricGrid grid, int columns) async {
    columns = _checkColumns(columns, await _categoryWidth(grid.parentCategory));
    final db = await DatabaseHelper().database;
    final List<String> photos = [];
    await db.transaction((txn) async {
      photos.addAll(await _photoPathsIn(txn, 'f.gridId = ? AND f.cell >= ?', [grid.id, columns]));
      await txn.delete('rubricFields', where: 'gridId = ? AND cell >= ?', whereArgs: [grid.id, columns]);
      await txn.update('rubricGrids', {'columns': columns, 'widths': null},
          where: 'id = ?', whereArgs: [grid.id]);
    });
    grid.columns = columns;
    grid.widths = null;
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Les champs du tableau [grid] qui seraient supprimés en passant à
  /// [columns] colonnes (ceux des colonnes à droite). (Pour demander
  /// confirmation s'ils ont des valeurs.)
  Future<List<String>> fieldsBeyond(RubricGrid grid, int columns) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricFields',
        columns: ['id'], where: 'gridId = ? AND cell >= ?', whereArgs: [grid.id, columns]);
    return [for (final row in rows) row['id'] as String];
  }

  /// La largeur de la carte de la catégorie [categoryId].
  Future<RubricCardWidth> _categoryWidth(String categoryId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('rubricCategories',
        columns: ['width'], where: 'id = ?', whereArgs: [categoryId]);
    if (rows.isEmpty) return RubricCardWidth.full;
    return RubricCardWidth.values.asNameMap()[rows.first['width']] ?? RubricCardWidth.full;
  }

  /// Règle la largeur de chaque case (en part de la ligne ; null = cases
  /// égales).
  Future<void> setGridWidths(String gridId, List<double>? widths) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'rubricGrids',
      {'widths': widths == null ? null : jsonEncode(widths)}, // comme RubricGrid.toMap
      where: 'id = ?',
      whereArgs: [gridId],
    );
  }

  /// « Supprimer le tableau » : le tableau ET ses champs (et donc leurs
  /// valeurs, et ses lignes, dans toutes les rubriques).
  Future<void> deleteGrid(String gridId) async {
    final db = await DatabaseHelper().database;
    final List<String> photos = await RubricService.photoPaths('f.gridId = ?', [gridId]);
    await db.delete('rubricGrids', where: 'id = ?', whereArgs: [gridId]);
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Une rubrique a-t-elle déjà écrit quelque chose dans un champ de cette
  /// grille ? (Pour demander confirmation avant suppression.)
  Future<bool> gridHasValues(String gridId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT 1 FROM rubricValues v
      JOIN rubricFields f ON f.id = v.fieldId
      WHERE f.gridId = ? AND v.value != ''
      LIMIT 1
    ''', [gridId]);
    return rows.isNotEmpty;
  }


  //////////////////////////////////////////////////////
  //                     ORDRE                        //
  //////////////////////////////////////////////////////

  /// Enregistre un nouvel ordre après un glisser-déposer :
  /// [layout] = les catégories d'UN onglet de haut en bas (leur zOrder =
  /// leur rang dans l'onglet), chacune avec ses lignes de
  /// haut en bas. Un champ ou un tableau qui a changé de catégorie y est
  /// rattaché ; un champ qui a changé de colonne, de tableau (ou en est
  /// sorti) aussi.
  /// Valeurs dans les rubriques : gardées, SAUF pour un champ qui entre
  /// dans un tableau, en sort, ou passe d'un tableau à un autre (une case
  /// de tableau a une valeur par ligne, un champ seul une seule) : ses
  /// valeurs sont supprimées (voir changesContainer).
  /// Un tableau déplacé dans une catégorie plus étroite perd ses colonnes
  /// en trop (voir _trimTables).
  Future<void> saveLayout(List<RubricCategoryLines> layout) async {
    final db = await DatabaseHelper().database;
    final List<String> photos = []; // à libérer après la transaction
    // Transaction : tout l'ordre est enregistré d'un coup
    await db.transaction((txn) async {
      for (int c = 0; c < layout.length; c++) {
        await txn.update('rubricCategories', {'zOrder': c.toDouble()},
            where: 'id = ?', whereArgs: [layout[c].categoryId]);
        photos.addAll(await _writeLines(txn, layout[c].categoryId, layout[c].lines));
      }
      for (final RubricCategoryLines entry in layout) {
        photos.addAll(await _trimTables(txn, entry.categoryId));
      }
    });
    await FileStore.releaseAllIfUnused(photos);
  }

  /// Les champs de [layout] qui changent de « contenant » par rapport à
  /// leur place enregistrée : ils entrent dans un tableau, en sortent, ou
  /// passent d'un tableau à un autre. (Leurs valeurs seront supprimées :
  /// pour demander confirmation avant.)
  static List<RubricField> changesContainer(List<RubricCategoryLines> layout) => [
        for (final RubricCategoryLines entry in layout)
          for (final RubricLine line in entry.lines)
            ...switch (line) {
              RubricFieldLine(:final field) => [if (field.gridId != null) field],
              RubricGridLine(:final grid, :final cells) => [
                  for (final RubricField? field in cells)
                    if (field != null && field.gridId != grid.id) field,
                ],
            },
      ];

  /// Écrit la place de chaque ligne de la catégorie [categoryId] :
  /// zOrder = rang de la ligne ; champs seuls hors tableau ; champs d'un
  /// tableau avec leur tableau et leur colonne. La petite valeur d'un
  /// champ le suit (même catégorie, même place).
  /// Un champ qui change de contenant (voir changesContainer) perd ses
  /// valeurs (et celles de sa petite valeur). Retourne les photos de ces
  /// valeurs, à libérer APRÈS la transaction.
  Future<List<String>> _writeLines(Transaction txn, String categoryId, List<RubricLine> lines) async {
    final List<String> photos = [];

    // La petite valeur de [field] : même catégorie et même zOrder que lui
    Future<void> moveSmall(RubricField field, double zOrder) => txn.update(
          'rubricFields',
          {'zOrder': zOrder, 'parentCategory': categoryId},
          where: 'parentField = ?',
          whereArgs: [field.id],
        );

    // Supprime les valeurs de [field] et de sa petite valeur
    Future<void> clearValues(RubricField field) async {
      photos.addAll(await _photoPathsIn(txn, 'f.id = ?', [field.id]));
      await txn.rawDelete('''
        DELETE FROM rubricValues
        WHERE fieldId = ? OR fieldId IN (SELECT id FROM rubricFields WHERE parentField = ?)
      ''', [field.id, field.id]);
    }

    for (int i = 0; i < lines.length; i++) {
      final double zOrder = i.toDouble();
      switch (lines[i]) {
        case RubricFieldLine(:final field):
          if (field.gridId != null) await clearValues(field); // sort d'un tableau
          await txn.update(
            'rubricFields',
            {'zOrder': zOrder, 'parentCategory': categoryId, 'gridId': null, 'cell': null},
            where: 'id = ?',
            whereArgs: [field.id],
          );
          await moveSmall(field, zOrder);
        case RubricGridLine(:final grid, :final cells):
          await txn.update('rubricGrids', {'zOrder': zOrder, 'parentCategory': categoryId},
              where: 'id = ?', whereArgs: [grid.id]);
          for (int cell = 0; cell < cells.length; cell++) {
            final RubricField? field = cells[cell];
            if (field == null) continue;
            // Entre dans ce tableau (venu d'ailleurs)
            if (field.gridId != grid.id) await clearValues(field);
            await txn.update(
              'rubricFields',
              {'zOrder': zOrder, 'parentCategory': categoryId, 'gridId': grid.id, 'cell': cell},
              where: 'id = ?',
              whereArgs: [field.id],
            );
            await moveSmall(field, zOrder);
          }
      }
    }
    return photos;
  }


  //////////////////////////////////////////////////////
  //                    OUTILS                        //
  //////////////////////////////////////////////////////

  /// Retourne [text] sans espaces autour ; exception s'il est vide.
  String _required(String text) {
    final String clean = text.trim();
    if (clean.isEmpty) throw Exception('Le nom est obligatoire.');
    return clean;
  }

  /// L'unité à enregistrer : seulement pour un nombre, et null si vide.
  String? _unitFor(RubricFieldType type, String? unit) {
    if (type != RubricFieldType.number) return null;
    final String clean = (unit ?? '').trim();
    return clean.isEmpty ? null : clean;
  }

  /// Nombre de colonnes ramené entre RubricGrid.minColumns et le maximum
  /// permis par la largeur [width] de la carte.
  int _checkColumns(int columns, RubricCardWidth width) =>
      columns.clamp(RubricGrid.minColumns, RubricGrid.maxColumnsFor(width));

  /// Position juste en dessous du dernier élément de [parentValue]
  /// (0 s'il n'y en a pas encore).
  Future<double> _nextZOrder(String table, String parentColumn, String parentValue) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT MAX(zOrder) AS m FROM $table WHERE $parentColumn = ?', [parentValue]);
    final num? max = rows.first['m'] as num?;
    return max == null ? 0 : max.toDouble() + 1;
  }

  /// Position d'une nouvelle ligne tout en bas de la catégorie (après ses
  /// champs ET ses grilles).
  Future<double> _nextLineZOrder(String categoryId) async {
    final double afterFields = await _nextZOrder('rubricFields', 'parentCategory', categoryId);
    final double afterGrids = await _nextZOrder('rubricGrids', 'parentCategory', categoryId);
    return afterFields > afterGrids ? afterFields : afterGrids;
  }

  /// Génère un ID incrémental (ex. « rubricField_00012 »).
  Future<String> _generateId(String table, String prefix) async {
    final db = await DatabaseHelper().database;
    return _formatId(prefix, await _nextNumber(db, table, prefix));
  }

  /// Le numéro suivant le plus grand id de [table].
  Future<int> _nextNumber(DatabaseExecutor db, String table, String prefix) async {
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS m FROM $table $notTutorial')).first['m'] as String?;
    return lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
  }

  /// « prefix » + numéro sur 5 chiffres (ex. rubricField_00012).
  String _formatId(String prefix, int number) =>
      prefix + number.toString().padLeft(5, '0');
}
