import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/chronology_export.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';


//////////////////////////////////////////////////////
//              EXPORT (FICHIER .mytho)             //
//////////////////////////////////////////////////////

/// Fabrique un fichier d'échange `.mytho` : un ZIP qui contient
/// ```
///   manifest.json  ← format, version, date, objet de départ
///   data.json      ← les lignes de la base, table par table
///   files/…        ← les images utilisées, rangées comme dans le
///                    dossier de l'appli (backgrounds/, photos/,
///                    user_graphism/folder/…)
/// ```
/// Dans data.json, les ids sont ceux d'ORIGINE (l'import en donnera de
/// nouveaux), et chaque chemin d'image est remplacé par son chemin DANS
/// le ZIP (« files/backgrounds/1a2b….png »). Les images de l'appli
/// (« lib/graphism/… ») gardent leur chemin : elles existent partout.
///
/// Ce qui part avec chaque objet :
/// - dossier   : ses sous-dossiers (tous niveaux), notes, fiches,
///               rubriques, cartes, scènes ;
/// - scène, frise, calendrier : voir ChronologyExport ;
/// - fiche / template : ses pages et leurs zones (texte, photo, jauge,
///               menu déroulant avec ses choix) ;
/// - rubrique  : ses valeurs, et sa template de rubrique ;
/// - template de rubrique : ses catégories, leurs champs (avec les choix des
///               menus déroulants), et le calendrier de ses champs Date ;
/// - carte     : ses pins ;
/// - dictionnaire : ses mots ;
/// - partout   : les dictionnaires des mots cités dans les textes (en
///               entier, avec tous leurs mots), les images utilisées, les designs d'icônes perso, les
///               jauges perso (types de jauge) et les formes perso.
class ExportService {
  /// Version du format .mytho (à augmenter si le contenu change, pour que
  /// l'import sache relire les anciens fichiers).
  /// 2 : scènes, frises et calendriers ; photos, menus déroulants et dates
  /// des rubriques.
  static const int formatVersion = 2;

  /// Extension des fichiers d'échange.
  static const String extension = 'mytho';

  /// Table de la base d'un objet, selon le début de son id.
  static String tableOf(String id) {
    if (id.startsWith('folder_')) return 'folders';
    if (id.startsWith('note_')) return 'notes';
    if (id.startsWith('sheet_')) return 'sheets';
    if (id.startsWith('map_')) return 'maps';
    if (id.startsWith('template_')) return 'templates';
    if (id.startsWith('rubricTemplate_')) return 'rubricTemplates';
    if (id.startsWith('rubric_')) return 'rubrics';
    if (id.startsWith('dictionary_')) return 'dictionaries';
    if (id.startsWith('scene_')) return 'scenes';
    if (id.startsWith('timeline_')) return 'timelines';
    if (id.startsWith('calendar_')) return 'calendars';
    throw Exception('Cet objet ne peut pas être exporté.');
  }

