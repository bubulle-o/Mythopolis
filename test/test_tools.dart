import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

//////////////////////////////////////////////////////
//             OUTILS COMMUNS AUX TESTS             //
//////////////////////////////////////////////////////

/// Prépare un fichier de tests : l'appli y utilise un dossier provisoire
/// et vide, JAMAIS les vraies données de l'utilisateur. Ce dossier est
/// supprimé à la fin. À appeler au début de chaque main().
///
/// Tous les tests d'un même fichier partagent la même base.
Directory useTestFolder() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  SharedPreferences.setMockInitialValues({}); // réglages vides

  // Rangé comme le vrai : …\<éditeur>\<appli> (voir DataMove)
  final Directory top = Directory.systemTemp.createTempSync('mythopolis_test');
  final Directory dir = Directory('${top.path}\\Mythopolis\\mythopolis')
    ..createSync(recursive: true);

  // L'appli demande son dossier au système : on répond le dossier provisoire
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);

  tearDownAll(() async {
    await DatabaseHelper().close();
    top.deleteSync(recursive: true);
  });
  return dir;
}

/// Ajoute une ligne à [table]. Seules les colonnes utiles au test sont dans
/// [values] : les autres colonnes obligatoires reçoivent une valeur bidon.
Future<void> addRow(Database db, String table, Map<String, Object?> values) async {
  final Map<String, Object?> row = {...values};
  for (final column in await db.rawQuery('PRAGMA table_info($table)')) {
    final String name = column['name'] as String;
    final bool isRequired = (column['notnull'] == 1 || column['pk'] != 0) &&
        column['dflt_value'] == null;
    if (row.containsKey(name) || !isRequired) continue;
    if ((column['type'] as String).contains('TEXT')) {
      row[name] = 'x';
    } else if (column['pk'] == 0) {
      row[name] = 1; // (un numéro de ligne, lui, est donné par la base)
    }
  }
  await db.insert(table, row);
}

/// Laisse le temps à l'écran de lire la base et de se redessiner.
Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}
