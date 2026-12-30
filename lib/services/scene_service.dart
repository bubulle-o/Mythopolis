import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/services/scene_time_rules.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/services/timeline_rules.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

/// Service des scènes, et des frises où elles sont (table
/// `sceneTimelines` : une ligne = une scène sur une frise).
class SceneService {

  static final SceneService _instance = SceneService._internal();
  factory SceneService() => _instance;
  SceneService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// La scène [id]. Erreur si elle n'existe plus.
  Future<Scene> loadScene(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('scenes', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw Exception("Cette scène n'existe plus.");
    return Scene.fromMap(rows.first);
  }

  /// Colonnes lues pour une LISTE de scènes : seulement de quoi afficher le
  /// nom et l'icône. Le reste (texte…) est lu à l'ouverture (loadScene).
  static const List<String> _listColumns = [
    'id', 'name', 'parentFolder', 'color', 'timelineImagePath', 'icon', 'lastModified',
  ];

  /// Les scènes du dossier [parentFolder], de A à Z.
  Future<List<Scene>> getScenesFromFolder(String parentFolder) async {
    final db = await DatabaseHelper().database;
    final folder = FavoriteService.inFolder(parentFolder);
    final rows = await db.query('scenes',
        columns: _listColumns,
        where: folder.where,
        whereArgs: folder.args,
        orderBy: 'name COLLATE NOCASE');
    return rows.map(Scene.fromMap).toList();
  }

  /// Toutes les scènes (recherche, liens internes), de A à Z.
  Future<List<Scene>> getAllScenes() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('scenes', columns: _listColumns);
    return sortRows(rows).map(Scene.fromMap).toList();
  }

  /// Les scènes de la frise [timelineId], de A à Z.
  Future<List<Scene>> getScenesOfTimeline(String timelineId) async {
    final db = await DatabaseHelper().database;
    final String columns = _listColumns.map((column) => 'scenes.$column').join(', ');
    final rows = await db.rawQuery('''
      SELECT $columns FROM scenes
      JOIN sceneTimelines ON sceneTimelines.sceneId = scenes.id
      WHERE sceneTimelines.timelineId = ?
    ''', [timelineId]);
    return sortRows(rows).map(Scene.fromMap).toList();
  }


  //////////////////////////////////////////////////////
  //                    ÉCRITURE                      //
  //////////////////////////////////////////////////////

  /// Crée une scène dans le dossier [parentFolder], sur les frises
  /// [timelineIds] (aucune : liste vide). Erreur si le nom est vide ou pris,
  /// ou si ces frises ne peuvent pas partager une scène (voir
  /// TimelineRules).
  Future<Scene> createScene(String name, String parentFolder, List<String> timelineIds) async {
    final Scene scene = Scene(
      id: await _generateId(),
      name: await checkFreeName(table: 'scenes', name: name, parentFolder: parentFolder),
      parentFolder: parentFolder,
      lastModified: LastModified.now(),
    );
    await _checkTimelines(timelineIds);
    await _insert(scene, timelineIds);
    return scene;
  }