  /// Fabrique le contenu du fichier .mytho de l'objet [rootId] (n'importe
  /// lequel : voir [tableOf]).
  Future<Uint8List> buildExport(String rootId) async {
    final Database db = await DatabaseHelper().database;
    final String rootTable = tableOf(rootId);

    // Les lignes exportées, table par table (copies modifiables)
    final Map<String, List<Map<String, Object?>>> tables = {};

    /// Lit les lignes de [table] dont [column] vaut l'un des [ids], et les
    /// ajoute à l'export. Retourne leurs ids.
    Future<List<String>> collect(String table, String column, List<String> ids) async {
      final List<Map<String, Object?>> rows = await whereIn(db, table, column, ids);
      tables.putIfAbsent(table, () => []).addAll(rows);
      return [for (final row in rows) row['id'] as String];
    }

    // ── 1. L'objet de départ ──
    await collect(rootTable, 'id', [rootId]);

    // ── 2. Dossier : tout son contenu, niveau par niveau ──
    final List<String> folderIds = rootTable == 'folders' ? [rootId] : [];
    List<String> level = List.of(folderIds);
    while (level.isNotEmpty) {
      level = await collect('folders', 'parentFolder', level); // sous-dossiers
      folderIds.addAll(level);
    }
    if (rootTable == 'folders') {
      await collect('notes', 'parentFolder', folderIds);
      await collect('sheets', 'parentFolder', folderIds);
      await collect('rubrics', 'parentFolder', folderIds);
      await collect('maps', 'parentFolder', folderIds);
    }

    // ── 2 bis. Rubriques : leurs valeurs, et leur template (toujours
    //    exportée avec elles ; à l'import, une template identique déjà
    //    présente est réutilisée : voir ImportService) ──
    final List<String> rubricIds = _ids(tables['rubrics']);
    // (Les valeurs n'ont pas de colonne « id » : lues sans collect)
    tables.putIfAbsent('rubricValues', () => [])
        .addAll(await whereIn(db, 'rubricValues', 'rubricId', rubricIds));
    // Leurs lignes de tableau
    await collect('rubricRows', 'rubricId', rubricIds);
    final Set<String> alreadyThere = _ids(tables['rubricTemplates']).toSet();
    final List<String> rubricTemplateIds = {
      for (final rubric in tables['rubrics'] ?? <Map<String, Object?>>[])
        rubric['templateId'] as String,
    }.where((id) => !alreadyThere.contains(id)).toList();
    await collect('rubricTemplates', 'id', rubricTemplateIds);

    // ── 3. Pages (des fiches et des template), puis leurs zones ──
    final List<String> sheetIds = _ids(tables['sheets']);
    final List<String> templateIds = _ids(tables['templates']);
    final List<String> pageIds = [
      ...await collect('pages', 'parentSheet', sheetIds),
      ...await collect('pages', 'parentTemplate', templateIds),
    ];
    await collect('textZones', 'parentPage', pageIds);
    await collect('photoZones', 'parentPage', pageIds);
    await collect('ratingZones', 'parentPage', pageIds);
    // Menus déroulants, puis leurs choix
    final List<String> choiceZoneIds = await collect('choiceZones', 'parentPage', pageIds);
    await collect('zoneChoices', 'parentZone', choiceZoneIds);

    // ── 3 bis. Template de rubrique : ses onglets, ses catégories, puis
    //    leurs lignes en grille, leurs champs, et les choix des menus
    //    déroulants ──
    await collect('rubricTabs', 'parentTemplate', _ids(tables['rubricTemplates']));
    final List<String> categoryIds =
        await collect('rubricCategories', 'parentTemplate', _ids(tables['rubricTemplates']));
    await collect('rubricGrids', 'parentCategory', categoryIds);
    final List<String> fieldIds = await collect('rubricFields', 'parentCategory', categoryIds);
    await collect('rubricChoices', 'parentField', fieldIds);

    // ── 3 ter. Scènes, frises et calendriers (après les rubriques : leurs
    //    champs Date ont besoin d'un calendrier) ──
    await ChronologyExport(db, tables, rootTable, rootId).collect();

    // ── 4. Pins des cartes ──
    await collect('pins', 'parentMap', _ids(tables['maps']));

    // ── 4 bis. Dictionnaires : celui de départ (avec ses mots), et ceux
    //    des mots cités dans les textes exportés (en entier, avec tous
    //    leurs mots). Une définition peut citer un mot d'un AUTRE
    //    dictionnaire : on recommence tant qu'un nouveau dictionnaire
    //    arrive. ──
    await collect('dictionaryWords', 'parentDictionary', _ids(tables['dictionaries']));
    while (true) {
      // Les mots cités dans tous les textes exportés jusqu'ici
      final Set<String> citedWords = _citedWordIds(tables);
      // Leurs dictionnaires, s'ils ne sont pas déjà dans l'export
      final Set<String> known = _ids(tables['dictionaries']).toSet();
      final List<Map<String, Object?>> wordRows =
          await whereIn(db, 'dictionaryWords', 'id', citedWords.toList());
      final List<String> newDictionaries = {
        for (final row in wordRows) row['parentDictionary'] as String,
      }.where((id) => !known.contains(id)).toList();
      if (newDictionaries.isEmpty) break; // plus rien de nouveau
      await collect('dictionaries', 'id', newDictionaries);
      await collect('dictionaryWords', 'parentDictionary', newDictionaries);
    }

    // ── 5. Jauges perso (types de jauge) utilisées par les zones ──
    // (les jauges de l'appli, « builtin_… », existent partout)
    final List<String> ratingIds = {
      for (final zone in tables['ratingZones'] ?? <Map<String, Object?>>[])
        zone['ratingId'] as String,
    }.where((id) => !id.startsWith('builtin_')).toList();
    await collect('ratings', 'id', ratingIds);

    // ── 6. Images : copiées dans le ZIP, chemins remplacés ──
    final _FilePacker files = _FilePacker(await AppStorage.root());
    _packColumns(tables['pages'], ['backgroundPath'], files);
    _packColumns(tables['photoZones'], ['photoPath', 'shapePath'], files);
    _packColumns(tables['zoneChoices'], ['imagePath'], files);
    _packColumns(tables['notes'], ['bannerPath', 'bannerOriginalPath'], files);
    _packColumns(tables['maps'], ['imagePath'], files);
    _packColumns(tables['ratings'], ['emptyPath', 'fullPath', 'outlinePath'], files);
    _packColumns(
        tables['scenes'], ['bannerPath', 'bannerOriginalPath', 'timelineImagePath'], files);
    _packColumns(tables['sceneParticipants'], ['imagePath'], files);
    _packColumns(tables['calendarMonths'], ['imagePath'], files);
    _packColumns(tables['rubricFields'], ['shapePath'], files);
    _packColumns(tables['rubricChoices'], ['imagePath'], files);
    // (Ici, seules certaines lignes contiennent un chemin d'image)
    final Set<Object?> photoFields = {
      for (final field in tables['rubricFields']!)
        if (field['type'] == 'photo') field['id'],
    };
    _packColumns([
      for (final value in tables['rubricValues']!)
        if (photoFields.contains(value['fieldId'])) value,
      for (final field in tables['sceneFields']!)
        if (field['type'] == 'photo') field,
      for (final item in tables['calendarEventItems']!)
        if (item['kind'] == 'image') item,
    ], ['value'], files);
    // Images insérées dans le texte des notes et des scènes
    for (final row in [...?tables['notes'], ...?tables['scenes']]) {
      row['content'] = _packNoteImages(row['content'] as String?, files);
    }

    // ── 7. Designs d'icônes perso utilisés ──
    final List<Map<String, String>> designs = [];
    const Map<String, ObjectKind> kindOfTable = {
      'folders': ObjectKind.folder,
      'notes': ObjectKind.note,
      'sheets': ObjectKind.sheet,
      'rubrics': ObjectKind.rubric,
      'pins': ObjectKind.pin,
      // (Pas les cartes : elles n'ont plus de designs)
    };
    for (final MapEntry<String, ObjectKind> entry in kindOfTable.entries) {
      // Les designs différents utilisés dans cette table
      final Set<String> used = {
        for (final row in tables[entry.key] ?? <Map<String, Object?>>[])
          if (row['iconDesign'] case final String design) design,
        // L'icône d'un évènement ou d'une scène est aussi un dessin de pin
        if (entry.value == ObjectKind.pin)
          for (final row in [...tables['calendarEvents']!, ...?tables['scenes']])
            if (row['icon'] case final String design) design,
      };
      for (final String design in used) {
        // Pas de fichier dans user_graphism : design de l'appli
        final List<File> designFiles = await UserGraphism.designFiles(entry.value, design);
        if (designFiles.isEmpty) continue;
        designs.add({'kind': entry.value.name, 'name': design});
        for (final File file in designFiles) {
          files.add(file.path);
        }
      }
    }

    // ── 8. Le ZIP ──
    final Map<String, Object?> rootRow = tables[rootTable]!.first;
    final Map<String, Object?> manifest = {
      'format': 'mythopolis',
      'formatVersion': formatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'root': {'table': rootTable, 'id': rootId, 'name': rootRow['name']},
      // Designs perso exportés (kind = objet, name = nom du design)
      'designs': designs,
    };
    final Map<String, Object?> data = {'tables': tables};

    // Lecture des images (chemin dans le ZIP → contenu)
    final Map<String, Uint8List> fileBytes = {};
    for (final MapEntry<String, String> entry in files.entries.entries) {
      final File file = File(entry.value);
      if (await file.exists()) fileBytes[entry.key] = await file.readAsBytes();
    }

    // Compression dans un autre fil (isolate) : l'appli ne se fige pas
    return Isolate.run(() {
      final Archive archive = Archive();
      // JSON indenté : lisible à l'œil si on ouvre le ZIP
      const JsonEncoder json = JsonEncoder.withIndent('  ');
      archive.addFile(ArchiveFile.bytes('manifest.json', utf8.encode(json.convert(manifest))));
      archive.addFile(ArchiveFile.bytes('data.json', utf8.encode(json.convert(data))));
      fileBytes.forEach((name, bytes) => archive.addFile(ArchiveFile.bytes(name, bytes)));
      return ZipEncoder().encodeBytes(archive);
    });
  }


