import 'dart:io';

import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

//////////////////////////////////////////////////////
//          COPIES DE SECOURS DE LA BASE            //
//////////////////////////////////////////////////////

/// Une base gardée sur le disque : son fichier, sa date et sa sorte.
typedef SavedDatabase = ({File file, DateTime date, SavedKind kind});

/// Les sortes de bases gardées.
enum SavedKind {
  /// Copie de secours, faite au lancement.
  backup,
  /// Mise de côté par une restauration (elle permet de l'annuler).
  beforeRestore,
  /// Mise de côté parce qu'elle ne s'ouvrait plus : on peut la supprimer,
  /// pas la restaurer.
  damaged,
}

/// Copies de secours de la base de données (database.db), pour ne pas
/// tout perdre si elle s'abîme (coupure de courant pendant une écriture,
/// bug…).
///
/// - À chaque lancement, si la base s'ouvre SANS erreur, une copie est
///   faite dans `dossier de l'appli/backups/`. On garde UNE copie par jour
///   d'utilisation (celle du dernier lancement de ce jour), pour les
///   [_maxDays] derniers jours : relancer l'appli plusieurs fois le même
///   jour n'efface pas les copies des autres jours.
/// - Si la base ne s'ouvre pas, l'appli affiche DatabaseRecoveryScreen :
///   repartir de la dernière copie, d'une base vide, ou quitter.
/// - Paramètres → « Restaurer une copie » : revenir à une copie au choix
///   (voir [listSaved] et [restore]).
/// - La base remplacée n'est jamais supprimée toute seule : elle est MISE DE
///   CÔTÉ, sous le nom `database_abimee_<date>.db` (écran de secours) ou
///   `database_avant_restauration_<date>.db` (Paramètres). Tant qu'une base
///   est de côté, l'appli n'efface plus aucune image : elle pourrait encore
///   en avoir besoin (voir [hasSetAsideDatabase]).
/// - L'utilisateur peut supprimer chaque copie et chaque base mise de côté,
///   dans la même liste (voir [delete]).
///
/// - Une image supprimée reste sur le disque tant qu'une copie de secours en
///   a besoin (voir [isImageInCopies]).
///
/// LIMITE : la copie contient seulement la base (le texte, l'organisation),
/// pas les images elles-mêmes, et elle est sur le même ordinateur (le futur cloud
/// protégera d'un disque perdu).
class DatabaseBackup {
  DatabaseBackup._();

  /// Nombre de jours d'utilisation gardés, une copie chacun. Peu, pour que
  /// l'appli reste légère : une image supprimée reste sur le disque tant
  /// qu'une de ces copies en a besoin.
  static const int _maxDays = 4;

  /// Sous-dossier des copies.
  static const String _folderName = 'backups';

  /// Nom d'une copie : database_AAAAMMJJ_HHMMSS.db (l'ordre alphabétique
  /// est donc aussi l'ordre des dates).
  static final RegExp _backupName = RegExp(r'^database_\d{8}_\d{6}\.db$');

  // Début du nom d'une base mise de côté, selon la raison
  static const String _damaged = 'database_abimee_';
  static const String _beforeRestore = 'database_avant_restauration_';

  /// Nom d'une base mise de côté, quelle que soit la raison.
  static final RegExp _asideName =
      RegExp('^($_damaged|$_beforeRestore)' r'\d{8}_\d{6}\.db$');


  //////////////////////////////////////////////////////
  //                  VÉRIFICATION                    //
  //////////////////////////////////////////////////////

  /// Ouvre la base et vérifie qu'elle est saine. Retourne null si tout va
  /// bien, sinon le message d'erreur (affiché dans la fenêtre de secours).
  static Future<String?> check() async {
    try {
      final Database db = await DatabaseHelper().database;
      // Vérification rapide de SQLite : répond « ok » si le fichier est sain
      final rows = await db.rawQuery('PRAGMA quick_check');
      final String result = rows.first.values.first.toString();
      if (result != 'ok') throw Exception(result);
      return null;
    } catch (e) {
      // Base fermée : on pourra remplacer le fichier
      try {
        await DatabaseHelper().close();
      } catch (_) {}
      return e.toString();
    }
  }


  //////////////////////////////////////////////////////
  //                     COPIE                        //
  //////////////////////////////////////////////////////

