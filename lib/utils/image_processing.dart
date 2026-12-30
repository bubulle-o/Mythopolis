import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:mythopolis/models/crop_area.dart';

//////////////////////////////////////////////////////
//            TRAITEMENT D'IMAGE (ISOLATE)          //
//////////////////////////////////////////////////////
//
// Fonctions de premier niveau (hors classe) : elles tournent dans un
// isolate (Isolate.run) et ne dépendent que de leurs paramètres.
// Utilisées pour les fonds de page (PageService) et les photos des
// zones photo (PhotoZoneService).

/// Image encodée, prête à enregistrer : son contenu et son extension
/// ("png" ou "jpg").
typedef EncodedImage = ({Uint8List bytes, String extension});

/// Décode, recadre (si [crop]), redimensionne à [targetWidth] ×
/// [targetHeight] et encode. Si [shapeMask] (PNG d'une forme) est fourni,
/// tout ce qui est hors de la forme devient transparent.
///
/// Format choisi automatiquement :
/// - PNG si l'image contient de la transparence (sinon on la perdrait) ;
/// - JPEG sinon, de qualité [jpegQuality] (sur 100) : 5 à 10× plus léger,
///   sans différence visible.
/// Retourne null si l'image est illisible.
EncodedImage? processImage(
  Uint8List bytes,
  CropArea? crop,
  int targetWidth,
  int targetHeight, {
  Uint8List? shapeMask,
  int jpegQuality = 90,
}) {
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  // Applique la rotation EXIF (photos de téléphone) : sans ça, les
  // coordonnées du recadrage, calculées sur l'image telle qu'affichée,
  // ne correspondraient pas aux pixels bruts.
  img.Image image = img.bakeOrientation(decoded);

  if (crop != null) {
    image = rotateAndCrop(image, crop);
  }

  img.Image resized = img.copyResize(
    image,
    width: targetWidth,
    height: targetHeight,
    interpolation: img.Interpolation.average,
  );

  if (shapeMask != null) {
    resized = _applyShapeMask(resized, shapeMask);
  }

  if (_hasTransparency(resized)) {
    return (bytes: img.encodePng(resized), extension: 'png');
  }
  return (bytes: img.encodeJpg(resized, quality: jpegQuality), extension: 'jpg');
}

/// Image réduite, avec sa taille finale en pixels.
typedef ShrunkImage = ({Uint8List bytes, String extension, int width, int height});

/// Garde l'image ENTIÈRE (pas de recadrage) et la réduit pour que son
/// plus grand côté fasse au plus [maxSide] pixels (jamais agrandie).
/// Même choix de format automatique que [processImage].
/// Utilisé pour les images des cartes. Retourne null si illisible.
ShrunkImage? shrinkImage(Uint8List bytes, int maxSide) {
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  img.Image image = img.bakeOrientation(decoded); // rotation EXIF

  final int longest = math.max(image.width, image.height);
  if (longest > maxSide) {
    final double ratio = maxSide / longest;
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * ratio).round()),
      height: math.max(1, (image.height * ratio).round()),
      interpolation: img.Interpolation.average,
    );
  }

  final bool png = _hasTransparency(image);
  return (
    bytes: png ? img.encodePng(image) : img.encodeJpg(image, quality: 90),
    extension: png ? 'png' : 'jpg',
    width: image.width,
    height: image.height,
  );
}

/// Allège une image d'origine qu'on garde pour plus tard (bannières) : réduite
/// à [maxSide] au plus (voir [shrinkImage]). Si le résultat n'est pas plus
/// léger, l'image est gardée telle quelle, avec son [extension].
/// Retourne null si illisible.
EncodedImage? lightenOriginal(Uint8List bytes, String extension, int maxSide) {
  final ShrunkImage? light = shrinkImage(bytes, maxSide);
  if (light == null) return null;
  if (light.bytes.length >= bytes.length) return (bytes: bytes, extension: extension);
  return (bytes: light.bytes, extension: light.extension);
}

