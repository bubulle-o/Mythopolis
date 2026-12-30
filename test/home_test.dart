import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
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
import 'package:mythopolis/services/folder_service.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:provider/provider.dart';

import 'test_tools.dart';

/// Le vrai écran d'accueil, utilisé comme à la souris : ouvrir un dossier,
/// favoris, renommer, sélectionner et supprimer.
void main() {
  useTestFolder();

  testWidgets('accueil, dossier et favoris', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Un dossier « Monde » avec deux notes, et un dossier « Aaa »
    await tester.runAsync(() async {
      await IconTextures.load();
      await FolderService().createFolder('Monde', null, null);
      final String monde = (await FolderService().getDescendants(null)).single.id;
      await FolderService().createFolder('Aaa', null, null);
      await NoteService().createNote('Dragon', monde, null);
      await NoteService().createNote('Village', monde, null);
    });

    // Les gestes de l'utilisateur
    Future<void> click(Finder finder) async {
      await tester.tap(finder);
      await settle(tester);
    }

    Future<void> rightClick(String name) async {
      await tester.tap(find.text(name).last, buttons: kSecondaryButton);
      await settle(tester);
    }

    Future<void> doubleClick(String name) async {
      await tester.tap(find.text(name).last);
      await tester.pump(const Duration(milliseconds: 80));
      await click(find.text(name).last);
    }

    /// Clic droit → « Favoris », puis clic à côté pour fermer le menu.
    Future<void> toggleFavorite(String name) async {
      await rightClick(name);
      await click(find.text('Favoris').last);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
    }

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
        navigatorObservers: [appRouteObserver],
        home: const HomeScreen(),
      ),
    ));
    await settle(tester);

    // « Favoris » est toujours le premier, et n'a pas de menu
    expect(tester.getTopLeft(find.text('Favoris')).dx,
        lessThan(tester.getTopLeft(find.text('Aaa')).dx));
    await rightClick('Favoris');
    expect(find.text('Renommer'), findsNothing);

    // « Monde » en favori : il apparaît dans les favoris, pas « Aaa »
    await toggleFavorite('Monde');
    await doubleClick('Favoris');
    expect(find.text('Monde'), findsOneWidget);
    expect(find.text('Aaa'), findsNothing);

    // Dans « Monde » : renommer une note
    await doubleClick('Monde');
    expect(find.text('Village'), findsOneWidget);
    await rightClick('Dragon');
    await click(find.text('Renommer'));
    await tester.enterText(find.byType(TextField).last, 'Dragonne');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('Dragonne'), findsOneWidget);

    // Ctrl+clic, puis « Supprimer » et confirmer
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text('Dragonne'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.text('1 sélectionné'), findsOneWidget);
    await click(find.text('Supprimer'));
    await click(find.text('Supprimer').last);
    expect(find.text('Dragonne'), findsNothing);
    expect(find.text('Village'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
