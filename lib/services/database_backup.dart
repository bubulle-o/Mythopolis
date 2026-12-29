import 'dart:io';

import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

//////////////////////////////////////////////////////
//          COPIES DE SECOURS DE LA BASE            //
//////////////////////////////////////////////////////

/// Une base que l'on peut restaurer : son fichier et sa date.
/// [beforeRestore] : true pour une base mise de côté par une restauration
/// (elle permet de l'annuler), false pour une copie de secours.
typedef SavedDatabase = ({File file, DateTime date, bool beforeRestore});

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
///   (voir [listRestorable] et [restore]).
/// - La base remplacée n'est jamais supprimée : elle est MISE DE CÔTÉ, sous
///   le nom `database_abimee_<date>.db` (écran de secours) ou
///   `database_avant_restauration_<date>.db` (Paramètres). Tant qu'une base
///   est de côté, l'appli n'efface plus aucune image : elle pourrait encore
///   en avoir besoin (voir [hasSetAsideDatabase]).
///
/// LIMITE : la copie contient seulement la base (le texte, l'organisation),
/// pas les images, et elle est sur le même ordinateur (le futur cloud
/// protégera d'un disque perdu).
class DatabaseBackup {
  DatabaseBackup._();

  /// Nombre de jours d'utilisation gardés, une copie chacun (la base est
  /// légère : quelques centaines de Ko).
  static const int _maxDays = 10;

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

  /// Ce que propose Paramètres → « Restaurer une copie », du plus récent au
  /// plus ancien : les copies de secours, et les bases mises de côté par une
  /// restauration précédente (pour pouvoir l'annuler).
  static Future<List<SavedDatabase>> listRestorable() async {
    final List<SavedDatabase> saved = [
      for (final File file in await _backups())
        (file: file, date: _dateOf(file), beforeRestore: false),
      for (final File file in await _asideFiles())
        if (p.basename(file.path).startsWith(_beforeRestore))
          (file: file, date: _dateOf(file), beforeRestore: true),
    ];
    saved.sort((a, b) => b.date.compareTo(a.date));
    return saved;
  }

  /// Remplace la base actuelle (saine) par la copie [copy], choisie dans
  /// [listRestorable]. La base actuelle est mise de côté AVANT. Retourne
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
