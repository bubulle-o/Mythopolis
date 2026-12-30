import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show decodeImageFromList;
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/image_processing.dart';


//////////////////////////////////////////////////////
//                      MODÈLE                      //
//////////////////////////////////////////////////////

/// Une forme de zone photo, prête à afficher.
class ShapeInfo {
  /// Chemin de l'asset, ex. "lib/graphism/photo_zone/circle.png".
  /// C'est lui qui est stocké en base (PhotoZone.shapePath).
  final String assetPath;

  /// PNG recadré sur la partie visible de la forme (sans marges).
  final Uint8List bytes;

  /// La même image, déjà décodée : elle sert de pochoir pour découper les
  /// photos à l'affichage (voir PhotoInShape).
  final ui.Image image;

  /// Largeur / hauteur de la forme recadrée (1 = carré).
  final double aspectRatio;

  const ShapeInfo({
    required this.assetPath,
    required this.bytes,
    required this.image,
    required this.aspectRatio,
  });

  /// Nom affiché : le nom du fichier sans extension.
  String get name => ShapeCatalog.nameOf(assetPath);
}


//////////////////////////////////////////////////////
//                    CATALOGUE                     //
//////////////////////////////////////////////////////

/// Accès aux formes du dossier lib/graphism/photo_zone/ (déclaré dans
/// pubspec.yaml). Chaque forme est recadrée UNE fois sur sa partie
/// visible, puis gardée en mémoire.
class ShapeCatalog {
  static const String _folder = 'lib/graphism/photo_zone/';

  // Cache : une forme n'est chargée et recadrée qu'une seule fois.
  // On garde le Future pour que deux demandes simultanées n'en fassent
  // pas deux chargements.
  static final Map<String, Future<ShapeInfo>> _cache = {};

  /// Chemins de toutes les formes PNG (celles de l'appli, puis celles
  /// de l'utilisateur, voir UserGraphism), triés par nom.
  static Future<List<String>> listShapePaths() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final List<String> paths = manifest
        .listAssets()
        .where((path) => path.startsWith(_folder) && path.toLowerCase().endsWith('.png'))
        .toList();
    paths.addAll(await listUserShapePaths());
    paths.sort((a, b) => nameOf(a).compareTo(nameOf(b)));
    return paths;
  }

  /// Chemins des formes ajoutées par l'utilisateur, triés par nom.
  static Future<List<String>> listUserShapePaths() async {
    final Directory dir = await UserGraphism.folder(UserGraphism.shapeKind);
    final List<String> paths = [];
    await for (final FileSystemEntity entity in dir.list()) {
      // (Sauf les formes déjà supprimées, encore visibles un moment sous
      // Windows : voir UserGraphism.isDeleted)
      if (entity is File &&
          entity.path.toLowerCase().endsWith('.png') &&
          !UserGraphism.isDeleted(entity.path)) {
        paths.add(entity.path);
      }
    }
    paths.sort((a, b) => nameOf(a).compareTo(nameOf(b)));
    return paths;
  }

  /// "lib/graphism/photo_zone/circle.png" → "circle" (marche aussi pour
  /// un chemin Windows, avec des « \ »).
  static String nameOf(String assetPath) {
    final String fileName = assetPath.split(RegExp(r'[\\/]')).last;
    final int dot = fileName.lastIndexOf('.');
    return dot == -1 ? fileName : fileName.substring(0, dot);
  }

  /// Charge une forme (depuis le cache si déjà chargée).
  static Future<ShapeInfo> load(String assetPath) {
    return _cache.putIfAbsent(assetPath, () => _load(assetPath));
  }

  /// Oublie une forme gardée en mémoire (forme supprimée).
  static void forget(String assetPath) => _cache.remove(assetPath);

  static Future<ShapeInfo> _load(String assetPath) async {
    // Forme de l'appli : asset ; de l'utilisateur : fichier
    final Uint8List bytes = UserGraphism.isUserFile(assetPath)
        ? await File(assetPath).readAsBytes()
        : (await rootBundle.load(assetPath)).buffer.asUint8List();

    final (Uint8List png, double aspectRatio) = await trim(bytes);
    return ShapeInfo(
      assetPath: assetPath,
      bytes: png,
      image: await decodeImageFromList(png),
      aspectRatio: aspectRatio,
    );
  }

  /// Retire les marges transparentes d'un PNG de forme.
  /// Retourne le PNG recadré et ses proportions (largeur / hauteur).
  /// Sert aussi pour l'aperçu d'une forme pas encore enregistrée.
  static Future<(Uint8List, double)> trim(Uint8List bytes) async {
    // Décodage + recadrage dans un isolate : ne fige pas l'interface
    final (Uint8List png, int width, int height) =
        await Isolate.run(() => _trimTransparentMargins(bytes));
    return (png, width / height);
  }

  /// Recrée un PNG de forme tout en gris (le gris des zones photo vides),
  /// en gardant sa transparence : seule la forme compte, pas les
  /// couleurs de l'image choisie.
  static Future<Uint8List> toGrey(Uint8List bytes) =>
      Isolate.run(() => _greyShape(bytes));
}


//////////////////////////////////////////////////////
//            FORME EN GRIS (ISOLATE)               //
//////////////////////////////////////////////////////

/// Copie du PNG où chaque pixel devient gris 9E9E9E (= kEmptyPhotoGrey),
/// avec SA transparence d'origine. Réduite si elle est très grande (voir
/// kUserGraphismMaxSide).
/// Fonction de premier niveau : elle tourne dans un isolate.
Uint8List _greyShape(Uint8List bytes) {
  final img.Image? decoded = img.decodePng(bytes);
  if (decoded == null) throw Exception('Forme illisible');

  // Toujours 4 canaux (rouge, vert, bleu, transparence) sur 8 bits :
  // un PNG sans transparence ou en palette est d'abord converti
  final img.Image image = shrinkTransparent(decoded, kUserGraphismMaxSide)
      .convert(format: img.Format.uint8, numChannels: 4);

  for (final pixel in image) {
    pixel
      ..r = 0x9E
      ..g = 0x9E
      ..b = 0x9E;
    // pixel.a (transparence) n'est pas touché
  }
  return img.encodePng(image);
}


//////////////////////////////////////////////////////
//          RECADRAGE DES MARGES (ISOLATE)          //
//////////////////////////////////////////////////////

/// Retire les marges transparentes autour de la forme.
/// Retourne le PNG recadré et ses dimensions.
/// Fonction de premier niveau : elle tourne dans un isolate.
(Uint8List, int, int) _trimTransparentMargins(Uint8List bytes) {
  final img.Image? image = img.decodePng(bytes);
  if (image == null) throw Exception('Forme illisible');

  // Plus petit rectangle contenant tous les pixels visibles.
  // (alpha > 10 : on ignore les pixels quasi transparents des bords)
  int left = image.width, top = image.height, right = -1, bottom = -1;
  for (final pixel in image) {
    if (pixel.a > 10) {
      if (pixel.x < left) left = pixel.x;
      if (pixel.x > right) right = pixel.x;
      if (pixel.y < top) top = pixel.y;
      if (pixel.y > bottom) bottom = pixel.y;
    }
  }

  // Image entièrement transparente : on la garde telle quelle
  if (right < 0) return (bytes, image.width, image.height);

  final img.Image trimmed = img.copyCrop(
    image,
    x: left,
    y: top,
    width: right - left + 1,
    height: bottom - top + 1,
  );
  return (img.encodePng(trimmed), trimmed.width, trimmed.height);
}
