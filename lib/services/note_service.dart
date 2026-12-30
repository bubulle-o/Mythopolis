import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:path/path.dart' as p;



//////////////////////////////////////////////////////
//                    SINGLETON                     //
//////////////////////////////////////////////////////


/// Service responsable de toutes les opérations CRUD sur les notes.
/// Communique directement avec la base de données via DatabaseHelper.
///
/// Les images d'une note (bannière recadrée, bannière d'origine, images
/// insérées dans le texte) sont dans le stockage PARTAGÉ (FileStore) :
/// une note dupliquée réutilise les mêmes fichiers. On ne supprime donc
/// jamais un fichier directement : on met la base à jour, puis
/// FileStore.releaseIfUnused l'efface s'il ne sert plus nulle part.
class NoteService {

  static final NoteService _instance = NoteService._internal();
  factory NoteService() => _instance;
  NoteService._internal();


  //////////////////////////////////////////////////////
  //                      CRUD                        //
  //////////////////////////////////////////////////////

  /// Crée une note dans un dossier et retourne son ID. Lève une exception
  /// si une note du même nom existe déjà dans ce dossier.
  Future<String> createNote(String noteName, String parentFolder, String? iconPath) async {
    final db = await DatabaseHelper().database;
    // Nom nettoyé, non vide et libre dans ce dossier (voir checkFreeName)
    final String name =
        await checkFreeName(table: 'notes', name: noteName, parentFolder: parentFolder);

    String id = await _generateId();
    Note note = Note(id, name, parentFolder, iconPath, null, null, null, BannerAlignment.center,
        lastModified: LastModified.now(),
        // Couleurs par défaut du thème actif, enregistrées pour de bon
        iconColors: newIconColors(ObjectKind.note, Note.defaultIconDesign));
    await db.insert('notes', note.toMap());
    return id;
  }

