import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart' show kNoColor;
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/icon_textures.dart';

import 'test_tools.dart';

/// Les designs d'icônes : le fond des globes, qui peut être transparent.
void main() {
  useTestFolder();

  test("un globe de l'utilisateur a un fond qui peut être transparent", () async {
    // (N'importe quelle image fait l'affaire)
    final Uint8List png =
        (await rootBundle.load(IconCatalog.mapGlobeShape)).buffer.asUint8List();
    await UserGraphism.saveLayeredDesign(ObjectKind.map, 'mars', [(png: png, colorable: false)],
        globeOnStand: true);
    await UserGraphism.saveLayeredDesign(ObjectKind.map, 'complet', [(png: png, colorable: true)]);

    // Le pied, le rond commun, puis le globe
    final List<IconLayer> mars = IconCatalog.layers(ObjectKind.map, 'mars');
    expect(mars.length, 3);
    expect(mars[0].path, endsWith('map_default.png'));
    expect(mars[1].path, IconCatalog.mapGlobeShape);
    // Une icône complète n'a ni pied, ni fond ajouté
    expect(IconCatalog.layers(ObjectKind.map, 'complet').length, 1);
    expect(IconCatalog.hasMapStand('mars'), isTrue);
    expect(IconCatalog.hasMapStand('complet'), isFalse);

    // Seul le fond peut être transparent, jamais le pied
    expect(IconCatalog.canBeTransparent(ObjectKind.map, 'mars', 0), isFalse);
    expect(IconCatalog.canBeTransparent(ObjectKind.map, 'mars', 1), isTrue);
    expect(IconCatalog.canBeTransparent(ObjectKind.map, 'complet', 0), isFalse);
    final int none = kNoColor.toARGB32();
    final List<int> colors = resolvedColors(ObjectKind.map, IconStyle('mars', [none, none]));
    expect(colors[0], isNot(none));
    expect(colors[1], none);
  });

  test("les globes de l'appli, et celui des nouvelles cartes", () async {
    await IconCatalog.load();
    // Le globe des nouvelles cartes d'abord ; le pied seul n'est plus proposé
    final List<String> designs = IconCatalog.designs(ObjectKind.map);
    expect(designs.first, MapModel.defaultIconDesign);
    expect(designs, containsAll(['Asie', 'amérique', 'océanie', 'web']));
    expect(designs, isNot(contains(MapModel.standOnlyDesign)));

    // Le pied, le fond, le globe ; « web » n'a pas de fond
    expect(IconCatalog.layers(ObjectKind.map, MapModel.defaultIconDesign).length, 3);
    expect(IconCatalog.layers(ObjectKind.map, 'web').length, 2);
    // Couleurs d'une nouvelle carte : pied blanc, fond en marbre sombre,
    // dessin doré, puis le dégradé. Sans fond (« web ») : blanc, doré.
    final [int white, int marble, int violet] = defaultIconColors(3);
    final int gold = IconTextures.gold.value;
    expect(marble, IconTextures.darkMarble.value);
    expect(newIconColors(ObjectKind.map, MapModel.defaultIconDesign), [white, marble, gold]);
    expect(newIconColors(ObjectKind.map, 'web'), [white, gold]);
    // Une couche de plus : le dégradé. Icône complète : dès le doré.
    expect(defaultMapColors(4, hasStand: true, hasBack: true), [white, marble, gold, violet]);
    expect(defaultMapColors(2, hasStand: false, hasBack: false), [gold, violet]);
    // Le pied seul reste blanc
    expect(newIconColors(ObjectKind.map, MapModel.standOnlyDesign), [white]);
    // Les couleurs déjà enregistrées ne changent pas
    final IconStyle saved = IconStyle(MapModel.defaultIconDesign, [white, marble, violet]);
    expect(resolvedColors(ObjectKind.map, saved), saved.colors);

    // Calendrier sans couleur choisie : la bande dorée
    expect(resolvedColors(ObjectKind.calendar, const IconStyle('', [])), [gold]);
    // L'épingle « Pentagramme avancé »
    expect(IconCatalog.designs(ObjectKind.pin), contains('pentagramme_avancé'));

    // Une ancienne carte garde son pied seul
    final List<IconLayer> stand = IconCatalog.layers(ObjectKind.map, MapModel.standOnlyDesign);
    expect(stand.single.path, endsWith('map_default.png'));
  });
}