  /// Fait une copie de la base (déjà vérifiée par [check]) et ne garde que
  /// la dernière de chaque jour, pour les [_maxDays] derniers jours
  /// d'utilisation. N'empêche jamais l'appli de démarrer.
  static Future<void> makeBackup() async {
    try {
      final Directory dir = await AppStorage.folder(_folderName);
      final String name = 'database_${_stamp(DateTime.now())}.db';
      final String tempPath = p.join(dir.path, '$name.tmp');
      final File temp = File(tempPath);
      if (await temp.exists()) await temp.delete();

      // VACUUM INTO : SQLite écrit une copie propre et complète de la base
      // ouverte. D'abord sous un nom provisoire (.tmp), renommé seulement
      // une fois fini : une copie interrompue n'est jamais prise pour une
      // vraie copie.
      final Database db = await DatabaseHelper().database;
      await db.execute('VACUUM INTO ?', [tempPath]);
      await temp.rename(p.join(dir.path, name));

      // Tri des copies, de la plus récente à la plus ancienne : la première
      // rencontrée pour un jour est la dernière de ce jour → gardée. Les
      // autres du même jour, et les jours en trop, sont supprimés.
      final Set<String> keptDays = {};
      for (final File backup in await _backups()) {
        // « database_AAAAMMJJ_… » : le jour est juste après « database_ »
        final String day =
            p.basename(backup.path).substring('database_'.length, 'database_AAAAMMJJ'.length);
        final bool keep = keptDays.length < _maxDays && keptDays.add(day);
        if (!keep) await backup.delete();
      }
    } catch (_) {
      // Copie facultative : on réessaiera au prochain lancement
    } finally {
      _imagesInCopies = null; // les copies ont changé : à relire
    }
  }


  //////////////////////////////////////////////////////
  //          IMAGES DONT UNE COPIE A BESOIN          //
  //////////////////////////////////////////////////////

  /// Le nom d'une image de l'appli, où qu'il soit écrit dans un texte :
  /// l'empreinte de 40 caractères, ou l'ancien nom d'une bannière.
  static final RegExp _imageName = RegExp(r'(?:[0-9a-f]{40}|note_\d+)\.\w+');

  /// Résultat de [_readImagesInCopies], gardé en mémoire : les copies ne
  /// changent qu'au lancement (voir [makeBackup]) ou quand on en supprime une
  /// (voir [delete]), inutile de les relire à chaque image.
  static Future<Set<String>?>? _imagesInCopies;

  /// Une copie de secours a-t-elle besoin de l'image [path] ? Si oui, on ne
  /// l'efface pas : restaurer cette copie la fait revenir. Elle partira au
  /// ménage du démarrage, une fois les vieilles copies disparues.
  /// Dans le doute (une copie illisible), la réponse est oui.
  static Future<bool> isImageInCopies(String path) async {
    final Set<String>? names = await (_imagesInCopies ??= _readImagesInCopies());
    return names == null || names.contains(p.basename(path).toLowerCase());
  }

  /// Les noms de toutes les images citées dans les copies ; null si une
  /// copie n'a pas pu être lue.
  ///
  /// On cherche ces noms dans TOUS les textes de TOUTES les tables : une
  /// vieille copie n'a pas forcément les mêmes tables que la base actuelle.
  static Future<Set<String>?> _readImagesInCopies() async {
    try {
      final Set<String> names = {};
      for (final File backup in await _backups()) {
        // Lecture seule : la copie n'est jamais modifiée
        final Database db = await openReadOnlyDatabase(backup.path, singleInstance: false);
        try {
          final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
          for (final table in tables) {
            for (final row in await db.rawQuery('SELECT * FROM "${table['name']}"')) {
              for (final String text in row.values.whereType<String>()) {
                for (final RegExpMatch match in _imageName.allMatches(text)) {
                  names.add(match[0]!.toLowerCase());
                }
              }
            }
          }
        } finally {
          await db.close();
        }
      }
      return names;
    } catch (_) {
      return null; // dans le doute, aucune image ne sera effacée
    }
  }

  /// Vrai s'il existe au moins une copie.
  static Future<bool> hasBackup() async => (await _backups()).isNotEmpty;


  //////////////////////////////////////////////////////
  //                  RESTAURATION                    //
  //////////////////////////////////////////////////////

  /// Remplace la base abîmée par la copie la plus récente qui s'ouvre
  /// sans erreur (la plus récente, sinon la précédente). La base abîmée
  /// est gardée sous un autre nom. Retourne true si ça a marché.
  static Future<bool> restoreLatest() async {
    final String damagedPath = await _asidePath(_damaged);
    await _setAside(damagedPath);
    final String dbPath = await AppStorage.databasePath();

    for (final File backup in await _backups()) {
      await backup.copy(dbPath);
      if (await check() == null) return true; // copie saine : c'est bon
      // Copie abîmée elle aussi : on essaie la précédente
      await DatabaseHelper().close();
      final File broken = File(dbPath);
      if (await broken.exists()) await broken.delete(); // (copie, l'originale reste)
    }

    // Aucune copie utilisable : la base abîmée reprend sa place, pour que
    // la question revienne au prochain lancement (sinon l'appli
    // repartirait d'une base vide sans prévenir)
    await _putBack(damagedPath);
    return false;
  }

  /// Met la base abîmée de côté : l'appli repart d'une base vide (créée
  /// au prochain accès). Retourne true si la base vide s'ouvre.
  static Future<bool> startEmpty() async {
    await _setAside(await _asidePath(_damaged));
    return await check() == null;
  }

