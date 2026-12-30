import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/photo_in_shape.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/photo_zone_service.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/shape_catalog.dart';

import 'test_tools.dart';

/// Le poids des images enregistrées, et la découpe des photos à l'affichage.
void main() {
  final Directory dir = useTestFolder();

  /// Une image toute rouge, enregistrée en PNG sur le disque.
  File redImage(String name, int width, int height) {
    final img.Image red = img.Image(width: width, height: height);
    img.fill(red, color: img.ColorRgb8(255, 0, 0));
    return File('${dir.path}\\$name')..writeAsBytesSync(img.encodePng(red));
  }

  test("l'image d'origine d'une bannière est réduite à 4096 px", () async {
    // Des couleurs au hasard, comme une photo : lourd à enregistrer
    final Random random = Random(1);
    final img.Image noise = img.Image(width: 5000, height: 500);
    for (final pixel in noise) {
      pixel.setRgb(random.nextInt(256), random.nextInt(256), random.nextInt(256));
    }
    final File big = File('${dir.path}\\grande.png')..writeAsBytesSync(img.encodePng(noise));
    final banner = await NoteService().saveBannerFiles(
        big.path, (centerX: 2500.0, centerY: 250.0, width: 4000.0, height: 500.0, rotation: 0.0));

    final img.Image original = img.decodeImage(File(banner.original).readAsBytesSync())!;
    expect((original.width, original.height), (4096, 410));
    final img.Image cropped = img.decodeImage(File(banner.cropped).readAsBytesSync())!;
    expect((cropped.width, cropped.height), (2400, 300));
  });

  test("une image d'origine déjà légère est gardée telle quelle", () {
    final img.Image tiny = img.Image(width: 1, height: 1);
    final Uint8List bytes = img.encodePng(tiny);
    final EncodedImage light = lightenOriginal(bytes, 'png', 4096)!;
    expect(light.bytes, bytes);
    expect(light.extension, 'png');
    expect(lightenOriginal(Uint8List.fromList([1, 2, 3]), 'png', 4096), isNull);
  });

  test('une icône est réduite à 1280 px, sans bord foncé', () {
    // Moitié gauche blanche, moitié droite invisible (et noire)
    final img.Image icon = img.Image(width: 2000, height: 1000, numChannels: 4);
    img.fillRect(icon, x1: 0, y1: 0, x2: 1001, y2: 999, color: img.ColorRgba8(255, 255, 255, 255));

    final img.Image small = img.decodePng(toPng(img.encodePng(icon), 1280)!)!;
    expect((small.width, small.height), (1280, 640));
    int halfVisible = 0;
    for (final pixel in small) {
      if (pixel.a > 0 && pixel.a < 255) halfVisible++;
      if (pixel.a > 0) expect(pixel.r, greaterThan(250)); // toujours blanc
    }
    expect(halfVisible, greaterThan(0)); // (le bord a bien été mélangé)

    // Déjà assez petite : même taille
    expect(img.decodePng(toPng(img.encodePng(small), 1280)!)!.width, 1280);
  });

  test('la photo d\'une zone est enregistrée en JPEG', () async {
    final db = await DatabaseHelper().database;
    // Les zones de ces tests n'ont pas de page : on ne vérifie pas les liens
    await db.execute('PRAGMA foreign_keys = OFF');
    await addRow(db, 'photoZones', {
      'id': 'photoZone_00000001',
      'parentPage': 'page_00001',
      'shapePath': UserGraphism.defaultShape,
    });
    final File photo = redImage('photo.png', 400, 400);
    await PhotoZoneService().setPhoto('photoZone_00000001', photo.path,
        (centerX: 200.0, centerY: 200.0, width: 400.0, height: 400.0, rotation: 0.0), 300, 300);

    final zone = await PhotoZoneService().loadPhotoZone('photoZone_00000001');
    expect(zone.photoPath, endsWith('.jpg'));
  });

  test('une forme supprimée devient un cercle, dans les fiches et les rubriques', () async {
    final db = await DatabaseHelper().database;
    final String shape = await UserGraphism.saveShape(
        'losange', img.encodePng(img.Image(width: 2000, height: 1000, numChannels: 4)));
    expect(img.decodePng(File(shape).readAsBytesSync())!.width, 1280);

    await addRow(db, 'photoZones', {'id': 'photoZone_00000002', 'shapePath': shape});
    await addRow(db, 'rubricFields', {'id': 'field_test', 'shapePath': shape});
    expect(await UserGraphism.countShapeUses(shape), 2);

    await UserGraphism.deleteShape(shape);
    expect(await UserGraphism.countShapeUses(shape), 0);
    expect(await UserGraphism.countShapeUses(UserGraphism.defaultShape), greaterThanOrEqualTo(2));
  });

  testWidgets('la photo est découpée dans sa forme', (tester) async {
    final File photo = redImage('carre.png', 100, 100);
    final ShapeInfo circle =
        (await tester.runAsync(() => ShapeCatalog.load(UserGraphism.defaultShape)))!;
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.square(
            dimension: 100,
            child: PhotoInShape(path: photo.path, shape: circle, fit: BoxFit.fill),
          ),
        ),
      ),
    ));
    await settle(tester); // la photo se charge

    // L'écran, en pixels, au double de la taille (comme un export)
    final ByteData pixels = (await tester.runAsync(() async {
      final ui.Image image =
          await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      return (await image.toByteData())!;
    }))!;
    int channel(int x, int y, int index) => pixels.getUint8((y * 200 + x) * 4 + index);

    // Au centre et près des 4 bords : la photo rouge
    for (final (int x, int y) in [(100, 100), (6, 100), (193, 100), (100, 6), (100, 193)]) {
      expect((channel(x, y, 0), channel(x, y, 3)), (255, 255), reason: 'en ($x, $y)');
    }
    // Dans les 4 coins : rien
    for (final (int x, int y) in [(3, 3), (196, 3), (3, 196), (196, 196)]) {
      expect(channel(x, y, 3), 0, reason: 'en ($x, $y)');
    }
  });
}