  /// Génère un ID unique incrémental au format "note_00001".
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    String? lastId =
        (await db.rawQuery('select MAX(id) from notes $notTutorial')).first['MAX(id)'] as String?;
    int nextId = lastId == null ? 1 : int.parse(lastId.substring(5)) + 1;
    return "note_${nextId.toString().padLeft(5, '0')}";
  }

  /// Charge une note par son ID. Lève une exception si elle est introuvable.
  Future<Note> loadNote(String id) async {
    final db = await DatabaseHelper().database;
    return await db.rawQuery('SELECT * FROM notes WHERE id = ?', [id]).then((maps) {
      if (maps.isNotEmpty) return Note.fromMap(maps.first);
      throw Exception("Cette note n'existe plus.");
    });
  }

  /// Met à jour le nom, le dossier parent ou le contenu d'une note.
  /// Les paramètres null conservent la valeur actuelle.
  /// Lève une exception si le nom est vide ou déjà pris à la destination
  /// par une AUTRE note (voir checkFreeName).
  Future<void> changeNote(String id, String? newName, String? newParent, String? newContent) async {
    final db = await DatabaseHelper().database;
    Note note = await loadNote(id);
    newParent ??= note.parentFolder;
    newContent ??= note.content;
    // Nom nettoyé, non vide, et libre à la destination pour UNE AUTRE note
    // (déplacer une note là où une autre porte son nom est refusé)
    final String name = await checkFreeName(
      table: 'notes',
      name: newName ?? note.name,
      parentFolder: newParent,
      exceptId: id,
    );

    await db.update(
      'notes',
      {'name': name, 'parentFolder': newParent, 'content': newContent},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Enregistre seulement le TEXTE d'une note (Delta JSON), sans rien
  /// recharger : une seule écriture en base. Utilisé par la sauvegarde
  /// automatique de l'éditeur, appelée souvent (voir NoteEditScreen).
  Future<void> saveContent(String id, String content) async {
    final db = await DatabaseHelper().database;
    await db.update('notes', {'content': content}, where: 'id = ?', whereArgs: [id]);
  }

  /// Duplique une note dans le même dossier : « nom (copie) » (ou
  /// « nom (copie 2) »… : deux notes d'un dossier ne peuvent pas avoir le
  /// même nom), avec son texte et sa bannière.
  /// Les fichiers (bannière, images) sont PARTAGÉS : la copie pointe vers
  /// les mêmes, rien n'est recopié sur le disque.
  /// Retourne l'ID de la copie.
  Future<String> duplicateNote(String id) async {
    final db = await DatabaseHelper().database;
    final Note source = await loadNote(id);

    // Premier nom libre dans le dossier
    final Set<String> names = (await db.rawQuery(
      'SELECT name FROM notes WHERE parentFolder = ?', [source.parentFolder],
    )).map((row) => row['name'] as String).toSet();
    String name = '${source.name} (copie)';
    int number = 2;
    while (names.contains(name)) {
      name = '${source.name} (copie $number)';
      number++;
    }

    final String newId = await _generateId();
    final Note copy = Note(newId, name, source.parentFolder, source.iconPath,
        source.content, source.bookmarks, source.bannerPath, source.bannerAlignment,
        bannerOriginalPath: source.bannerOriginalPath,
        lastModified: LastModified.now(),
        // Même icône que l'original
        iconDesign: source.iconDesign,
        iconColors: source.iconColors);
    await db.insert('notes', copy.toMap());
    // La copie garde les étiquettes de l'original
    await TagService().copyTags(id, newId);
    return newId;
  }

  /// Enregistre l'apparence de l'icône d'une note (design + couleurs).
  Future<void> setIconStyle(String id, IconStyle style) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'notes',
      {'iconDesign': style.design, 'iconColors': IconStyle.encodeColors(style.colors)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Supprime une note, puis libère ses images (effacées seulement si
  /// aucune autre note ne les utilise). Les scènes liées à cette note
  /// gardent une copie de son texte et de sa bannière.
  Future<void> deleteNote(String id) async {
    final db = await DatabaseHelper().database;
    final Note note = await loadNote(id);
    await SceneService().keepNotes([id]);
    await db.delete('notes', where: 'id = ?', whereArgs: [id]);
    // Liens vers cette note → texte (voir LinkCleaner)
    await LinkCleaner.removeDeadLinks();
    // Bannières et images du texte : vérifiées toutes ensemble (une
    // lecture de la base)
    await FileStore.releaseAllIfUnused(filesOf(
      bannerPath: note.bannerPath,
      bannerOriginalPath: note.bannerOriginalPath,
      content: note.content,
    ));
  }


  //////////////////////////////////////////////////////
  //              FICHIERS D'UNE NOTE                 //
  //////////////////////////////////////////////////////

  /// Tous les fichiers utilisés par une note : bannière, bannière
  /// d'origine et images insérées dans son texte.
  /// (Prend les colonnes séparément pour servir aussi à FolderService,
  /// qui lit directement les lignes de la base.)
  static List<String> filesOf({
    String? bannerPath,
    String? bannerOriginalPath,
    String? content,
  }) {
    return [
      ?bannerPath,         // ajouté seulement s'il n'est pas null
      ?bannerOriginalPath,
      ...imagePathsInContent(content),
    ];
  }

  /// Chemins des images insérées dans le texte d'une note.
  ///
  /// Le texte est un Delta JSON : une liste d'opérations. Une image est
  /// une opération de la forme {"insert": {"image": "chemin"}, ...}.
  /// Retourne une liste vide si le texte est vide ou illisible.
  static List<String> imagePathsInContent(String? content) {
    if (content == null || content.isEmpty) return [];
    try {
      final List<dynamic> operations = jsonDecode(content) as List<dynamic>;
      final List<String> paths = [];
      for (final operation in operations) {
        if (operation is! Map) continue;
        final insert = operation['insert'];
        if (insert is Map && insert['image'] is String) {
          paths.add(insert['image'] as String);
        }
      }
      return paths;
    } catch (_) {
      return [];
    }
  }


  ///////////////////////////////////////////////////
  //                 Bannière                      //
  ///////////////////////////////////////////////////

  /// Nouvelle bannière à partir de l'image [sourcePath] et de la zone
  /// [crop] choisie dans l'outil de recadrage :
  /// - l'image d'origine est gardée entière (pour « Recadrer » plus tard),
  ///   allégée si besoin (voir lightenOriginal) ;
  /// - la version recadrée est enregistrée en 2400 × 300 px (8:1), JPEG
  ///   ou PNG selon la transparence.
  /// Les anciennes images sont libérées ensuite.
  Future<void> setBanner(String id, String sourcePath, CropArea crop) async {
    final db = await DatabaseHelper().database;
    final Note note = await loadNote(id);
    final banner = await saveBannerFiles(sourcePath, crop);

    await db.update(
      'notes',
      {'bannerPath': banner.cropped, 'bannerOriginalPath': banner.original},
      where: 'id = ?',
      whereArgs: [id],
    );

    // Anciennes images : effacées si plus rien ne les utilise
    await FileStore.releaseIfUnused(note.bannerPath);
    await FileStore.releaseIfUnused(note.bannerOriginalPath);
  }

  /// Enregistre les deux fichiers d'une nouvelle bannière et retourne leurs
  /// chemins. Sert aussi aux scènes (SceneService).
  Future<({String original, String cropped})> saveBannerFiles(
      String sourcePath, CropArea crop) async {
    final Uint8List bytes = await File(sourcePath).readAsBytes();

    // 1. Image d'origine, allégée (dans un isolate : l'écran ne se fige pas)
    final String found = p.extension(sourcePath).replaceFirst('.', '').toLowerCase();
    final String extension = found.isEmpty ? 'jpg' : found;
    final EncodedImage? light = await Isolate.run(
      () => lightenOriginal(bytes, extension, kBannerOriginalMaxSide),
    );
    if (light == null) throw Exception("Impossible de lire l'image");
    final String original =
        await FileStore.save(light.bytes, FileStore.bannersFolder, light.extension);

    // 2. Version recadrée, à partir de l'image choisie ([crop] est mesuré
    //    sur elle, pas sur la version allégée)
    return (original: original, cropped: await saveCroppedBanner(bytes, crop));
  }

  /// Recadre la bannière à partir de son image d'origine (inchangée), avec
  /// la nouvelle zone [crop]. L'ancienne version recadrée est libérée.
  Future<void> recropBanner(String id, CropArea crop) async {
    final db = await DatabaseHelper().database;
    final Note note = await loadNote(id);
    final String? source = bannerSourceOf(note);
    if (source == null) return;

    final Uint8List bytes = await File(source).readAsBytes();
    final String bannerPath = await saveCroppedBanner(bytes, crop);

    await db.update(
      'notes',
      {'bannerPath': bannerPath},
      where: 'id = ?',
      whereArgs: [id],
    );
    await FileStore.releaseIfUnused(note.bannerPath);
  }

  /// Image sur laquelle on recadre : l'origine si on l'a, sinon (bannière
  /// ajoutée avant cette version) la bannière elle-même.
  static String? bannerSourceOf(Note note) => note.bannerOriginalPath ?? note.bannerPath;

  /// Recadre [bytes] selon [crop], réduit en 2400 × 300 et enregistre dans
  /// le dossier des bannières. Le calcul se fait dans un isolate (en
  /// parallèle) pour ne pas figer l'écran.
  Future<String> saveCroppedBanner(Uint8List bytes, CropArea crop) async {
    final EncodedImage? encoded = await Isolate.run(
      () => processImage(bytes, crop, kNoteBannerFileWidth, kNoteBannerFileHeight),
    );
    if (encoded == null) throw Exception("Impossible de lire l'image");
    return FileStore.save(encoded.bytes, FileStore.bannersFolder, encoded.extension);
  }

  /// Retire la bannière (et son origine) de la note.
  Future<void> removeBanner(String id) async {
    final db = await DatabaseHelper().database;
    final Note note = await loadNote(id);

    await db.update(
      'notes',
      {'bannerPath': null, 'bannerOriginalPath': null},
      where: 'id = ?',
      whereArgs: [id],
    );
    await FileStore.releaseIfUnused(note.bannerPath);
    await FileStore.releaseIfUnused(note.bannerOriginalPath);
  }


  ///////////////////////////////////////////////////
  //            Images dans le texte               //
  ///////////////////////////////////////////////////

  /// Importe une image à insérer dans une note : recadrée selon [crop],
  /// réduite pour que son plus grand côté fasse au plus 1600 px (jamais
  /// agrandie), JPEG ou PNG selon la transparence. Retourne le chemin du
  /// fichier, à mettre dans le texte de la note.
  ///
  /// Le fichier n'est rattaché à rien en base : s'il n'est finalement pas
  /// gardé (note non enregistrée, image supprimée du texte), le ménage
  /// du démarrage l'effacera.
  Future<String> importNoteImage(String sourcePath, CropArea crop) async {
    final Uint8List bytes = await File(sourcePath).readAsBytes();

    // Taille finale : celle de la zone recadrée, réduite si trop grande
    final double ratio =
        math.min(1, kNoteImageMaxSide / math.max(crop.width, crop.height));
    final int width = math.max(1, (crop.width * ratio).round());
    final int height = math.max(1, (crop.height * ratio).round());

    final EncodedImage? encoded = await Isolate.run(
      () => processImage(bytes, crop, width, height),
    );
    if (encoded == null) throw Exception("Impossible de lire l'image");
    return FileStore.save(encoded.bytes, FileStore.noteImagesFolder, encoded.extension);
  }


  //////////////////////////////////////////////////////
  //                   RECHERCHE                      //
  //////////////////////////////////////////////////////

  /// Colonnes lues pour une LISTE de notes (grilles des dossiers,
  /// recherche, choix des liens) : tout SAUF le texte (`content`), la
  /// seule colonne lourde. Ces écrans n'affichent que le nom et l'icône.
  /// Dans les notes ainsi chargées, `content` vaut donc null : le texte
  /// n'est lu qu'à l'ouverture de la note (loadNote, voir NoteReadScreen).
  static const String _listColumns =
      'id, name, parentFolder, iconPath, bookmarks, bannerPath, bannerAlignment, '
      'bannerOriginalPath, lastModified, iconDesign, iconColors';

  /// Retourne toutes les notes d'un dossier, SANS leur texte (voir
  /// [_listColumns]).
  Future<List<Note>> getNotesFromFolder(String parentFolder) async {
    final db = await DatabaseHelper().database;
    final folder = FavoriteService.inFolder(parentFolder);
    List<Map<String, Object?>> maps = await db.rawQuery(
        'SELECT $_listColumns FROM notes WHERE ${folder.where}', folder.args);
    return maps.map((data) => Note.fromMap(data)).toList();
  }

  /// Retourne toutes les notes de l'appli, SANS leur texte (voir
  /// [_listColumns]).
  Future<List<Note>> getAllNotes() async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps = await db.rawQuery('SELECT $_listColumns FROM notes');
    return maps.map((data) => Note.fromMap(data)).toList();
  }
}