  /// Ce que montre Paramètres → « Restaurer une copie », du plus récent au
  /// plus ancien : les copies de secours, les bases mises de côté par une
  /// restauration précédente (pour pouvoir l'annuler), et les bases abîmées
  /// (seulement pour pouvoir les supprimer).
  static Future<List<SavedDatabase>> listSaved() async {
    final List<SavedDatabase> saved = [
      for (final File file in await _backups())
        (file: file, date: _dateOf(file), kind: SavedKind.backup),
      for (final File file in await _asideFiles())
        (
          file: file,
          date: _dateOf(file),
          kind: p.basename(file.path).startsWith(_beforeRestore)
              ? SavedKind.beforeRestore
              : SavedKind.damaged,
        ),
    ];
    saved.sort((a, b) => b.date.compareTo(a.date));
    return saved;
  }

  /// Supprime [saved] (et ses journaux SQLite), choisie dans [listSaved].
  /// Les images qu'elle était la seule à garder peuvent ensuite partir :
  /// voir StorageMaintenance.deleteUnusedImages.
  static Future<void> delete(SavedDatabase saved) async {
    try {
      for (final String suffix in _sqliteSuffixes) {
        final File file = File('${saved.file.path}$suffix');
        if (await file.exists()) await file.delete();
      }
    } finally {
      _imagesInCopies = null; // les copies ont changé : à relire
    }
  }

  /// Remplace la base actuelle (saine) par la copie [copy], choisie dans
  /// [listSaved]. La base actuelle est mise de côté AVANT. Retourne
  /// false si la copie est inutilisable : la base actuelle est alors remise
  /// en place. Après un succès, l'appli doit être relancée (restartApp).
  static Future<bool> restore(File copy) async {
    final String dbPath = await AppStorage.databasePath();
    final String asidePath = await _asidePath(_beforeRestore);
    try {
      await _setAside(asidePath);
      await copy.copy(dbPath);
      if (await check() == null) return true; // copie saine : c'est bon
    } catch (_) {
      // Fichier bloqué, disque plein… : on remet tout en place ci-dessous
    }

    await DatabaseHelper().close();
    if (await File(asidePath).exists()) {
      // La base actuelle a bien été mise de côté : ce qui est à sa place est
      // la copie ratée (l'originale reste dans backups/)
      final File broken = File(dbPath);
      if (await broken.exists()) await broken.delete();
      await _putBack(asidePath);
    }
    return false;
  }


  //////////////////////////////////////////////////////
  //                     OUTILS                       //
  //////////////////////////////////////////////////////

  /// Fichiers que SQLite peut laisser à côté de la base (journaux).
  static const List<String> _sqliteSuffixes = ['', '-journal', '-wal', '-shm'];

  /// Le chemin d'une base mise de côté maintenant, à côté de database.db.
  /// [reason] : [_damaged] ou [_beforeRestore].
  static Future<String> _asidePath(String reason) async =>
      p.join((await AppStorage.root()).path, '$reason${_stamp(DateTime.now())}.db');

  /// Met la base actuelle de côté : database.db (et ses journaux SQLite,
  /// s'il y en a) est renommé en [asidePath]. Rien n'est jamais supprimé.
  static Future<void> _setAside(String asidePath) async {
    await DatabaseHelper().close();
    final String dbPath = await AppStorage.databasePath();
    for (final String suffix in _sqliteSuffixes) {
      final File file = File('$dbPath$suffix');
      if (await file.exists()) await file.rename('$asidePath$suffix');
    }
  }

  /// Remet la base mise de côté ([asidePath]) à sa place.
  static Future<void> _putBack(String asidePath) async {
    final String dbPath = await AppStorage.databasePath();
    for (final String suffix in _sqliteSuffixes) {
      final File file = File('$asidePath$suffix');
      if (await file.exists()) await file.rename('$dbPath$suffix');
    }
  }

  /// Une base est-elle de côté ? Si oui, l'appli n'efface aucune image :
  /// cette base en utilise peut-être que la base actuelle ne connaît pas
  /// (voir FileStore et StorageMaintenance).
  static Future<bool> hasSetAsideDatabase() async => (await _asideFiles()).isNotEmpty;

  /// Les bases mises de côté.
  static Future<List<File>> _asideFiles() async => [
        await for (final FileSystemEntity entity in (await AppStorage.root()).list())
          if (entity is File && _asideName.hasMatch(p.basename(entity.path))) entity,
      ];

  /// Copies existantes, de la plus récente à la plus ancienne.
  static Future<List<File>> _backups() async {
    final Directory dir = await AppStorage.folder(_folderName);
    final List<File> files = [
      await for (final FileSystemEntity entity in dir.list())
        if (entity is File && _backupName.hasMatch(p.basename(entity.path))) entity,
    ];
    // Nom = date : tri alphabétique inversé = plus récente d'abord
    files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    return files;
  }

  /// La date écrite à la fin du nom de [file] (l'inverse de [_stamp]).
  static DateTime _dateOf(File file) {
    final RegExpMatch match = RegExp(r'(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})\.db$')
        .firstMatch(p.basename(file.path))!;
    int part(int group) => int.parse(match.group(group)!);
    return DateTime(part(1), part(2), part(3), part(4), part(5), part(6));
  }

  /// Date au format AAAAMMJJ_HHMMSS.
  static String _stamp(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}${two(date.month)}${two(date.day)}_'
        '${two(date.hour)}${two(date.minute)}${two(date.second)}';
  }
}