/// Réduit une image TRANSPARENTE pour que son plus grand côté fasse au plus
/// [maxSide] pixels (déjà assez petite : retournée telle quelle).
///
/// copyResize mélange les couleurs des pixels voisins, même celles des pixels
/// invisibles (souvent noirs) : les bords deviendraient foncés. On donne donc
/// d'abord à chaque couleur un poids égal à son opacité, et on l'enlève après.
img.Image shrinkTransparent(img.Image source, int maxSide) {
  final int longest = math.max(source.width, source.height);
  if (longest <= maxSide) return source;

  // Copie en 4 canaux de 8 bits (rouge, vert, bleu, transparence)
  final img.Image weighted = source.convert(format: img.Format.uint8, numChannels: 4);
  for (final pixel in weighted) {
    final double opacity = pixel.a / 255;
    pixel
      ..r = (pixel.r * opacity).round()
      ..g = (pixel.g * opacity).round()
      ..b = (pixel.b * opacity).round();
  }

  final double ratio = maxSide / longest;
  final img.Image small = img.copyResize(
    weighted,
    width: math.max(1, (source.width * ratio).round()),
    height: math.max(1, (source.height * ratio).round()),
    interpolation: img.Interpolation.average,
  );

  for (final pixel in small) {
    if (pixel.a == 0) continue; // invisible : sa couleur ne compte pas
    final double opacity = pixel.a / 255;
    pixel
      ..r = math.min(255, (pixel.r / opacity).round())
      ..g = math.min(255, (pixel.g / opacity).round())
      ..b = math.min(255, (pixel.b / opacity).round());
  }
  return small;
}

/// Vrai si au moins un pixel n'est pas complètement opaque.
bool _hasTransparency(img.Image image) {
  if (!image.hasAlpha) return false;
  for (final pixel in image) {
    if (pixel.a < pixel.maxChannelValue) return true;
  }
  return false;
}

/// Applique la zone choisie dans l'outil de recadrage (voir CropArea) :
/// 1. fait pivoter toute l'image de crop.rotation degrés (sens horaire) ;
/// 2. retrouve où se trouve le centre du cadre dans l'image pivotée ;
/// 3. découpe un rectangle droit de la taille du cadre autour.
img.Image rotateAndCrop(img.Image image, CropArea crop) {
  img.Image rotated = image;
  if (crop.rotation % 360 != 0) {
    // copyRotate agrandit l'image pour tout contenir ; le centre de
    // l'image reste au centre.
    rotated = img.copyRotate(
      image,
      angle: crop.rotation,
      interpolation: img.Interpolation.linear,
    );
  }

  // Centre du cadre, mesuré depuis le centre de l'image originale…
  final double dx = crop.centerX - image.width / 2;
  final double dy = crop.centerY - image.height / 2;
  // …tourné du même angle, puis replacé depuis le centre de l'image pivotée.
  final double radians = crop.rotation * math.pi / 180;
  final double cos = math.cos(radians);
  final double sin = math.sin(radians);
  final double centerX = rotated.width / 2 + dx * cos - dy * sin;
  final double centerY = rotated.height / 2 + dx * sin + dy * cos;

  // Rectangle à découper, gardé dans l'image (arrondis)
  final int width = crop.width.round().clamp(1, rotated.width);
  final int height = crop.height.round().clamp(1, rotated.height);
  final int x = (centerX - width / 2).round().clamp(0, rotated.width - width);
  final int y = (centerY - height / 2).round().clamp(0, rotated.height - height);

  return img.copyCrop(rotated, x: x, y: y, width: width, height: height);
}

//////////////////////////////////////////////////////
//       IMAGES AJOUTÉES PAR L'UTILISATEUR          //
//////////////////////////////////////////////////////
// (Voir UserGraphism : couches d'icônes, jauges, formes.)

