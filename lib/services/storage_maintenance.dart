import 'dart:io';

import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Ménage des fichiers de l'appli, lancé à chaque démarrage (main.dart).
///
/// 1. Déplace les fichiers encore rangés dans Documents (anciennes
///    versions de l'appli) vers le dossier de l'appli (voir AppStorage).
/// 2. Regroupe les doublons : les fonds et photos enregistrés avant le
///    stockage partagé (un fichier par page, ex. page_00003_…png) sont
///    renommés d'après leur empreinte ; les copies identiques n'en font
///    plus qu'une.
/// 3. Supprime les fichiers que plus aucune donnée n'utilise (fonds,
///    photos, bannières, images des jauges personnalisées), sauf ceux
///    créés depuis le lancement de l'appli (pas encore enregistrés en base)
///    et ceux dont une copie de secours a besoin (voir DatabaseBackup).
/// 4. Transforme en texte les liens vers des objets supprimés (voir
///    LinkCleaner).
///
/// SÉCURITÉ : dans Documents, l'utilisateur peut avoir ses propres
/// fichiers (ex. Documents/photos). On ne touche donc QU'aux fichiers dont
/// le nom suit exactement le format de l'appli, et un fichier n'est
/// supprimé de Documents qu'après une copie vérifiée.
/// Et tant qu'une ancienne base est de côté (voir DatabaseBackup), les
/// étapes 1 à 3 sont en pause : aucune image n'est déplacée, renommée ni
/// supprimée, pour que cette base reste utilisable avec ses images.
class StorageMaintenance {
  StorageMaintenance._();

  /// Noms de fichiers créés par l'appli, par dossier.
  static final Map<String, RegExp> _appFilePatterns = {
    AppStorage.backgrounds: RegExp(r'^([0-9a-f]{40}|page_\d+[^\\/]*)\.(png|jpe?g)$'),
    AppStorage.photos: RegExp(r'^([0-9a-f]{40}|photoZone_\d+[^\\/]*)\.(png|jpe?g)$'),
    // Bannières : empreinte (stockage partagé ; l'image d'origine garde
    // son extension, d'où \w+) ou ancien nom "note_00001.jpg"
    AppStorage.banners: RegExp(r'^([0-9a-f]{40}|note_\d+)\.\w+$'),
    AppStorage.noteImages: RegExp(r'^[0-9a-f]{40}\.(png|jpe?g)$'),
    AppStorage.maps: RegExp(r'^[0-9a-f]{40}\.(png|jpe?g)$'),
  };

  /// Colonnes de la base qui contiennent des chemins de fichiers.
  /// (Les images insérées dans les notes sont dans le TEXTE des notes :
  /// voir _referencedPaths.)
  static const List<(String table, String column)> _fileColumns = [
    ('pages', 'backgroundPath'),
    ('photoZones', 'photoPath'),
    ('notes', 'bannerPath'),
    ('notes', 'bannerOriginalPath'),
    ('scenes', 'bannerPath'),
    ('scenes', 'bannerOriginalPath'),
    ('scenes', 'timelineImagePath'),
    ('sceneParticipants', 'imagePath'),
    ('maps', 'imagePath'),
    ('ratings', 'fullPath'),
    ('ratings', 'emptyPath'),
  ];

  /// Lance le ménage. Ne bloque pas le démarrage et ne fait jamais planter
  /// l'appli : une erreur ici est simplement ignorée (on réessaiera au
  /// prochain lancement).
  static Future<void> run() async {
    _sessionStart = DateTime.now();
    try {
      // Ancienne base de côté : on ne touche à aucune image
      if (!await DatabaseBackup.hasSetAsideDatabase()) {
        await _moveFromDocuments();
        await _mergeDuplicates();
        await _deleteUnusedFiles();
      }
      // 4. Liens vers des objets supprimés → texte (voir LinkCleaner)
      await LinkCleaner.removeDeadLinks();
    } catch (_) {
      // Ménage facultatif : on ne gêne jamais l'utilisateur
    }
  }

  /// Heure du lancement : les fichiers créés APRÈS (pendant que
  /// l'utilisateur travaille) ne sont jamais supprimés ici, voir étape 3.
  static DateTime _sessionStart = DateTime.now();

