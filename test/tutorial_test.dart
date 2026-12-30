import 'package:flutter/gestures.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/providers/folder_provider.dart';
import 'package:mythopolis/providers/map_provider.dart';
import 'package:mythopolis/providers/note_provider.dart';
import 'package:mythopolis/providers/page_provider.dart';
import 'package:mythopolis/providers/rubric_provider.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/providers/scene_provider.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/providers/sheet_provider.dart';
import 'package:mythopolis/providers/sheet_template_provider.dart';
import 'package:mythopolis/screens/home_screen.dart';
import 'package:mythopolis/screens/note_read_screen.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/duplicate_service.dart';
import 'package:mythopolis/services/folder_service.dart';
import 'package:mythopolis/services/tutorial_service.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';

import 'test_tools.dart';

/// Le tutoriel est en lecture seule, mais on peut le dupliquer ailleurs.
void main() {
  useTestFolder();

  setUpAll(() async {
    await IconCatalog.load();
    await IconTextures.load();
    await TutorialService().createIfMissing();
    await FolderService().createFolder('Monde', null, null);
  });

  test('masqué : il n\'est plus proposé, sauf si déjà choisi', () {
    addTearDown(() => isTutorialHidden = false);
    expect(isOffered('calendar_tuto_000001'), isTrue);
    isTutorialHidden = true;
    expect(isOffered('calendar_tuto_000001'), isFalse);
    expect(isOffered('calendar_tuto_000001', current: 'calendar_tuto_000001'), isTrue);
    expect(isOffered('calendar_00001'), isTrue);
  });

  test('« Dupliquer vers… » : une copie normale, dans le dossier choisi', () async {
    final db = await DatabaseHelper().database;
    await addRow(db, 'folders', {'id': 'folder_00050', 'name': 'Copies', 'parentFolder': null});

    for (final String table in ['notes', 'sheets', 'rubrics', 'maps', 'scenes', 'folders']) {
      final original = (await db.query(table,
              where: 'instr(id, ?) > 0', whereArgs: [tutorialMark], orderBy: 'id', limit: 1))
          .single;
      await DuplicateService().duplicateTo(table, original['id'] as String, 'folder_00050');
      final copy =
          (await db.query(table, where: 'parentFolder = ?', whereArgs: ['folder_00050'])).single;
      expect(isTutorialId(copy['id'] as String), isFalse, reason: table);
      expect(copy['name'], '${original['name']} (copie)', reason: table);
    }
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);

    // Vers l'accueil, pour un dossier
    await DuplicateService().duplicateTo('folders', 'folder_tuto_000002', null);
    final atHome = await db.query('folders',
        where: "parentFolder IS NULL AND name = 'Autres scènes de la frise (copie)'");
    expect(isTutorialId(atHome.single['id'] as String), isFalse);
    await FolderService().deleteFolder(atHome.single['id'] as String);
    await FolderService().deleteFolder('folder_00050');
  });

  testWidgets('menus et écrans : rien ne le modifie', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> rightClick(String name) async {
      await tester.tap(find.text(name).last, buttons: kSecondaryButton);
      await settle(tester);
    }

    Future<void> doubleClick(String name) async {
      await tester.tap(find.text(name).last);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text(name).last);
      await settle(tester);
    }

    /// Le texte [text] dans la fenêtre ouverte (pas dans l'écran derrière).
    Finder inDialog(String text) =>
        find.descendant(of: find.byType(FramedDialog), matching: find.text(text));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => FolderProvider()),
        ChangeNotifierProvider(create: (_) => NoteProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => SheetTemplateProvider()),
        ChangeNotifierProvider(create: (_) => RubricTemplateProvider()),
        ChangeNotifierProvider(create: (_) => RubricProvider()),
        ChangeNotifierProvider(create: (_) => PageProvider()),
        ChangeNotifierProvider(create: (_) => SheetProvider()),
        ChangeNotifierProvider(create: (_) => MapProvider()),
        ChangeNotifierProvider(create: (_) => SceneProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
        navigatorObservers: [appRouteObserver],
        home: const HomeScreen(),
      ),
    ));
    await settle(tester);

    // Clic droit sur « Tutoriel » : seulement ce qui ne le modifie pas
    await rightClick('Tutoriel');
    expect(find.text('Dupliquer vers…'), findsOneWidget);
    expect(find.text('Exporter'), findsOneWidget);
    for (final String action in ['Renommer', 'Déplacer', 'Supprimer', 'Dupliquer']) {
      expect(find.text(action), findsNothing, reason: action);
    }

    // La fenêtre propose « Monde » et l'accueil, pas les dossiers du tutoriel
    await tester.tap(find.text('Dupliquer vers…'));
    await settle(tester);
    expect(inDialog('Monde'), findsOneWidget);
    expect(inDialog('Accueil'), findsOneWidget);
    expect(inDialog('Tutoriel'), findsNothing);
    await tester.tap(inDialog('Annuler'));
    await settle(tester);

    // « Déplacer » un dossier normal : jamais vers le tutoriel
    await rightClick('Monde');
    await tester.tap(find.text('Déplacer'));
    await settle(tester);
    expect(inDialog('Accueil'), findsOneWidget);
    expect(inDialog('Tutoriel'), findsNothing);
    await tester.tap(inDialog('Annuler'));
    await settle(tester);

    // Une note du tutoriel, dupliquée dans « Monde » avec la vraie fenêtre
    await doubleClick('Tutoriel');
    await rightClick('1. Commence ici');
    await tester.tap(find.text('Dupliquer vers…'));
    await settle(tester);
    expect(inDialog('Accueil'), findsNothing); // une note va dans un dossier
    await tester.tap(inDialog('Monde'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(inDialog('Dupliquer'));
    await settle(tester);
    await tester.runAsync(() async {
      final db = await DatabaseHelper().database;
      final copy =
          (await db.query('notes', where: "name = '1. Commence ici (copie)'")).single;
      final folder = (await db.query('folders', where: "name = 'Monde'")).single;
      expect(copy['parentFolder'], folder['id']);
    });

    // La note ouverte n'a pas de crayon
    await doubleClick('1. Commence ici');
    expect(find.byType(NoteReadScreen), findsOneWidget);
    expect(find.byTooltip('Modifier (Ctrl+E)'), findsNothing);

    expect(tester.takeException(), isNull);
  });
}
