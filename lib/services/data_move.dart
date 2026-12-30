import 'dart:convert';
import 'dart:io';

import 'package:mythopolis/services/app_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

//////////////////////////////////////////////////////
//          CHANGEMENT DE DOSSIER DES DONNÉES       //
//////////////////////////////////////////////////////

/// Avant, les données étaient dans `%APPDATA%\com.example\mythopolis`
/// (« com.example » est le nom que Flutter donne à tout nouveau projet).
/// Elles sont maintenant dans `%APPDATA%\Mythopolis\mythopolis`.
///
/// Au premier lancement après ce changement, l'ancien dossier est COPIÉ
/// dans le nouveau. L'ancien n'est jamais modifié ni supprimé.
///
/// La base contient le chemin complet de chaque image : dans les bases
/// copiées (sauvegardes comprises), l'ancien dossier est donc remplacé par
/// le nouveau. Sinon, l'appli chercherait toujours ses images dans l'ancien.
///
/// À supprimer (avec son appel dans main.dart) quand plus personne n'aura
/// l'ancien dossier.
class DataMove {
  DataMove._();

  /// Copie l'ancien dossier, si ce n'est pas déjà fait. À appeler AVANT
  /// d'ouvrir la base et de lire les réglages.
  ///
  /// Si la copie échoue (disque plein…), l'appli continue avec l'ancien
  /// dossier, et réessaiera au prochain lancement.
  static Future<void> run() async {
    final Directory newDir = await AppStorage.root();
    // …\Roaming\Mythopolis\mythopolis → …\Roaming\com.example\mythopolis
    final Directory oldDir =
        Directory(p.join(newDir.parent.parent.path, 'com.example', 'mythopolis'));

    // La base est copiée en dernier : si elle est là, tout est déjà copié
    if (await File(p.join(newDir.path, 'database.db')).exists()) return;
    if (!await File(p.join(oldDir.path, 'database.db')).exists()) return;

    try {
      await _copyAll(oldDir, newDir);
    } catch (_) {
      AppStorage.useFolder(oldDir);
    }
  }

  static Future<void> _copyAll(Directory oldDir, Directory newDir) async {
    // 1. Tous les fichiers, sauf la base
    await for (final FileSystemEntity entity in oldDir.list(recursive: true)) {
      if (entity is! File) continue;
      final String name = p.relative(entity.path, from: oldDir.path);
      if (name.startsWith('database.db')) continue; // la base et ses journaux
      final String target = p.join(newDir.path, name);
      await Directory(p.dirname(target)).create(recursive: true);
      await entity.copy(target);
      // Les sauvegardes et les bases mises de côté
      if (p.extension(name) == '.db') {
        try {
          await _replacePaths(target, oldDir.path, newDir.path);
        } catch (_) {
          // Une base abîmée ne se lit pas : elle est gardée telle quelle
        }
      }
    }

    // 2. La base, sous un nom provisoire : elle ne prend son vrai nom
    //    qu'une fois prête (une copie interrompue sera donc recommencée)
    final File base = await File(p.join(oldDir.path, 'database.db'))
        .copy(p.join(newDir.path, 'database_provisoire.db'));
    //    Son journal, s'il en reste un (appli coupée pendant une écriture) :
    //    SQLite s'en sert pour réparer la base en l'ouvrant
    final File journal = File(p.join(oldDir.path, 'database.db-journal'));
    if (await journal.exists()) await journal.copy('${base.path}-journal');

    try {
      await _replacePaths(base.path, oldDir.path, newDir.path);
    } on DatabaseException {
      // Base abîmée : copiée telle quelle, l'écran de secours s'affichera
      // et proposera les sauvegardes, comme d'habitude
    }
    await base.rename(p.join(newDir.path, 'database.db'));
  }

  /// Dans la base [file], remplace le dossier [oldPath] par [newPath], dans
  /// tous les textes de toutes les tables.
  static Future<void> _replacePaths(String file, String oldPath, String newPath) async {
    // Dans les textes mis en forme (Delta JSON), chaque « \ » est doublé
    String inJson(String path) {
      final String quoted = jsonEncode(path);
      return quoted.substring(1, quoted.length - 1); // sans les guillemets
    }

    final Database db = await openDatabase(file, singleInstance: false);
    try {
      // Une transaction : tout est remplacé, ou rien du tout
      await db.transaction((txn) async {
        final tables = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'");
        for (final table in tables) {
          for (final column in await txn.rawQuery('PRAGMA table_info("${table['name']}")')) {
            final String name = '"${column['name']}"';
            for (final (String from, String to) in [
              (oldPath, newPath),
              (inJson(oldPath), inJson(newPath)),
            ]) {
              await txn.rawUpdate(
                  'UPDATE "${table['name']}" SET $name = replace($name, ?, ?) '
                  "WHERE typeof($name) = 'text' AND instr($name, ?) > 0",
                  [from, to, from]);
            }
          }
        }
      });
    } finally {
      await db.close();
    }
  }
}