  /// L'étape 3 seule, quand une copie de la base vient d'être supprimée : les
  /// images qu'elle était la dernière à garder partent tout de suite. Rien ne
  /// part tant qu'une ancienne base est encore de côté.
  static Future<void> deleteUnusedImages() async {
    try {
      if (!await DatabaseBackup.hasSetAsideDatabase()) await _deleteUnusedFiles();
    } catch (_) {
      // Pas grave : le ménage du prochain lancement s'en chargera
    }
  }


  //////////////////////////////////////////////////////
  //      1. DÉPLACER CE QUI EST ENCORE DANS DOCUMENTS //
  //////////////////////////////////////////////////////

  /// Chaque fichier référencé en base et situé hors du dossier de l'appli
  /// est copié dans le même sous-dossier (backgrounds, photos…) du dossier
  /// de l'appli ; si la copie a la bonne taille, la base est mise à jour et
  /// l'original supprimé.
  static Future<void> _moveFromDocuments() async {
    final db = await DatabaseHelper().database;
    final String rootPath = (await AppStorage.root()).path;

    for (final (table, column) in _fileColumns) {
      final rows = await db.rawQuery(
          'SELECT DISTINCT $column AS path FROM $table WHERE $column IS NOT NULL');

      for (final row in rows) {
        final String oldPath = row['path'] as String;
        if (p.isWithin(rootPath, oldPath)) continue; // déjà au bon endroit

        // Seulement nos sous-dossiers (les jauges prédéfinies, elles, sont
        // des assets "lib/graphism/rating/…" : ignorées ici)
        final String folder = p.basename(p.dirname(oldPath));
        if (!AppStorage.imageFolders.contains(folder)) continue;

        final File oldFile = File(oldPath);
        if (!await oldFile.exists()) continue;

        final String newPath =
            p.join((await AppStorage.folder(folder)).path, p.basename(oldPath));
        final File newFile = File(newPath);
        if (!await newFile.exists()) await oldFile.copy(newPath);

        // Copie vérifiée avant de toucher à l'original
        if (await newFile.length() != await oldFile.length()) continue;

        await db.rawUpdate(
            'UPDATE $table SET $column = ? WHERE $column = ?', [newPath, oldPath]);
        await oldFile.delete();
      }
    }
  }


  //////////////////////////////////////////////////////
  //               2. REGROUPER LES DOUBLONS          //
  //////////////////////////////////////////////////////

  /// Renomme chaque fond / photo d'après son empreinte. Deux fichiers
  /// identiques reçoivent le même nom : on n'en garde qu'un, et toutes les
  /// lignes qui pointaient vers l'un ou l'autre pointent vers lui.
  static Future<void> _mergeDuplicates() async {
    final db = await DatabaseHelper().database;
    const List<(String, String)> columns = [
      ('pages', 'backgroundPath'),
      ('photoZones', 'photoPath'),
    ];

    for (final (table, column) in columns) {
      final rows = await db.rawQuery(
          'SELECT DISTINCT $column AS path FROM $table WHERE $column IS NOT NULL');

      for (final row in rows) {
        final String oldPath = row['path'] as String;
        final String name = p.basenameWithoutExtension(oldPath);
        if (RegExp(r'^[0-9a-f]{40}$').hasMatch(name)) continue; // déjà partagé

        final File oldFile = File(oldPath);
        if (!await oldFile.exists()) continue;

        // Nouveau nom : empreinte du contenu, même dossier, même extension
        final String hash = FileStore.fingerprint(await oldFile.readAsBytes());
        final String newPath =
            p.join(p.dirname(oldPath), '$hash${p.extension(oldPath)}');

        if (await File(newPath).exists()) {
          await oldFile.delete(); // un fichier identique existe déjà
        } else {
          await oldFile.rename(newPath);
        }
        await db.rawUpdate(
            'UPDATE $table SET $column = ? WHERE $column = ?', [newPath, oldPath]);
      }
    }
  }


  //////////////////////////////////////////////////////
  //             3. FICHIERS INUTILISÉS               //
  //////////////////////////////////////////////////////