  //////////////////////////////////////////////////////
  //                   OUTILS                         //
  //////////////////////////////////////////////////////

  /// Les textes Quill qui peuvent citer un mot du dictionnaire : table →
  /// ses colonnes de texte.
  static const Map<String, List<String>> _quillColumns = {
    'notes': ['content'],
    'textZones': ['content', 'placeholder'],
    'pins': ['content'],
    'rubricValues': ['value'],
    'dictionaryWords': ['definition'],
    'scenes': ['content'],
    'sceneParticipants': ['effect'],
    'calendarEvents': ['description'],
  };

  /// Les ids des mots du dictionnaire cités dans les textes de [tables]
  /// (liens `"https://word_00012"`, cherchés directement dans le texte), et
  /// ceux qui décrivent une saison.
  static Set<String> _citedWordIds(Map<String, List<Map<String, Object?>>> tables) {
    final RegExp wordLink = RegExp(r'"https://(word_(?:tuto_)?\d+)"');
    final Set<String> found = {
      for (final season in tables['calendarSeasons']!)
        if (season['wordId'] case final String word) word,
    };
    _quillColumns.forEach((table, columns) {
      for (final row in tables[table] ?? <Map<String, Object?>>[]) {
        for (final String column in columns) {
          final Object? text = row[column];
          if (text is! String) continue;
          for (final RegExpMatch match in wordLink.allMatches(text)) {
            found.add(match.group(1)!);
          }
        }
      }
    });
    return found;
  }

