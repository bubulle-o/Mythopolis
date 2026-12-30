import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:path/path.dart' as p;

/// Stockage PARTAGÉ des images de fond, des photos des zones photo et des
/// champs Photo des rubriques, des bannières des notes, des images
/// insérées dans les notes et des cartes.
///
/// Chaque image est enregistrée une seule fois, sous le nom de son
/// « empreinte » SHA-1 (40 caractères calculés à partir du contenu :
/// deux images identiques ont la même empreinte). Quand on copie une page
/// (création de fiche, ajout de page, duplication…), la copie pointe vers
/// le MÊME fichier : aucun doublon sur le disque.
///
/// Conséquence : on ne supprime jamais un fichier directement. On supprime
/// d'abord la ligne en base, puis on appelle [releaseIfUnused], qui
/// n'efface le fichier que si plus aucune page ni zone photo ne l'utilise.
/// Une image dont une copie de secours a besoin est gardée aussi (voir
/// DatabaseBackup.isImageInCopies).
/// Tant qu'une ancienne base est de côté (voir DatabaseBackup), RIEN n'est
/// effacé : elle utilise peut-être cette image. Le ménage du démarrage s'en
/// chargera quand elle ne sera plus là.
class FileStore {
  FileStore._();

  /// Sous-dossiers du dossier de l'appli (voir AppStorage).
  static const String backgroundsFolder = AppStorage.backgrounds;
  static const String photosFolder = AppStorage.photos;
  static const String bannersFolder = AppStorage.banners;
  static const String noteImagesFolder = AppStorage.noteImages;
  static const String mapsFolder = AppStorage.maps;

  /// Empreinte SHA-1 du contenu, en hexadécimal (40 caractères).
  static String fingerprint(Uint8List bytes) => sha1.convert(bytes).toString();

  /// Enregistre [bytes] dans `dossier de l'appli/[folder]/empreinte.[extension]`
  /// (sans le réécrire s'il existe déjà) et retourne son chemin.
  static Future<String> save(Uint8List bytes, String folder, String extension) async {
    final Directory dir = await AppStorage.folder(folder);
    final String path = p.join(dir.path, '${fingerprint(bytes)}.$extension');
    final File file = File(path);
    if (!await file.exists()) {
      await file.writeAsBytes(bytes);
    } else {
      // Déjà là (même image utilisée avant) : on remet sa date à
      // maintenant, pour que le ménage du démarrage le considère comme
      // « créé pendant cette session » et ne le supprime pas avant que la
      // base l'utilise (voir StorageMaintenance._deleteUnusedFiles)
      await file.setLastModified(DateTime.now());
    }
    return path;
  }