/// N'importe quelle image (PNG, JPEG…) → PNG, réduit pour que son plus grand
/// côté fasse au plus [maxSide] pixels. Null si illisible.
Uint8List? toPng(Uint8List bytes, int maxSide) {
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  return img.encodePng(shrinkTransparent(img.bakeOrientation(decoded), maxSide));
}

/// La partie visible d'une forme (PNG transparent) : le rectangle qui
/// contient tous ses pixels visibles, la forme recadrée dessus, et la
/// taille de l'image entière. Null si illisible.
typedef ShapeBox = ({Uint8List trimmed, int left, int top, int width, int height,
    int fullWidth, int fullHeight});

ShapeBox? shapeBox(Uint8List png) {
  final img.Image? image = img.decodePng(png);
  if (image == null) return null;
  // Plus petit rectangle contenant tous les pixels visibles (alpha > 10)
  int left = image.width, top = image.height, right = -1, bottom = -1;
  for (final pixel in image) {
    if (pixel.a > 10) {
      if (pixel.x < left) left = pixel.x;
      if (pixel.x > right) right = pixel.x;
      if (pixel.y < top) top = pixel.y;
      if (pixel.y > bottom) bottom = pixel.y;
    }
  }
  if (right < 0) {
    // Rien de visible : toute l'image
    left = 0;
    top = 0;
    right = image.width - 1;
    bottom = image.height - 1;
  }
  final img.Image trimmed = img.copyCrop(image,
      x: left, y: top, width: right - left + 1, height: bottom - top + 1);
  return (
    trimmed: img.encodePng(trimmed),
    left: left,
    top: top,
    width: trimmed.width,
    height: trimmed.height,
    fullWidth: image.width,
    fullHeight: image.height,
  );
}

/// Photo « dans la forme » d'une icône : la photo est recadrée selon
/// [crop], réduite à la taille de la partie visible de la forme
/// ([box]), découpée dans la forme, puis posée à sa place dans une image
/// transparente de la taille de l'icône entière. Retourne le PNG, ou
/// null si la photo est illisible.
Uint8List? photoInShape(Uint8List photo, CropArea crop, ShapeBox box) {
  final EncodedImage? cut =
      processImage(photo, crop, box.width, box.height, shapeMask: box.trimmed);
  if (cut == null) return null;
  final img.Image? piece = img.decodeImage(cut.bytes);
  if (piece == null) return null;
  // Image entière transparente, puis la photo découpée à sa place
  final img.Image canvas =
      img.Image(width: box.fullWidth, height: box.fullHeight, numChannels: 4);
  img.compositeImage(canvas, piece, dstX: box.left, dstY: box.top);
  return img.encodePng(canvas);
}

/// Zoom d'une couche d'icône : l'image est réduite (zoom < 1) ou agrandie
/// (zoom > 1) autour de son CENTRE, dans une image de la MÊME taille
/// (transparente autour si réduite, bords coupés si agrandie). Toutes les
/// couches d'un design reçoivent le même zoom : elles restent
/// superposées. Retourne le PNG, ou null si illisible.
Uint8List? zoomOnCanvas(Uint8List png, double zoom) {
  final img.Image? decoded = img.decodeImage(png);
  if (decoded == null) return null;
  final img.Image image = img.bakeOrientation(decoded);
  // Image réduite / agrandie
  final img.Image resized = img.copyResize(
    image,
    width: math.max(1, (image.width * zoom).round()),
    height: math.max(1, (image.height * zoom).round()),
    interpolation: img.Interpolation.average,
  );
  // Agrandie : on garde seulement le centre, à la taille d'origine
  if (zoom >= 1) {
    final img.Image center = img.copyCrop(resized,
        x: (resized.width - image.width) ~/ 2,
        y: (resized.height - image.height) ~/ 2,
        width: image.width,
        height: image.height);
    return img.encodePng(center.numChannels == 4 ? center : center.convert(numChannels: 4));
  }
  // Réduite : posée au centre d'une image transparente de la taille
  // d'origine
  final img.Image canvas = img.Image(width: image.width, height: image.height, numChannels: 4);
  img.compositeImage(canvas, resized,
      dstX: (image.width - resized.width) ~/ 2, dstY: (image.height - resized.height) ~/ 2);
  return img.encodePng(canvas);
}

