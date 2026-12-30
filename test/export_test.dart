import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/screens/widgets/print_export.dart';
import 'package:mythopolis/services/chronology_import.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/export_service.dart';
import 'package:mythopolis/services/import_service.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/sheet_service.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/services/tutorial_service.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:provider/provider.dart';

import 'test_tools.dart';

/// Export et import, avec le tutoriel : il contient presque tous les objets
/// de l'appli. Ces tests vérifient donc aussi que le tutoriel se crée bien.
void main() {
  useTestFolder();

  setUpAll(() async {
    await IconCatalog.load();
    await IconTextures.load();
    await TutorialService().createIfMissing();
  });

  test("la carte du tutoriel a l'icône d'une nouvelle carte", () async {
    Future<void> check() async {
      final MapModel map = (await MapService().getAllMaps()).single;
      expect(map.iconDesign, MapModel.defaultIconDesign);
      expect(map.iconColors, newIconColors(ObjectKind.map, MapModel.defaultIconDesign));
    }

    await check(); // un tutoriel tout neuf

    // Un tutoriel d'avant les globes : corrigé à l'ouverture de la base
    final db = await DatabaseHelper().database;
    await db.update('maps', {'iconDesign': 'default', 'iconColors': '4294967295'});
    await db.execute('PRAGMA user_version = 61');
    await DatabaseHelper().close();
    await check();
  });

  test('.mytho : le dossier importé est complet', () async {
    final db = await DatabaseHelper().database;

    /// Combien d'objets de chaque sorte, dans toute la base.
    Future<Map<String, int>> count() async => {
          for (final String table in [
            'folders', 'notes', 'sheets', 'rubrics', 'maps', 'pins', 'scenes', 'pages', 'textZones',
          ])
            table: (await db.query(table)).length,
        };

    final Map<String, int> before = await count();
    final root = (await db.query('folders', where: 'parentFolder IS NULL')).single;
    final Uint8List file = await ExportService().buildExport(root['id'] as String);
    final String? name = await ImportService().importFile(file, null, (
      calendar: (name, {required isSame, required newName}) async => CalendarChoice.use,
      folder: (timeline) async => null,
    ));

    expect(name, isNot(root['name'])); // nom déjà pris : « … 2 »
    final Map<String, int> after = await count();
    // Les objets du dossier sont en double. (Les pages et textes des
    // templates, eux, ne partent pas avec un dossier.)
    for (final String table in ['folders', 'notes', 'sheets', 'rubrics', 'maps', 'pins', 'scenes']) {
      expect(before[table], greaterThan(0), reason: table);
      expect(after[table], before[table]! * 2, reason: table);
    }
    expect(after['pages'], greaterThan(before['pages']!));
    expect(after['textZones'], greaterThan(before['textZones']!));
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test("un fichier qui n'est pas un .mytho est refusé", () async {
    await expectLater(
      ImportService().importFile(utf8.encode('bonjour'), null, (
        calendar: (name, {required isSame, required newName}) async => null,
        folder: (timeline) async => null,
      )),
      throwsA(isA<Exception>()),
    );
  });

  testWidgets('PDF et JPEG', (tester) async {
    // Un écran vide : l'export dessine les objets sans les montrer
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => SettingsProvider(),
      child: const MaterialApp(
        localizationsDelegates: [FlutterQuillLocalizations.delegate],
        home: Scaffold(),
      ),
    ));
    final OverlayState overlay = tester.state<OverlayState>(find.byType(Overlay).first);

    /// Attend la fin de [action], en laissant l'écran se dessiner.
    Future<T> wait<T>(Future<T> Function() action) async {
      bool isDone = false;
      final Future<T> result = action().whenComplete(() => isDone = true);
      result.ignore(); // l'erreur éventuelle est relevée plus bas
      final Stopwatch watch = Stopwatch()..start();
      while (!isDone && watch.elapsed.inSeconds < 40) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(isDone, isTrue, reason: "l'export ne se termine pas");
      return result;
    }

    // Les premiers octets d'un fichier disent ce qu'il est
    void expectPdf(Uint8List file) => expect(latin1.decode(file.sublist(0, 5)), '%PDF-');
    void expectJpeg(Uint8List file) => expect(file.sublist(0, 2), [0xFF, 0xD8]);

    final sheet = (await wait(() => SheetService().getAllSheets())).first;
    expectPdf(await wait(() => sheetPdf(overlay, sheet)));
    final note = (await wait(() => NoteService().getAllNotes())).first;
    expectPdf(await wait(() => notePdf(overlay, note.id)));
    final map = (await wait(() => MapService().getAllMaps())).first;
    expectJpeg(await wait(() => mapJpeg(overlay, map)));
    final timeline = (await wait(() => TimelineService().getAllTimelines())).first;
    expectJpeg(await wait(() => timelineJpeg(overlay, timeline)));
  });
}