  /// Supprime le fichier [path] si plus aucune page (fond) ni zone photo
  /// (photo) ne l'utilise. À appeler APRÈS avoir mis à jour la base.
  static Future<void> releaseIfUnused(String? path) async {
    if (path == null) return;
    if (await DatabaseBackup.hasSetAsideDatabase()) return;
    if (await isUsed(path)) return;
    if (await DatabaseBackup.isImageInCopies(path)) return;
    final File file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// Comme [releaseIfUnused], pour PLUSIEURS fichiers à la fois (après la
  /// suppression d'un dossier, d'une fiche, d'une template…).
  ///
  /// Rapidité : [releaseIfUnused] relit la base pour CHAQUE fichier (dont
  /// le texte de toutes les notes) ; un dossier avec 100 images, c'était
  /// 100 relectures. Ici, la base est lue UNE seule fois, puis chaque
  /// fichier est vérifié en mémoire. Même résultat (mêmes règles que
  /// [isUsed]).
  static Future<void> releaseAllIfUnused(Iterable<String?> paths) async {
    // Sans doublons ni null (un fond partagé par 10 pages : vérifié 1 fois)
    final Set<String> candidates = {...paths.whereType<String>()};
    if (candidates.isEmpty) return;
    if (candidates.length == 1) return releaseIfUnused(candidates.first);
    if (await DatabaseBackup.hasSetAsideDatabase()) return;

    final db = await DatabaseHelper().database;
    // 1. Tous les chemins encore enregistrés en base (fonds, photos,
    //    bannières, cartes), en une requête
    final rows = await db.rawQuery('''
      SELECT backgroundPath AS path FROM pages WHERE backgroundPath IS NOT NULL
      UNION SELECT photoPath FROM photoZones WHERE photoPath IS NOT NULL
      UNION SELECT bannerPath FROM notes WHERE bannerPath IS NOT NULL
      UNION SELECT bannerOriginalPath FROM notes WHERE bannerOriginalPath IS NOT NULL
      UNION SELECT bannerPath FROM scenes WHERE bannerPath IS NOT NULL
      UNION SELECT bannerOriginalPath FROM scenes WHERE bannerOriginalPath IS NOT NULL
      UNION SELECT timelineImagePath FROM scenes WHERE timelineImagePath IS NOT NULL
      UNION SELECT imagePath FROM maps
      UNION SELECT v.value FROM rubricValues v
        JOIN rubricFields f ON f.id = v.fieldId WHERE f.type = 'photo'
      UNION SELECT imagePath FROM rubricChoices WHERE imagePath IS NOT NULL
      UNION SELECT imagePath FROM zoneChoices WHERE imagePath IS NOT NULL
      UNION SELECT imagePath FROM sceneParticipants WHERE imagePath IS NOT NULL
      UNION SELECT value FROM sceneFields WHERE type = 'photo' AND value IS NOT NULL
      UNION SELECT value FROM calendarEventItems WHERE kind = 'image'
      UNION SELECT imagePath FROM calendarMonths WHERE imagePath IS NOT NULL
    ''');
    final Set<String> used = {for (final row in rows) row['path'] as String};
    // 2. Le texte des notes et des scènes, lu une fois : une image insérée
    //    y est écrite (on y cherche le nom du fichier, comme dans isUsed)
    final List<String> contents = [
      for (final row in await db.rawQuery(
          'SELECT content FROM notes WHERE content IS NOT NULL '
          'UNION ALL SELECT content FROM scenes WHERE content IS NOT NULL'))
        row['content'] as String,
    ];

    for (final String path in candidates) {
      if (used.contains(path)) continue; // encore utilisé ailleurs
      final String name = p.basename(path);
      if (contents.any((content) => content.contains(name))) continue; // dans une note
      if (await DatabaseBackup.isImageInCopies(path)) continue;
      final File file = File(path);
      if (await file.exists()) await file.delete();
    }
  }

  /// Vrai si une page, une zone photo ou une note utilise encore [path]
  /// (fond, photo, bannière, image d'origine de bannière, image insérée
  /// dans le texte d'une note).
  static Future<bool> isUsed(String path) async {
    final db = await DatabaseHelper().database;

    // Petite aide : exécute un COUNT(*) et dit s'il trouve au moins une ligne
    Future<bool> anyRow(String sql, List<Object?> args) async =>
        ((await db.rawQuery(sql, args)).first['n'] as int) > 0;

    if (await anyRow('SELECT COUNT(*) AS n FROM pages WHERE backgroundPath = ?', [path])) {
      return true;
    }
    if (await anyRow('SELECT COUNT(*) AS n FROM photoZones WHERE photoPath = ?', [path])) {
      return true;
    }
    if (await anyRow(
        'SELECT COUNT(*) AS n FROM notes WHERE bannerPath = ? OR bannerOriginalPath = ?',
        [path, path])) {
      return true;
    }
    if (await anyRow('SELECT COUNT(*) AS n FROM maps WHERE imagePath = ?', [path])) {
      return true;
    }
    // Photo d'un champ Photo de rubrique (valeur = chemin du fichier)
    if (await anyRow('''
        SELECT COUNT(*) AS n FROM rubricValues v
        JOIN rubricFields f ON f.id = v.fieldId
        WHERE f.type = 'photo' AND v.value = ?''', [path])) {
      return true;
    }
    // Image d'un choix de menu déroulant (template de rubrique)
    if (await anyRow('SELECT COUNT(*) AS n FROM rubricChoices WHERE imagePath = ?', [path])) {
      return true;
    }
    // Image d'un choix de menu déroulant (template de fiche ou fiche)
    if (await anyRow('SELECT COUNT(*) AS n FROM zoneChoices WHERE imagePath = ?', [path])) {
      return true;
    }
    // Image d'un participant ou d'une ligne d'une scène, d'un évènement ou
    // d'un mois de calendrier
    if (await anyRow('SELECT COUNT(*) AS n FROM sceneParticipants WHERE imagePath = ?', [path]) ||
        await anyRow(
            "SELECT COUNT(*) AS n FROM sceneFields WHERE type = 'photo' AND value = ?", [path]) ||
        await anyRow(
            "SELECT COUNT(*) AS n FROM calendarEventItems WHERE kind = 'image' AND value = ?",
            [path]) ||
        await anyRow('SELECT COUNT(*) AS n FROM calendarMonths WHERE imagePath = ?', [path])) {
      return true;
    }
    // Scènes : bannière, image de la frise, et images de leur texte (comme
    // les notes, voir juste en dessous)
    if (await anyRow('SELECT COUNT(*) AS n FROM scenes WHERE bannerPath = ? '
        'OR bannerOriginalPath = ? OR timelineImagePath = ? OR content LIKE ?',
        [path, path, path, '%${p.basename(path)}%'])) {
      return true;
    }
    // Images des notes : le chemin est écrit DANS le texte (JSON) de la
    // note, avec des "\" doublés. On cherche donc juste le nom du fichier
    // (l'empreinte, unique) dans le texte.
    return anyRow('SELECT COUNT(*) AS n FROM notes WHERE content LIKE ?',
        ['%${p.basename(path)}%']);
  }
}