  /// Supprime, dans les sous-dossiers de l'appli ET dans les anciens
  /// dossiers de Documents, les fichiers au format de l'appli qu'aucune
  /// ligne de la base ne référence. Les anciens dossiers de Documents
  /// devenus vides sont supprimés.
  ///
  /// PROTECTION : un fichier modifié depuis [_sessionStart] n'est jamais
  /// supprimé. Exemple : une image insérée dans une note est copiée tout
  /// de suite, mais la note n'est enregistrée qu'une seconde plus tard
  /// (sauvegarde automatique) ; entre les deux, la base ne la connaît pas
  /// encore. Si elle est vraiment inutile, elle partira au lancement suivant.
  static Future<void> _deleteUnusedFiles() async {
    final Set<String> used = await _referencedPaths();
    final String appRoot = (await AppStorage.root()).path;
    final String documents = (await getApplicationDocumentsDirectory()).path;

    for (final MapEntry(key: folder, value: pattern) in _appFilePatterns.entries) {
      for (final String base in [appRoot, documents]) {
        final Directory dir = Directory(p.join(base, folder));
        if (!await dir.exists()) continue;

        await for (final FileSystemEntity entity in dir.list()) {
          if (entity is! File) continue;
          if (!pattern.hasMatch(p.basename(entity.path))) continue; // pas à nous
          if (used.contains(_key(entity.path))) continue;           // utilisé
          // Créé pendant cette session : protégé (voir plus haut)
          if (!(await entity.lastModified()).isBefore(_sessionStart)) continue;
          // Une copie de secours en a besoin : gardé
          if (await DatabaseBackup.isImageInCopies(entity.path)) continue;
          await entity.delete();
        }

        // Ancien dossier de Documents vidé : on le retire
        if (base == documents && await dir.list().isEmpty) await dir.delete();
      }
    }
  }

  /// Tous les chemins de fichiers utilisés par la base, sous forme comparable.
  static Future<Set<String>> _referencedPaths() async {
    final db = await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT backgroundPath AS path FROM pages WHERE backgroundPath IS NOT NULL
      UNION SELECT photoPath FROM photoZones WHERE photoPath IS NOT NULL
      UNION SELECT bannerPath FROM notes WHERE bannerPath IS NOT NULL
      UNION SELECT bannerOriginalPath FROM notes WHERE bannerOriginalPath IS NOT NULL
      UNION SELECT bannerPath FROM scenes WHERE bannerPath IS NOT NULL
      UNION SELECT bannerOriginalPath FROM scenes WHERE bannerOriginalPath IS NOT NULL
      UNION SELECT timelineImagePath FROM scenes WHERE timelineImagePath IS NOT NULL
      UNION SELECT imagePath FROM sceneParticipants WHERE imagePath IS NOT NULL
      UNION SELECT value FROM sceneFields WHERE type = 'photo' AND value IS NOT NULL
      UNION SELECT imagePath FROM maps
      UNION SELECT fullPath FROM ratings WHERE isBuiltIn = 0
      UNION SELECT emptyPath FROM ratings WHERE isBuiltIn = 0
      UNION SELECT v.value FROM rubricValues v
        JOIN rubricFields f ON f.id = v.fieldId WHERE f.type = 'photo'
      UNION SELECT imagePath FROM rubricChoices WHERE imagePath IS NOT NULL
      UNION SELECT imagePath FROM zoneChoices WHERE imagePath IS NOT NULL
      UNION SELECT value FROM calendarEventItems WHERE kind = 'image'
      UNION SELECT imagePath FROM calendarMonths WHERE imagePath IS NOT NULL
    ''');
    final Set<String> used = rows.map((row) => _key(row['path'] as String)).toSet();

    // Images insérées dans les notes et les scènes : on lit chaque texte
    final notes = await db.rawQuery('SELECT content FROM notes WHERE content IS NOT NULL '
        'UNION ALL SELECT content FROM scenes WHERE content IS NOT NULL');
    for (final row in notes) {
      for (final String path in NoteService.imagePathsInContent(row['content'] as String?)) {
        used.add(_key(path));
      }
    }
    return used;
  }

  /// Forme comparable d'un chemin : les bannières utilisaient "/" et les
  /// autres "\" sous Windows → on normalise, sans tenir compte de la casse.
  static String _key(String path) => p.normalize(path).toLowerCase();
}