  /// Les IDs des frises de la scène [id].
  Future<List<String>> getTimelineIds(String id) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('sceneTimelines', where: 'sceneId = ?', whereArgs: [id]);
    return [for (final row in rows) row['timelineId'] as String];
  }

  /// Met la scène [id] sur les frises [timelineIds], et seulement elles.
  /// Erreur si elles ne peuvent pas partager une scène, ou si leur
  /// calendrier ne va pas avec sa date. Elle garde sa date même sans frise ;
  /// sur une frise qu'elle quitte, elle perd ses positions.
  Future<void> setTimelines(String id, List<String> timelineIds) async {
    await _checkTimelines(timelineIds, dateCalendar: (await loadScene(id)).time?.calendarId);
    final List<String> before = await getTimelineIds(id);
    // (Vérifie aussi le temps : une durée dépend du calendrier des frises)
    await SceneTimeRules.apply((txn) async {
      for (final String left in before.where((t) => !timelineIds.contains(t))) {
        await SceneTimeService().forgetPositions(txn, id, timelineId: left);
        await txn.delete('sceneTimelines',
            where: 'sceneId = ? AND timelineId = ?', whereArgs: [id, left]);
      }
      for (final String added in timelineIds.where((t) => !before.contains(t))) {
        await txn.insert('sceneTimelines', {'sceneId': id, 'timelineId': added});
      }
    });
  }

  /// Erreur si les frises [timelineIds] ne peuvent pas partager une scène,
  /// dont la date est écrite dans le calendrier [dateCalendar] (null = pas
  /// de date).
  Future<void> _checkTimelines(List<String> timelineIds, {String? dateCalendar}) async {
    final Map<String, String> groupOf = await TimelineRules.groups();
    final Set<String?> groups = {for (final id in timelineIds) groupOf[id]};
    if (groups.length > 1) {
      throw Exception('Les calendriers de ces frises ne sont pas associés.');
    }
    if (dateCalendar == null || groups.isEmpty) return;
    if ((await TimelineRules.calendarGroups())[dateCalendar] != groups.first) {
      throw Exception("La date de cette scène est d'un calendrier qui n'est pas associé à "
          'cette frise. Enlève d\'abord sa date.');
    }
  }

  /// Renomme et/ou déplace la scène [id]. Un paramètre null ne change pas.
  Future<void> changeScene(String id, {String? name, String? parentFolder}) async {
    final Scene scene = await loadScene(id);
    final String newParent = parentFolder ?? scene.parentFolder;
    final String newName = await checkFreeName(
      table: 'scenes',
      name: name ?? scene.name,
      parentFolder: newParent,
      exceptId: id,
    );
    await _update(id, {'name': newName, 'parentFolder': newParent});
  }

  /// Change la couleur de la scène [id], sur son icône et sur la frise
  /// (null = aucune).
  Future<void> setColor(String id, int? color) => _update(id, {'color': color});

  /// Change le dessin de la scène [id], dans les calendriers et sur la frise
  /// (null = aucun).
  Future<void> setIcon(String id, String? icon) => _update(id, {'icon': icon});

  /// Copie la scène [id] (« nom (copie) », même dossier), avec tout ce
  /// qu'elle contient, ses frises et ses étiquettes, mais PAS son temps ni
  /// ses positions. (Les images sont partagées, pas recopiées.)
  Future<void> duplicateScene(String id) async {
    final Scene source = await loadScene(id);

    // Premier nom libre dans le dossier
    final Set<String> names = {
      for (final scene in await getScenesFromFolder(source.parentFolder)) scene.name,
    };
    String name = '${source.name} (copie)';
    for (int number = 2; names.contains(name); number++) {
      name = '${source.name} (copie $number)';
    }

    final Scene copy = Scene(
      id: await _generateId(),
      name: name,
      parentFolder: source.parentFolder,
      color: source.color,
      lastModified: LastModified.now(),
      summary: source.summary,
      content: source.content,
      bannerPath: source.bannerPath,
      bannerOriginalPath: source.bannerOriginalPath,
      noteId: source.noteId,
      status: source.status,
      place: source.place,
      placeTarget: source.placeTarget,
      timelineImagePath: source.timelineImagePath,
      icon: source.icon,
    );
    await _insert(copy, await getTimelineIds(id));
    await SceneParticipantService().copyAll(id, copy.id);
    await SceneFieldService()
        .addAll(copy.id, await SceneFieldService().getFields(id), withValues: true);
    await TagService().copyTags(id, copy.id);
  }

  /// Supprime la scène [id] ; elle quitte aussi ses frises (ON DELETE
  /// CASCADE). Si elle y était entre A et C, A reste avant C. Les liens vers
  /// elle redeviennent du texte. Sa note liée n'est jamais supprimée.
  Future<void> deleteScene(String id) async {
    final db = await DatabaseHelper().database;
    final Scene scene = await loadScene(id);
    await db.transaction((txn) async {
      await SceneTimeService().forgetPositions(txn, id);
      await txn.delete('scenes', where: 'id = ?', whereArgs: [id]);
    });
    await LinkCleaner.removeDeadLinks();
    await _releaseFiles(scene);
    await FileStore.releaseIfUnused(scene.timelineImagePath);
  }


  //////////////////////////////////////////////////////
  //                TEXTE ET NOTE LIÉE                //
  //////////////////////////////////////////////////////

  /// Enregistre ce qui est écrit dans la scène [id] : résumé, texte et lieu
  /// (null = vide).
  Future<void> saveTexts(
    String id, {
    required String? summary,
    required String? content,
    required String? place,
  }) =>
      _update(id, {'summary': summary, 'content': content, 'place': place});

  /// Lie la scène [id] à la note [noteId]. Le texte et la bannière de la
  /// scène sont EFFACÉS (l'écran prévient avant).
  Future<void> linkNote(String id, String noteId) async {
    final Scene scene = await loadScene(id);
    await _update(id, {
      'noteId': noteId,
      'content': null,
      'bannerPath': null,
      'bannerOriginalPath': null,
    });
    await _releaseFiles(scene);
  }

  /// Enlève la note liée de la scène [id] : rien n'est copié, la note reste
  /// dans son dossier.
  Future<void> unlinkNote(String id) => _update(id, {'noteId': null});

  /// À appeler AVANT de supprimer les notes [noteIds] : les scènes liées à
  /// l'une d'elles gardent une copie de son texte et de sa bannière.
  Future<void> keepNotes(List<String> noteIds) async {
    final db = await DatabaseHelper().database;
    await db.rawUpdate('''
      UPDATE scenes SET
        content = (SELECT content FROM notes WHERE notes.id = scenes.noteId),
        bannerPath = (SELECT bannerPath FROM notes WHERE notes.id = scenes.noteId),
        bannerOriginalPath =
          (SELECT bannerOriginalPath FROM notes WHERE notes.id = scenes.noteId),
        noteId = NULL
      WHERE noteId IN (${List.filled(noteIds.length, '?').join(', ')})
    ''', noteIds);
  }


  //////////////////////////////////////////////////////
  //                     BANNIÈRE                     //
  //////////////////////////////////////////////////////

  // La bannière de la scène elle-même (celle d'une note liée se change
  // dans la note). Mêmes fichiers et mêmes règles que NoteService.

  /// Nouvelle bannière : image [sourcePath], recadrée selon [crop].
  Future<void> setBanner(String id, String sourcePath, CropArea crop) async {
    final Scene scene = await loadScene(id);
    final banner = await NoteService().saveBannerFiles(sourcePath, crop);
    await _update(id, {
      'bannerPath': banner.cropped,
      'bannerOriginalPath': banner.original,
    });
    await FileStore.releaseAllIfUnused([scene.bannerPath, scene.bannerOriginalPath]);
  }

  /// Recadre la bannière à partir de son image d'origine.
  Future<void> recropBanner(String id, CropArea crop) async {
    final Scene scene = await loadScene(id);
    final String? source = bannerSourceOf(scene);
    if (source == null) return;
    final String cropped =
        await NoteService().saveCroppedBanner(await File(source).readAsBytes(), crop);
    await _update(id, {'bannerPath': cropped});
    await FileStore.releaseIfUnused(scene.bannerPath);
  }

  /// Image sur laquelle on recadre : l'origine, sinon la bannière.
  static String? bannerSourceOf(Scene scene) => scene.bannerOriginalPath ?? scene.bannerPath;

  /// Retire la bannière.
  Future<void> removeBanner(String id) async {
    final Scene scene = await loadScene(id);
    await _update(id, {'bannerPath': null, 'bannerOriginalPath': null});
    await FileStore.releaseAllIfUnused([scene.bannerPath, scene.bannerOriginalPath]);
  }


  //////////////////////////////////////////////////////
  //              ENCADRÉ ET APPARENCE                //
  //////////////////////////////////////////////////////

  Future<void> setStatus(String id, SceneStatus status) => _update(id, {'status': status.name});

  /// Relie le lieu de la scène [id] à l'objet [target] (null = plus relié).
  Future<void> setPlaceTarget(String id, String? target) => _update(id, {'placeTarget': target});

  /// Côté de l'image d'une scène, en pixels, au plus : carrée (son icône la
  /// montre en entier, la frise en rond).
  static const int timelineImagePixels = 1024;

  /// Sa qualité en JPEG, sur 100.
  static const int _timelineImageQuality = 95;

  /// Son image : [sourcePath], recadrée en carré selon [crop]. Retourne le
  /// chemin de l'image enregistrée.
  Future<String> setTimelineImage(String id, String sourcePath, CropArea crop) async {
    final Uint8List bytes = await File(sourcePath).readAsBytes();
    // Jamais agrandie : ça ne la rendrait pas plus nette, au contraire
    final int side = crop.width.round().clamp(1, timelineImagePixels);
    // Calcul en parallèle (isolate), pour ne pas figer l'écran
    final EncodedImage? encoded = await Isolate.run(
        () => processImage(bytes, crop, side, side, jpegQuality: _timelineImageQuality));
    if (encoded == null) throw Exception("Impossible de lire l'image");
    final String path =
        await FileStore.save(encoded.bytes, FileStore.photosFolder, encoded.extension);
    await _replaceTimelineImage(id, path);
    return path;
  }

  Future<void> removeTimelineImage(String id) => _replaceTimelineImage(id, null);

  /// Met l'image [path], puis efface l'ancienne si plus rien ne l'utilise.
  Future<void> _replaceTimelineImage(String id, String? path) async {
    final Scene scene = await loadScene(id);
    await _update(id, {'timelineImagePath': path});
    await FileStore.releaseIfUnused(scene.timelineImagePath);
  }


  //////////////////////////////////////////////////////
  //                      OUTILS                      //
  //////////////////////////////////////////////////////

  /// Change les colonnes [values] de la scène [id].
  Future<void> _update(String id, Map<String, Object?> values) async {
    final db = await DatabaseHelper().database;
    await db.update('scenes', values, where: 'id = ?', whereArgs: [id]);
  }

  /// Efface les images que la scène [scene] utilisait (bannière, images du
  /// texte), si plus rien ne les utilise.
  Future<void> _releaseFiles(Scene scene) => FileStore.releaseAllIfUnused(NoteService.filesOf(
        bannerPath: scene.bannerPath,
        bannerOriginalPath: scene.bannerOriginalPath,
        content: scene.content,
      ));

  /// Ajoute une scène et ses frises, tout ou rien (transaction).
  Future<void> _insert(Scene scene, List<String> timelineIds) async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await txn.insert('scenes', scene.toMap());
      for (final String timelineId in timelineIds) {
        await txn.insert('sceneTimelines', {'sceneId': scene.id, 'timelineId': timelineId});
      }
    });
  }

  /// Génère un ID unique : « scene_00001 », puis le plus grand numéro + 1.
  Future<String> _generateId() async {
    const String prefix = 'scene_';
    final db = await DatabaseHelper().database;
    final String? lastId =
        (await db.rawQuery('SELECT MAX(id) AS last FROM scenes $notTutorial')).first['last'] as String?;
    final int nextId = lastId == null ? 1 : int.parse(lastId.substring(prefix.length)) + 1;
    return prefix + nextId.toString().padLeft(5, '0');
  }
}
