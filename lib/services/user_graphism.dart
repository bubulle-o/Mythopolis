import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:mythopolis/models/rating.dart';
import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/rating_images.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:path/path.dart' as p;


//////////////////////////////////////////////////////
//        IMAGES AJOUTÉES PAR L'UTILISATEUR         //
//////////////////////////////////////////////////////

/// Une nouvelle couche d'icône : son image (PNG) et si elle se colorie.
typedef NewLayer = ({Uint8List png, bool colorable});

/// Les images ajoutées par l'utilisateur depuis l'appli : designs
/// d'icônes (dossiers, notes, fiches, rubriques, pins), jauges, formes
/// des zones photo.
///
/// lib/graphism/ est figé dans l'appli une fois compilée : ces images vont
/// donc dans le dossier de l'appli (voir AppStorage), sous
/// `user_graphism/`, rangées comme lib/graphism et avec les MÊMES règles
/// de nom (voir graphism.md) :
/// ```
///   user_graphism/folder/      folder_<design>_<n>.png…
///   user_graphism/note/        note_<design>_<n>.png…
///   user_graphism/sheet/     sheet_<design>_<n>.png, …_<n>_end.png
///   user_graphism/rubric/      rubric_sceau_<design>.png, rubric_sceau_<design>_2.png, rubric_<design>_1.png…
///   user_graphism/pin/         pin_<design>_<n>.png…
///   user_graphism/rating/      <nom>_empty.png, _full.png, _line.png
///   user_graphism/photo_zone/  <nom>.png
/// ```
/// Les catalogues (IconCatalog, ShapeCatalog) lisent les deux endroits.
///
/// Seules ces images-là peuvent être supprimées. Les objets qui les
/// utilisaient reprennent alors l'apparence par défaut.
class UserGraphism {
  UserGraphism._();

  // Sous-dossiers (mêmes noms que les préfixes des images)
  static const String folderKind = 'folder';
  static const String sheetKind = 'sheet';
  static const String noteKind = 'note';
  static const String rubricKind = 'rubric';
  static const String pinKind = 'pin';
  static const String ratingKind = 'rating';
  static const String shapeKind = 'photo_zone';

  /// Forme utilisée à la place d'une forme supprimée.
  static const String defaultShape = 'lib/graphism/photo_zone/circle.png';

  /// Sous-dossier [kind] des images de l'utilisateur (créé si besoin).
  static Future<Directory> folder(String kind) =>
      AppStorage.folder(p.join(AppStorage.userGraphism, kind));

  /// Le chemin est-il une image de l'utilisateur ? (Les images de l'appli
  /// commencent par « lib/ ».)
  static bool isUserFile(String path) => !path.startsWith('lib/');

  /// Nom d'un fichier sans dossier ni extension
  /// (« …/folder_lune_1.png » → « folder_lune_1 »).
  static String nameOf(String path) => p.basenameWithoutExtension(path);

  /// Les fichiers supprimés pendant cette session (chemins en minuscules :
  /// Windows ne distingue pas les majuscules).
  /// Pourquoi : sous Windows, un fichier supprimé peut rester VISIBLE dans
  /// son dossier un moment (le temps qu'un autre programme, comme
  /// l'antivirus ou l'indexation, le lâche). Les listes d'images ignorent
  /// donc ces fichiers (voir isDeleted), sans attendre qu'ils disparaissent.
  static final Set<String> _deleted = {};

  /// Clé d'un chemin dans [_deleted].
  static String _key(String path) => p.normalize(path).toLowerCase();

  /// Le fichier a-t-il été supprimé par l'appli ? (Il peut encore
  /// apparaître dans son dossier : à ignorer.)
  static bool isDeleted(String path) => _deleted.contains(_key(path));

  /// Supprime un fichier de l'utilisateur et s'en souvient (voir [_deleted]).
  static Future<void> _deleteFile(File file) async {
    await file.delete();
    _deleted.add(_key(file.path));
  }

