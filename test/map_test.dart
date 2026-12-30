import 'package:flutter/gestures.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/screens/map_screen.dart';
import 'package:mythopolis/screens/widgets/pin_widgets.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/duplicate_service.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/services/tutorial_service.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';

import 'test_tools.dart';

/// Les clics sur une épingle : sur la carte du tutoriel, et sur sa copie.
void main() {
  useTestFolder();

  setUpAll(() async {
    await IconCatalog.load();
    await IconTextures.load();
    await TutorialService().createIfMissing();
    final db = await DatabaseHelper().database;
    await addRow(db, 'folders', {'id': 'folder_00001', 'name': 'Monde', 'parentFolder': null});
    await DuplicateService().duplicateTo('maps', 'map_tuto_000001', 'folder_00001');
  });

  /// Ouvre la carte du tutoriel ([isTutorial]) ou sa copie, en lecture.
  Future<void> openMap(WidgetTester tester, {required bool isTutorial}) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<MapModel> maps = (await tester.runAsync(MapService().getAllMaps))!;
    final MapModel map = maps.singleWhere((map) => isTutorialId(map.id) == isTutorial);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => SettingsProvider(),
      child: MaterialApp(
        localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
        home: MapScreen(map: map),
      ),
    ));
    await settle(tester);
  }

  /// Clique sur la première épingle, avec le bouton [buttons] de la souris.
  Future<void> clickPin(WidgetTester tester, {int buttons = kPrimaryButton}) async {
    await tester.tap(find.byType(PinIcon).first, buttons: buttons);
    await settle(tester);
  }

  testWidgets('clic droit : le menu, en lecture et en édition', (tester) async {
    await openMap(tester, isTutorial: false);

    // Lecture : le clic gauche ouvre la bulle ; le clic droit la ferme et
    // ouvre le menu
    await clickPin(tester);
    expect(find.byType(PinBubble), findsOneWidget);
    await clickPin(tester, buttons: kSecondaryButton);
    expect(find.byType(PinBubble), findsNothing);
    for (final String action in ['Modifier le texte', 'Apparence', 'Supprimer']) {
      expect(find.text(action), findsOneWidget, reason: action);
    }
    await tester.tapAt(const Offset(5, 895)); // à côté : ferme le menu
    await settle(tester);
    expect(find.text('Apparence'), findsNothing);

    // Édition : les deux clics ouvrent le menu
    await tester.tap(find.byTooltip('Modifier (Ctrl+E)'));
    await settle(tester);
    for (final int button in [kPrimaryButton, kSecondaryButton]) {
      await clickPin(tester, buttons: button);
      expect(find.text('Apparence'), findsOneWidget);
      await tester.tapAt(const Offset(5, 895));
      await settle(tester);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('carte du tutoriel : pas de menu, mais la bulle', (tester) async {
    await openMap(tester, isTutorial: true);
    await clickPin(tester, buttons: kSecondaryButton);
    expect(find.text('Apparence'), findsNothing);
    await clickPin(tester);
    expect(find.byType(PinBubble), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
