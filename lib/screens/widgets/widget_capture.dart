import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//          PRENDRE UN WIDGET EN PHOTO              //
//////////////////////////////////////////////////////

/// Une photo, en JPEG, avec sa taille en pixels.
typedef CapturedJpeg = ({Uint8List bytes, int width, int height});

/// Dessine [child] HORS de l'écran (l'utilisateur ne voit rien), en thème
/// clair sur fond blanc, attend que ses images soient chargées, puis appelle
/// [use] qui prend les photos voulues. Tout est retiré à la fin.
///
/// [child] choisit sa taille : il peut être bien plus grand que l'écran.
/// [pixelRatio] : la finesse (2 = deux pixels par pixel de [child]).
Future<T> captureWidget<T>(
  OverlayState overlay, {
  required Widget child,
  required double pixelRatio,
  required Future<T> Function(WidgetCapture capture) use,
}) async {
  final GlobalKey key = GlobalKey();
  final OverlayEntry entry = OverlayEntry(
    // Très loin à gauche de l'écran
    builder: (context) => Positioned(
      left: -200000,
      top: 0,
      child: ExcludeSemantics(
        child: ExcludeFocus(
          child: MediaQuery(
            // Les images sont lues à la finesse de la photo, et les textes
            // gardent leur taille normale (pas celle choisie dans Windows)
            data: MediaQuery.of(context)
                .copyWith(devicePixelRatio: pixelRatio, textScaler: TextScaler.noScaling),
            child: Theme(
              data: kLightThemeData,
              child: _CaptureArea(
                key: key,
                child: Material(color: Colors.white, child: child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    await _waitUntilReady(key);
    return await use(
        WidgetCapture._(key.currentContext!.findRenderObject()! as _RenderCaptureArea, pixelRatio));
  } finally {
    entry.remove();
    entry.dispose();
  }
}

/// Attend que tout soit dessiné : les images sont lues une à une et, quand il
/// n'y a plus rien de nouveau trois fois de suite, c'est prêt. (Une image qui
/// ne se charge jamais ne bloque pas : on arrête d'attendre après 15 s.)
Future<void> _waitUntilReady(GlobalKey key) async {
  final DateTime limit = DateTime.now().add(const Duration(seconds: 15));
  final Set<ImageProvider> known = {};
  int calm = 0;
  while (calm < 3 && DateTime.now().isBefore(limit)) {
    await WidgetsBinding.instance.endOfFrame;
    final BuildContext? root = key.currentContext;
    if (root == null || !root.mounted) throw Exception("L'export a été interrompu.");

    bool isWaiting = false; // une image est affichée, mais encore vide
    final List<Future<void>> loading = [];
    void visit(Element element) {
      final ImageProvider? image = switch (element.widget) {
        Image(:final image) => image,
        DecoratedBox(decoration: BoxDecoration(:final image?)) => image.image,
        _ => null,
      };
      if (image != null && known.add(image)) {
        // (Image introuvable : le widget montre son dessin de remplacement)
        loading.add(precacheImage(image, element, onError: (_, _) {}));
      }
      if (element.widget case RawImage(image: null)) isWaiting = true;
      element.visitChildren(visit);
    }

    root.visitChildElements(visit);
    calm = loading.isEmpty && !isWaiting ? calm + 1 : 0;
    await Future.wait(loading).timeout(limit.difference(DateTime.now()), onTimeout: () => const []);
  }
}


//////////////////////////////////////////////////////
//                   LES PHOTOS                     //
//////////////////////////////////////////////////////

/// Le widget dessiné, prêt à être pris en photo.
class WidgetCapture {
  final _RenderCaptureArea _area;
  final double _pixelRatio;

  const WidgetCapture._(this._area, this._pixelRatio);

  /// Le dessin, pour mesurer ce qu'il contient, et sa taille.
  RenderBox get box => _area;
  Size get size => _area.size;

  /// La photo est faite par carreaux de cette taille : la carte graphique
  /// refuse les images trop grandes.
  static const int _tile = 4096;

  /// Limites d'une photo : le format JPEG s'arrête à 65 535 pixels de côté ;
  /// et au-delà de 40 millions de pixels, elle prendrait trop de mémoire.
  /// Au-dessus, elle est moins fine.
  static const double _maxSide = 65000;
  static const double _maxPixels = 40e6;

  /// La photo de la partie [part] (null : tout).
  Future<CapturedJpeg> jpeg([Rect? part]) async {
    final photo = await _shoot(part ?? Offset.zero & size);
    return (
      bytes: await _encode(photo.pixels, photo.width, photo.height),
      width: photo.width,
      height: photo.height,
    );
  }

  /// Où couper le dessin près de la hauteur [y] : là où une ligne de pixels
  /// est la plus vide. (Le bas d'un « g » dépasse parfois un peu sur la ligne
  /// de texte suivante : couper pile entre les deux le rognerait.)
  Future<double> emptiestNear(double y) async {
    const double reach = 2.5; // cherché autant au-dessus qu'en dessous
    final Rect strip = Rect.fromLTRB(
        0, math.max(0, y - reach), size.width, math.min(size.height, y + reach));
    final photo = await _shoot(strip);
    double best = y;
    int bestInk = -1;
    for (int line = 0; line < photo.height; line++) {
      // Les pixels qui ne sont pas (presque) blancs, d'après leur vert
      int ink = 0;
      for (int x = 0; x < photo.width; x++) {
        if (photo.pixels[(line * photo.width + x) * 4 + 1] < 245) ink++;
      }
      final double here = strip.top + line * strip.height / photo.height;
      // Autant de vide : la plus proche de [y]
      if (bestInk < 0 || ink < bestInk || (ink == bestInk && (here - y).abs() < (best - y).abs())) {
        bestInk = ink;
        best = here;
      }
    }
    return best;
  }

  /// Les pixels de la partie [area] (4 nombres par pixel).
  Future<({Uint8List pixels, int width, int height})> _shoot(Rect area) async {
    final double ratio = [
      _pixelRatio,
      _maxSide / area.longestSide,
      math.sqrt(_maxPixels / (area.width * area.height)),
    ].reduce(math.min);
    // (+ 0.01 : un arrondi ne doit pas faire perdre un pixel)
    final int width = math.max(1, (area.width * ratio + 0.01).floor());
    final int height = math.max(1, (area.height * ratio + 0.01).floor());

    // Les carreaux sont recopiés ligne par ligne à leur place
    final Uint8List pixels = Uint8List(width * height * 4);
    for (int top = 0; top < height; top += _tile) {
      for (int left = 0; left < width; left += _tile) {
        final int tileWidth = math.min(_tile, width - left);
        final int tileHeight = math.min(_tile, height - top);
        final ui.Image tile = await _area.photo(
          Rect.fromLTWH(area.left + left / ratio, area.top + top / ratio, tileWidth / ratio,
              tileHeight / ratio),
          ratio,
        );
        final int lineBytes = tile.width * 4; // (parfois un pixel de plus)
        final Uint8List bytes = (await tile.toByteData())!.buffer.asUint8List();
        tile.dispose();
        for (int y = 0; y < tileHeight; y++) {
          final int to = ((top + y) * width + left) * 4;
          pixels.setRange(to, to + tileWidth * 4, bytes, y * lineBytes);
        }
      }
    }
    return (pixels: pixels, width: width, height: height);
  }

  /// Les pixels → un JPEG, dans un autre fil : l'appli ne se fige pas.
  static Future<Uint8List> _encode(Uint8List pixels, int width, int height) =>
      Isolate.run(() => img.encodeJpg(
            img.Image.fromBytes(
                width: width, height: height, bytes: pixels.buffer, numChannels: 4),
            quality: 92,
          ));
}


//////////////////////////////////////////////////////
//             LA ZONE PRISE EN PHOTO               //
//////////////////////////////////////////////////////

/// Un RepaintBoundary (que Flutter sait changer en image), qui accepte en plus
/// de n'en donner qu'une partie.
class _CaptureArea extends SingleChildRenderObjectWidget {
  const _CaptureArea({super.key, super.child});

  @override
  _RenderCaptureArea createRenderObject(BuildContext context) => _RenderCaptureArea();
}

class _RenderCaptureArea extends RenderRepaintBoundary {
  Future<ui.Image> photo(Rect part, double pixelRatio) =>
      (layer! as OffsetLayer).toImage(part, pixelRatio: pixelRatio);
}