  /// Écrit un fichier de l'utilisateur. Un fichier recréé avec le nom d'un
  /// fichier supprimé redevient visible.
  static Future<void> _writeFile(String path, Uint8List bytes) async {
    _deleted.remove(_key(path));
    await File(path).writeAsBytes(bytes);
  }

  /// Vide le cache des images : une image remplacée ou supprimée ne doit
  /// plus être affichée.
  static void refreshImages() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }


  //////////////////////////////////////////////////////
  //                NOM D'UN DESIGN                   //
  //////////////////////////////////////////////////////

  /// Nom tapé → nom de fichier : espaces au début / à la fin retirés, les
  /// autres espaces deviennent des « _ » (« ma lune » → « ma_lune »).
  static String cleanName(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), '_');

  /// Noms interdits : ils ont déjà un sens dans les noms d'images.
  static const Set<String> _reserved = {'default', 'background', 'fond', 'scroll', 'ribbon'};

  /// Vérifie un nom (déjà nettoyé par [cleanName]). Retourne le message
  /// d'erreur à afficher, ou null si le nom est bon.
  /// [taken] : les noms déjà pris (comparés sans tenir compte des
  /// majuscules).
  /// [rubric] : design de rubrique → le nom ne peut pas commencer par
  /// « sceau » (réservé aux images des sceaux, rubric_sceau_…).
  static String? checkName(String name, Iterable<String> taken, {bool rubric = false}) {
    if (name.isEmpty) return 'Le nom est obligatoire.';
    if (rubric && name.toLowerCase().startsWith('sceau')) {
      return 'Le nom d\'un design de rubrique ne peut pas commencer par « sceau ».';
    }
    // Caractères interdits dans un nom de fichier, et « # » (couche non
    // coloriable), « . » (extension), « % » (encodage)
    if (RegExp(r'[\\/:*?"<>|#.%]').hasMatch(name)) {
      return 'Caractères interdits : \\ / : * ? " < > | # . %';
    }
    final String lower = name.toLowerCase();
    if (_reserved.contains(lower)) return '« $name » est réservé.';
    // Un morceau comme « 2 » ou « d2 » serait pris pour un numéro de couche
    if (lower.split('_').any((part) => RegExp(r'^[d#]*\d+$').hasMatch(part))) {
      return 'Le nom ne doit pas contenir de mot comme « 2 » ou « d2 » '
          '(pris pour un numéro de couche).';
    }
    if (taken.any((other) => other.toLowerCase() == lower)) {
      return 'Ce nom est déjà pris.';
    }
    return null;
  }


  //////////////////////////////////////////////////////
  //              DESIGNS D'ICÔNES                    //
  //////////////////////////////////////////////////////

  /// Enregistre un design en couches de [kind] (dossier, rubrique, pin…) :
  /// une image par couche, du fond vers l'avant.
  /// - [onDefault] = false : couches numérotées à partir de 1
  ///   (`<objet>_<design>_1.png`, `_2`…) ;
  /// - [onDefault] = true : posées sur l'image par défaut, numérotées à
  ///   partir de 2 avec un « d » (`<objet>_<design>_d2.png`…).
  /// - [onDefaultSeal] = true (rubriques, motif rond) : couches d'un
  ///   SCEAU, numérotées à partir de 2, posées sur rubric_sceau_default :
  ///   `rubric_sceau_<design>_2.png`…
  /// - [noteInShape] = true (notes, image dans la forme) : numérotées à
  ///   partir de 4 (`note_<design>_4.png`…) : note_default_1 à 3 sont
  ///   ajoutés dessous automatiquement.
  /// - [sheetInFrame] = true (fiches, image dans la forme) : numérotées à
  ///   partir de 2, SANS « d » (sheet_default_1 est ajouté dessous
  ///   automatiquement), et la dernière finit par `_end` (sheet_default_2,
  ///   le cadre, est posé par-dessus) : `sheet_<design>_2.png`, …,
  ///   `sheet_<design>_4_end.png`.
  /// Une couche non coloriable a un « # » devant son numéro.
  static Future<void> saveLayeredDesign(
    ObjectKind kind,
    String design,
    List<NewLayer> layers, {
    bool onDefault = false,
    bool onDefaultSeal = false,
    bool sheetInFrame = false,
    bool noteInShape = false,
  }) async {
    final Directory dir = await folder(kind.name);
    // Début du nom : « rubric_sceau_<design> » pour un sceau, sinon
    // « <objet>_<design> »
    final String start = onDefaultSeal ? 'rubric_sceau_$design' : '${kind.name}_$design';
    for (int i = 0; i < layers.length; i++) {
      final NewLayer layer = layers[i];
      // Numéro de la 1re couche : 4 (note dans la forme), 2 (posées sur
      // un default), sinon 1
      final int first = noteInShape ? 4 : ((onDefault || onDefaultSeal || sheetInFrame) ? 2 : 1);
      final int number = first + i;
      final String marks = '${onDefault ? 'd' : ''}${layer.colorable ? '' : '#'}';
      // Dernière couche d'une fiche « dans la forme » : « _end »
      final String end = sheetInFrame && i == layers.length - 1 ? '_end' : '';
      final String fileName = '${start}_$marks$number$end.png';
      await _writeFile(p.join(dir.path, fileName), layer.png);
    }
    await _reloadIcons();
  }

  /// Enregistre un sceau de rubrique d'une seule image :
  /// `rubric_sceau_<design>.png`, ou `rubric_sceau_<design>_#.png` s'il
  /// n'est pas coloriable.
  static Future<void> saveSeal(String design, NewLayer seal) async {
    final Directory dir = await folder(rubricKind);
    final String fileName = 'rubric_sceau_$design${seal.colorable ? '' : '_#'}.png';
    await _writeFile(p.join(dir.path, fileName), seal.png);
    await _reloadIcons();
  }

  /// Une seule fois : les designs que l'utilisateur avait ajoutés pour les
  /// CARTES (user_graphism/map/, images map_…) passent aux RUBRIQUES
  /// (user_graphism/rubric/, images rubric_…), les cartes n'ayant plus
  /// de designs. Rien à faire si le dossier map/ n'existe pas (ou plus).
  /// À appeler avant IconCatalog.load.
  static Future<void> moveMapDesignsToRubrics() async {
    final Directory old =
        Directory(p.join((await AppStorage.root()).path, AppStorage.userGraphism, 'map'));
    if (!await old.exists()) return;
    final Directory dir = await folder(rubricKind);
    await for (final FileSystemEntity entity in old.list()) {
      if (entity is! File) continue;
      final String fileName = p.basename(entity.path);
      // « map_… » → « rubric_… » (seul le début du nom change)
      final String renamed =
          fileName.startsWith('map_') ? 'rubric_${fileName.substring('map_'.length)}' : fileName;
      final String target = p.join(dir.path, renamed);
      // (Un fichier du même nom déjà là : on garde celui des rubriques)
      if (await File(target).exists()) {
        await entity.delete();
      } else {
        await entity.rename(target);
      }
    }
    await old.delete(recursive: true);
  }

  /// Table de la base où sont les objets d'un type.
  static String _table(ObjectKind kind) => switch (kind) {
        ObjectKind.folder => 'folders',
        ObjectKind.note => 'notes',
        ObjectKind.sheet => 'sheets',
        // (Pas de design pour les cartes : jamais utilisé)
        ObjectKind.map => 'maps',
        ObjectKind.rubric => 'rubrics',
        // (Pas de design de l'utilisateur : jamais utilisé)
        ObjectKind.rubricTemplate => 'rubricTemplates',
        ObjectKind.pin => 'pins',
        ObjectKind.sheetTemplate => 'templates',
        // (Pas de design pour les dictionnaires : jamais utilisé)
        ObjectKind.dictionary => 'dictionaries',
        // (Pas de design pour les calendriers : jamais utilisé)
        ObjectKind.calendar => 'calendars',
        // (Pareil pour les frises et les scènes)
        ObjectKind.timeline => 'timelines',
        ObjectKind.scene => 'scenes',
      };

  /// Les dessins de pins servent aussi d'icône aux évènements des calendriers
  /// et aux scènes (colonne « icon » de ces tables).
  static const List<String> _tablesWithPinIcon = ['calendarEvents', 'scenes'];

  /// Nombre d'objets qui utilisent le design.
  static Future<int> countDesignUses(ObjectKind kind, String design) async {
    final db = await DatabaseHelper().database;
    int count = 0;
    for (final (String table, String column) in [
      (_table(kind), 'iconDesign'),
      if (kind == ObjectKind.pin)
        for (final String table in _tablesWithPinIcon) (table, 'icon'),
    ]) {
      final rows =
          await db.rawQuery('SELECT COUNT(*) AS n FROM $table WHERE $column = ?', [design]);
      count += rows.first['n'] as int;
    }
    return count;
  }

  /// Le dessin de pin [design] change de nom, ou n'existe plus ([newName]
  /// null) : les évènements et les scènes qui l'ont pour icône suivent.
  static Future<void> _changePinIcon(String design, String? newName) async {
    final db = await DatabaseHelper().database;
    for (final String table in _tablesWithPinIcon) {
      await db.update(table, {'icon': newName}, where: 'icon = ?', whereArgs: [design]);
    }
  }

  /// Les images d'un design de l'utilisateur : couches numérotées, ou
  /// sceau d'une rubrique (d'une image ou en couches). Liste vide si le
  /// design est un design de l'appli (pas dans user_graphism).
  static Future<List<File>> designFiles(ObjectKind kind, String design) async {
    final Directory dir = await folder(kind.name);
    final List<File> files = [];
    await for (final FileSystemEntity entity in dir.list()) {
      // (Sauf les fichiers déjà supprimés, voir isDeleted)
      if (entity is File &&
          !isDeleted(entity.path) &&
          isDesignFile(kind, design, nameOf(entity.path))) {
        files.add(entity);
      }
    }
    return files;
  }

  /// Le fichier [fileName] (sans extension) est-il une image du design
  /// [design] de [kind] ? Couches numérotées (`<objet>_<design>_2`,
  /// `…_d#3`, `…_4_end`), ou sceau d'une rubrique
  /// (`rubric_sceau_<design>`, `…_#`, `…_2`).
  static bool isDesignFile(ObjectKind kind, String design, String fileName) {
    final String name = RegExp.escape(design);
    // (« _end » : dernière couche d'une fiche « dans la forme »)
    final RegExp layered = RegExp('^${kind.name}_${name}_[d#]*\\d+(_end)?\$');
    final RegExp seal = RegExp('^rubric_sceau_$name(_#|_#?\\d+)?\$');
    return layered.hasMatch(fileName) || (kind == ObjectKind.rubric && seal.hasMatch(fileName));
  }

  /// Supprime un design de l'utilisateur : ses images, puis les objets
  /// qui l'utilisaient reprennent le design et les couleurs par défaut.
  static Future<void> deleteDesign(ObjectKind kind, String design) async {
    // Les images du design (voir designFiles)
    // (Retenues comme supprimées : la liste relue ne les montre plus, même
    // si Windows les laisse encore un moment dans le dossier)
    for (final File file in await designFiles(kind, design)) {
      await _deleteFile(file);
    }

    // Objets qui l'utilisaient : valeurs par défaut (NULL, voir modèles)
    final db = await DatabaseHelper().database;
    await db.rawUpdate(
        'UPDATE ${_table(kind)} SET iconDesign = NULL, iconColors = NULL WHERE iconDesign = ?',
        [design]);
    if (kind == ObjectKind.pin) await _changePinIcon(design, null);
    await _reloadIcons();
  }

  /// Renomme un design de l'utilisateur [oldName] → [newName] (déjà
  /// nettoyé et vérifié, voir checkName) : ses images sont renommées
  /// (seul le nom du design change dans le nom du fichier), et les objets
  /// qui l'utilisaient suivent le nouveau nom (ils gardent leurs couleurs).
  /// Si un fichier ne peut pas être renommé, ceux déjà renommés reprennent
  /// leur ancien nom : le design n'est jamais coupé en deux.
  static Future<void> renameDesign(ObjectKind kind, String oldName, String newName) async {
    final List<(File, String)> done = []; // (fichier renommé, son ancien chemin)
    try {
      for (final File file in await designFiles(kind, oldName)) {
        final String fileName = nameOf(file.path);
        // Seul le début change : « rubric_sceau_<nom> » ou « <objet>_<nom> »
        final String oldStart = fileName.startsWith('rubric_sceau_$oldName')
            ? 'rubric_sceau_$oldName'
            : '${kind.name}_$oldName';
        final String newStart = oldStart == 'rubric_sceau_$oldName'
            ? 'rubric_sceau_$newName'
            : '${kind.name}_$newName';
        final String newPath = p.join(p.dirname(file.path),
            '$newStart${fileName.substring(oldStart.length)}${p.extension(file.path)}');
        // (Un nom de fichier supprimé avant, réutilisé : redevient visible)
        _deleted.remove(_key(newPath));
        done.add((await file.rename(newPath), file.path));
      }
    } catch (e) {
      // Retour en arrière : chaque fichier reprend son ancien nom
      for (final (File renamed, String oldPath) in done.reversed) {
        try {
          await renamed.rename(oldPath);
        } catch (_) {}
      }
      await _reloadIcons();
      throw Exception('Impossible de renommer les images du design.');
    }

    // Objets qui l'utilisaient : nouveau nom (couleurs inchangées)
    final db = await DatabaseHelper().database;
    await db.rawUpdate('UPDATE ${_table(kind)} SET iconDesign = ? WHERE iconDesign = ?',
        [newName, oldName]);
    if (kind == ObjectKind.pin) await _changePinIcon(oldName, newName);
    await _reloadIcons();
  }

  /// Relit la liste des designs et vide le cache des images.
  static Future<void> _reloadIcons() async {
    await IconCatalog.load();
    refreshImages();
  }


  //////////////////////////////////////////////////////
  //                     JAUGES                       //
  //////////////////////////////////////////////////////

  /// Enregistre une jauge de l'utilisateur : images vide et pleine
  /// (obligatoires), bord (facultatif). Avec un bord, la jauge se colorie
  /// comme les jauges de l'appli (pleine = fond, bord = contour, vide).
  /// Retourne son ID (`user_<nom>`).
  static Future<String> saveRating({
    required String displayName,
    required String fileName,
    required Uint8List empty,
    required Uint8List full,
    Uint8List? line,
  }) async {
    final Directory dir = await folder(ratingKind);
    final String emptyPath = p.join(dir.path, '${fileName}_empty.png');
    final String fullPath = p.join(dir.path, '${fileName}_full.png');
    final String? linePath = line == null ? null : p.join(dir.path, '${fileName}_line.png');
    await _writeFile(emptyPath, empty);
    await _writeFile(fullPath, full);
    if (linePath != null) await _writeFile(linePath, line!);

    final Rating rating = Rating(
      id: 'user_$fileName',
      name: displayName,
      emptyPath: emptyPath,
      fullPath: fullPath,
      outlinePath: linePath,
      isBuiltIn: false,
    );
    final db = await DatabaseHelper().database;
    await db.insert('ratings', rating.toMap());
    refreshImages();
    return rating.id;
  }

  /// Nombre de jauges posées (zones) qui utilisent la jauge.
  static Future<int> countRatingUses(String ratingId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM ratingZones WHERE ratingId = ?', [ratingId]);
    return rows.first['n'] as int;
  }

  /// Supprime une jauge de l'utilisateur. Les zones qui l'utilisaient
  /// prennent la première jauge de l'appli (par ordre de nom).
  static Future<void> deleteRating(Rating rating) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT id FROM ratings WHERE isBuiltIn = 1 ORDER BY name LIMIT 1');
    final String? fallback = rows.isEmpty ? null : rows.first['id'] as String;
    if (fallback != null) {
      await db.rawUpdate(
          'UPDATE ratingZones SET ratingId = ? WHERE ratingId = ?', [fallback, rating.id]);
    }
    // (Sans jauge de l'appli, les zones sont supprimées avec elle)
    await db.delete('ratings', where: 'id = ?', whereArgs: [rating.id]);

    // Ses images (seulement des fichiers, jamais des images de l'appli)
    for (final String? path in [rating.emptyPath, rating.fullPath, rating.outlinePath]) {
      if (path == null || !isUserFile(path)) continue;
      final File file = File(path);
      if (await file.exists()) await _deleteFile(file);
    }
    RatingImages.forget(rating.id);
    refreshImages();
  }

  /// Renomme une jauge de l'utilisateur : seul le nom AFFICHÉ change (son
  /// ID et ses fichiers gardent l'ancien nom, invisible pour
  /// l'utilisateur). [newName] est déjà vérifié (voir checkName).
  static Future<void> renameRating(Rating rating, String newName) async {
    final db = await DatabaseHelper().database;
    await db.update('ratings', {'name': newName}, where: 'id = ?', whereArgs: [rating.id]);
  }


  //////////////////////////////////////////////////////
  //              FORMES DES ZONES PHOTO              //
  //////////////////////////////////////////////////////

  /// Enregistre une forme de l'utilisateur (`nom.png`), recréée en gris.
  /// Retourne son chemin. (Sert à la création ET à l'import.)
  static Future<String> saveShape(String name, Uint8List png) async {
    final Directory dir = await folder(shapeKind);
    final String path = p.join(dir.path, '$name.png');
    // On enregistre une copie GRISE : seule la forme (la transparence)
    // compte, pas les couleurs de l'image choisie
    await _writeFile(path, await ShapeCatalog.toGrey(png));
    return path;
  }

  /// Nombre de zones photo qui utilisent la forme.
  static Future<int> countShapeUses(String shapePath) async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS n FROM photoZones WHERE shapePath = ?', [shapePath]);
    return rows.first['n'] as int;
  }

  /// Supprime une forme de l'utilisateur. Les zones qui l'utilisaient
  /// prennent la forme par défaut (cercle).
  static Future<void> deleteShape(String shapePath) async {
    final db = await DatabaseHelper().database;
    await db.rawUpdate(
        'UPDATE photoZones SET shapePath = ? WHERE shapePath = ?', [defaultShape, shapePath]);
    final File file = File(shapePath);
    // (Retenue comme supprimée : la liste relue ne la montre plus, voir
    // isDeleted)
    if (await file.exists()) await _deleteFile(file);
    ShapeCatalog.forget(shapePath);
    refreshImages();
  }

  /// Renomme une forme de l'utilisateur en [newName] (déjà nettoyé et
  /// vérifié, voir checkName) : le fichier devient `<newName>.png`, et les
  /// zones photo qui l'utilisaient suivent. Retourne le nouveau chemin.
  static Future<String> renameShape(String shapePath, String newName) async {
    final String newPath = p.join(p.dirname(shapePath), '$newName.png');
    try {
      _deleted.remove(_key(newPath)); // nom réutilisé : redevient visible
      await File(shapePath).rename(newPath);
    } catch (_) {
      throw Exception('Impossible de renommer le fichier de la forme.');
    }
    final db = await DatabaseHelper().database;
    await db.rawUpdate(
        'UPDATE photoZones SET shapePath = ? WHERE shapePath = ?', [newPath, shapePath]);
    ShapeCatalog.forget(shapePath);
    refreshImages();
    return newPath;
  }
}
