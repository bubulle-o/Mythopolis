import 'dart:io';

import 'package:mythopolis/services/app_storage.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

//////////////////////////////////////////////////////
//          COPIES DE SECOURS DE LA BASE            //
//////////////////////////////////////////////////////

/// Copies de secours de la base de données (database.db), pour ne pas
/// tout perdre si elle s'abîme (coupure de courant pendant une écriture,
/// bug…).
///
/// - À chaque lancement, si la base s'ouvre SANS erreur, une copie est
///   faite dans `dossier de l'appli/backups/`. On garde les [_maxBackups]
///   plus récentes : une base abîmée ne remplace donc jamais une bonne copie.
/// - Si la base ne s'ouvre pas, l'appli affiche DatabaseRecoveryScreen :
///   repartir de la dernière copie, d'une base vide, ou quitter.
/// - La base abîmée n'est jamais supprimée : elle est renommée
///   (`database_abimee_<date>.db`), pour pouvoir tenter de la réparer.
///
/// LIMITE : la copie contient seulement la base (le texte, l'organisation),
/// pas les images, et elle est sur le même ordinateur (le futur cloud
/// protégera d'un disque perdu).
class DatabaseBackup {
  DatabaseBackup._();

  /// Nombre de copies gardées (la base est légère : quelques centaines de Ko).
  static const int _maxBackups = 2;

  /// Sous-dossier des copies.
  static const String _folderName = 'backups';

  /// Nom d'une copie : database_AAAAMMJJ_HHMMSS.db (l'ordre alphabétique
  /// est donc aussi l'ordre des dates).
  static final RegExp _backupName = RegExp(r'^database_\d{8}_\d{6}\.db$');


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
  /// les [_maxBackups] plus récentes. N'empêche jamais l'appli de démarrer.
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

      // Les plus anciennes au-delà de _maxBackups sont supprimées
      final List<File> backups = await _backups();
      for (final File old in backups.skip(_maxBackups)) {
        await old.delete();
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
    final String damagedPath = await _setAsideDamaged();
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
    await _setAsideDamaged();
    return await check() == null;
  }


  //////////////////////////////////////////////////////
  //                     OUTILS                       //
  //////////////////////////////////////////////////////

  /// Fichiers que SQLite peut laisser à côté de la base (journaux).
  static const List<String> _sqliteSuffixes = ['', '-journal', '-wal', '-shm'];

  /// Renomme database.db (et ses journaux SQLite, s'il y en a) en
  /// `database_abimee_AAAAMMJJ_HHMMSS.db` : rien n'est jamais supprimé.
  /// Retourne ce nouveau chemin.
  static Future<String> _setAsideDamaged() async {
    await DatabaseHelper().close();
    final String dbPath = await AppStorage.databasePath();
    final String damagedPath = p.join(
        p.dirname(dbPath), 'database_abimee_${_stamp(DateTime.now())}.db');
    for (final String suffix in _sqliteSuffixes) {
      final File file = File('$dbPath$suffix');
      if (await file.exists()) await file.rename('$damagedPath$suffix');
    }
    return damagedPath;
  }

  /// Remet la base mise de côté ([damagedPath]) à sa place.
  static Future<void> _putBack(String damagedPath) async {
    final String dbPath = await AppStorage.databasePath();
    for (final String suffix in _sqliteSuffixes) {
      final File file = File('$damagedPath$suffix');
      if (await file.exists()) await file.rename('$dbPath$suffix');
    }
  }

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

  /// Date au format AAAAMMJJ_HHMMSS.
  static String _stamp(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}${two(date.month)}${two(date.day)}_'
        '${two(date.hour)}${two(date.minute)}${two(date.second)}';
  }
}