/// Le DISQUE à l'intérieur du rond gris du sceau par défaut des rubriques
/// (rubric_sceau_default.png), sous la forme d'une ShapeBox : un masque
/// rond (disque blanc opaque) placé à l'endroit du disque dans l'image.
/// Sert à découper le motif rond (voir photoInShape).
///
/// Le rond est TROUVÉ dans l'image (pas de mesures écrites en dur) :
/// 1. les pixels gris opaques (rouge = vert = bleu, entre 100 et 220)
///    forment l'anneau ; leur rectangle donne le centre ;
/// 2. depuis le bord gauche de l'anneau, sur la ligne du centre, on
///    avance tant que c'est gris : on arrive au bord du disque intérieur.
/// Le disque est agrandi de 2 px pour passer un peu sous l'anneau (pas
/// de liseré blanc). Null si illisible ou si aucun rond gris n'est
/// trouvé.
ShapeBox? sealDiscBox(Uint8List sealPng) {
  final img.Image? image = img.decodePng(sealPng);
  if (image == null) return null;

  /// Le pixel (x, y) est-il gris (anneau) ?
  bool isGrey(int x, int y) {
    final pixel = image.getPixel(x, y);
    final num r = pixel.r, g = pixel.g, b = pixel.b;
    return pixel.a > 200 &&
        r >= 100 && r <= 220 &&
        (r - g).abs() < 12 && (r - b).abs() < 12;
  }

  // 1. Rectangle des pixels gris
  int left = image.width, top = image.height, right = -1, bottom = -1;
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      if (!isGrey(x, y)) continue;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
    }
  }
  if (right < 0) return null; // pas de rond gris
  final int centerX = (left + right) ~/ 2;
  final int centerY = (top + bottom) ~/ 2;

  // 2. Épaisseur de l'anneau, sur la ligne du centre
  int inner = left;
  while (inner < centerX && isGrey(inner, centerY)) {
    inner++;
  }
  final int radius = centerX - inner + 2; // + 2 px : sous l'anneau

  // Le masque : disque blanc opaque de diamètre 2 × radius
  final int size = radius * 2;
  final img.Image mask = img.Image(width: size, height: size, numChannels: 4);
  img.fillCircle(mask,
      x: radius, y: radius, radius: radius,
      color: img.ColorRgba8(255, 255, 255, 255), antialias: true);
  return (
    trimmed: img.encodePng(mask),
    left: centerX - radius,
    top: centerY - radius,
    width: size,
    height: size,
    fullWidth: image.width,
    fullHeight: image.height,
  );
}

/// Découpe [photo] selon la forme [maskPng] : la forme est étirée à la
/// taille de la photo, puis chaque pixel de la photo garde au plus
/// l'opacité du pixel de la forme au même endroit (hors forme → transparent).
img.Image _applyShapeMask(img.Image photo, Uint8List maskPng) {
  final img.Image? decodedMask = img.decodePng(maskPng);
  if (decodedMask == null) return photo;
  final img.Image mask = img.copyResize(
    decodedMask,
    width: photo.width,
    height: photo.height,
    interpolation: img.Interpolation.average,
  );

  // Il faut un canal alpha (transparence) dans la photo
  final img.Image result = photo.numChannels == 4 ? photo : photo.convert(numChannels: 4);
  for (final pixel in result) {
    final num maskAlpha = mask.getPixel(pixel.x, pixel.y).a;
    if (maskAlpha < pixel.a) pixel.a = maskAlpha;
  }
  return result;
}