  /// Les ids d'une liste de lignes (liste vide si null).
  static List<String> _ids(List<Map<String, Object?>>? rows) =>
      [for (final row in rows ?? <Map<String, Object?>>[]) row['id'] as String];

  /// Lignes de [table] dont [column] vaut l'un des [ids], en COPIES
  /// modifiables. Par paquets de 500 (SQLite limite le nombre de « ? »).
  static Future<List<Map<String, Object?>>> whereIn(
    Database db,
    String table,
    String column,
    List<Object> ids,
  ) async {
    final List<Map<String, Object?>> result = [];
    for (int start = 0; start < ids.length; start += 500) {
      final List<Object> chunk = ids.sublist(start, (start + 500).clamp(0, ids.length));
      final String marks = List.filled(chunk.length, '?').join(', ');
      final rows = await db.query(table, where: '$column IN ($marks)', whereArgs: chunk);
      result.addAll(rows.map((row) => Map<String, Object?>.of(row)));
    }
    return result;
  }

  /// Remplace, dans chaque ligne, les chemins des [columns] par leur
  /// chemin dans le ZIP (et note le fichier à y copier).
  static void _packColumns(
    List<Map<String, Object?>>? rows,
    List<String> columns,
    _FilePacker files,
  ) {
    for (final row in rows ?? <Map<String, Object?>>[]) {
      for (final String column in columns) {
        if (row[column] case final String path) row[column] = files.add(path);
      }
    }
  }

  /// Texte d'une note ou d'une scène (Delta JSON) : chaque image insérée
  /// (`{"insert": {"image": "chemin"}}`) prend son chemin dans le ZIP.
  static String? _packNoteImages(String? content, _FilePacker files) {
    if (content == null || content.isEmpty) return content;
    final Object? ops = jsonDecode(content);
    if (ops is! List) return content;
    for (final Object? op in ops) {
      if (op is Map && op['insert'] is Map) {
        final Map insert = op['insert'] as Map;
        if (insert['image'] case final String path) insert['image'] = files.add(path);
      }
    }
    return jsonEncode(ops);
  }
}


/// Liste des fichiers à mettre dans le ZIP : chemin dans le ZIP →
/// chemin sur le disque. Un fichier utilisé plusieurs fois n'y est
/// qu'une fois.
class _FilePacker {
  /// Dossier de l'appli (les chemins dans le ZIP sont relatifs à lui).
  final Directory root;

  /// Chemin dans le ZIP → chemin sur le disque.
  final Map<String, String> entries = {};

  _FilePacker(this.root);

  /// Ajoute le fichier [path] et retourne son chemin dans le ZIP.
  /// Les images de l'appli (« lib/… ») ne sont pas copiées : leur chemin
  /// est gardé tel quel.
  String add(String path) {
    if (!UserGraphism.isUserFile(path)) return path;
    // Rangé comme dans le dossier de l'appli (ex. backgrounds/x.png) ;
    // un fichier hors de ce dossier va dans « other/ »
    final String relative = p.isWithin(root.path, path)
        ? p.relative(path, from: root.path)
        : p.join('other', p.basename(path));
    // Toujours des « / » dans un ZIP, même sous Windows
    final String entry = 'files/${p.split(relative).join('/')}';
    entries[entry] = path;
    return entry;
  }
}
