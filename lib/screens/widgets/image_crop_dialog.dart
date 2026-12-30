import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Recadrage LIBRE d'une image (images insérées dans les notes).
///
/// L'image entière est affichée ; un cadre la couvre au départ en
/// entier (valider tout de suite = garder toute l'image). On tire les
/// bords ou les coins du cadre pour couper : les proportions sont libres.
/// Pas de zoom, de déplacement ni de rotation (contrairement à
/// BackgroundCropDialog, qui sert aux fonds et aux bannières).
///
/// Retourne la zone gardée en pixels de l'image ORIGINALE (même format
/// que pour les fonds : CropArea, sans rotation), ou null si annulé.
class ImageCropDialog extends StatefulWidget {
  final String imagePath;
  final String title;

  const ImageCropDialog({
    super.key,
    required this.imagePath,
    this.title = "Recadrer l'image",
  });

  /// Ouvre l'outil et attend le résultat.
  static Future<CropArea?> show(
    BuildContext context, {
    required String imagePath,
    String title = "Recadrer l'image",
  }) {
    return showDialog<CropArea>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ImageCropDialog(imagePath: imagePath, title: title),
    );
  }

  @override
  State<ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<ImageCropDialog> {

  /// Taille minimale du cadre, en pixels À L'ÉCRAN (pour qu'il reste
  /// attrapable).
  static const double _minFrameSide = 30;

  /// Taille de la zone qu'on attrape autour d'un coin ou d'un bord.
  static const double _handleSize = 24;

  // Image affichée : éventuellement décodée en plus petit pour l'écran.
  // Les calculs se font toujours dans les dimensions ORIGINALES.
  ui.Image? _displayImage;
  late double _imageWidth;   // largeur originale (px)
  late double _imageHeight;  // hauteur originale (px)
  String? _error;

  /// Zone gardée, en pixels de l'image originale. Indépendante de la
  /// taille de la fenêtre : si on la redimensionne, rien ne bouge.
  Rect _crop = Rect.zero;

  /// Où l'image est dessinée à l'écran (recalculé à chaque layout).
  Rect _imageRect = Rect.zero;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _displayImage?.dispose();
    super.dispose();
  }

  /// Lit les dimensions originales SANS décoder l'image entière, puis
  /// décode une version d'au plus 2048 px de côté pour l'affichage
  /// (même méthode que BackgroundCropDialog).
  Future<void> _loadImage() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);

      final int width = descriptor.width;
      final int height = descriptor.height;
      const int maxDisplaySide = 2048;
      final double ratio = math.min(1, maxDisplaySide / math.max(width, height));

      final codec = await descriptor.instantiateCodec(
        targetWidth: (width * ratio).round(),
        targetHeight: (height * ratio).round(),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();

      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _displayImage = frame.image;
        _imageWidth = width.toDouble();
        _imageHeight = height.toDouble();
        _crop = Rect.fromLTWH(0, 0, _imageWidth, _imageHeight); // image entière
      });
    } catch (e) {
      if (mounted) setState(() => _error = "Impossible de lire l'image. ${errorMessage(e)}");
    }
  }


  //////////////////////////////////////////////////////
  //                     CALCULS                      //
  //////////////////////////////////////////////////////

  /// Plus grand rectangle aux proportions de l'image qui tient dans
  /// [viewport], avec une marge pour attraper les poignées du bord.
  Rect _computeImageRect(Size viewport) {
    const double margin = 32;
    final double availableW = math.max(1, viewport.width - 2 * margin);
    final double availableH = math.max(1, viewport.height - 2 * margin);
    // Jamais agrandie au-delà de sa taille réelle
    final double scale = math.min(
      1,
      math.min(availableW / _imageWidth, availableH / _imageHeight),
    );
    return Rect.fromCenter(
      center: viewport.center(Offset.zero),
      width: _imageWidth * scale,
      height: _imageHeight * scale,
    );
  }

  /// Pixels écran par pixel de l'image originale.
  double get _scale => _imageRect.width / _imageWidth;

  /// Le cadre à l'écran (la zone gardée, convertie en pixels écran).
  Rect get _frame => Rect.fromLTRB(
        _imageRect.left + _crop.left * _scale,
        _imageRect.top + _crop.top * _scale,
        _imageRect.left + _crop.right * _scale,
        _imageRect.top + _crop.bottom * _scale,
      );

  /// Déplace le(s) bord(s) désigné(s) par [handle] de [delta] pixels écran.
  /// [handle] : x = -1 bord gauche, 1 bord droit, 0 aucun ; pareil en y
  /// (-1 haut, 1 bas). Un coin bouge donc deux bords à la fois.
  /// Le cadre reste dans l'image et garde une taille minimale.
  void _dragHandle(Alignment handle, Offset delta) {
    final Offset d = delta / _scale; // en pixels de l'image
    // Taille minimale en pixels de l'image (jamais plus que l'image)
    final double minW = math.min(_minFrameSide / _scale, _imageWidth);
    final double minH = math.min(_minFrameSide / _scale, _imageHeight);

    double left = _crop.left, top = _crop.top;
    double right = _crop.right, bottom = _crop.bottom;

    if (handle.x < 0) left = (left + d.dx).clamp(0.0, right - minW);
    if (handle.x > 0) right = (right + d.dx).clamp(left + minW, _imageWidth);
    if (handle.y < 0) top = (top + d.dy).clamp(0.0, bottom - minH);
    if (handle.y > 0) bottom = (bottom + d.dy).clamp(top + minH, _imageHeight);

    setState(() => _crop = Rect.fromLTRB(left, top, right, bottom));
  }

  /// Zone retenue, au format commun des outils de recadrage (sans rotation).
  CropArea _computeCropArea() {
    return (
      centerX: _crop.center.dx,
      centerY: _crop.center.dy,
      width: _crop.width,
      height: _crop.height,
      rotation: 0,
    );
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: math.min(screen.width * 0.9, 1100),
        height: screen.height * 0.85,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                widget.title,
                // Police des grands titres, sans gras
                style: const TextStyle(
                  fontSize: 18,
                  fontFamily: MenuLook.titleFont,
                ),
              ),
            ),
            Expanded(child: _buildCropArea()),
            _buildControls(),
          ],
        ),
      ),
    );
  }

  /// Zone de travail : image, voile gris hors du cadre, poignées.
  Widget _buildCropArea() {
    if (_error != null) return Center(child: Text(_error!));
    final ui.Image? image = _displayImage;
    if (image == null) return const Center(child: CircularProgressIndicator());

    return ClipRect(
      child: ColoredBox(
        color: Colors.grey.shade900,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _imageRect = _computeImageRect(constraints.biggest);
            final Rect frame = _frame;

            return Stack(
              children: [
                // L'image entière, fixe
                Positioned.fromRect(
                  rect: _imageRect,
                  child: RawImage(
                    image: image,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                // Voile + bordure + petits carrés des poignées
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _CropOverlayPainter(_imageRect, frame)),
                  ),
                ),
                // Zones qu'on attrape (invisibles) : 4 bords puis 4 coins
                // (les coins en dernier : au-dessus des bords)
                for (final Alignment handle in const [
                  Alignment.topCenter, Alignment.bottomCenter,
                  Alignment.centerLeft, Alignment.centerRight,
                  Alignment.topLeft, Alignment.topRight,
                  Alignment.bottomLeft, Alignment.bottomRight,
                ])
                  _buildHandle(handle, frame),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Zone invisible qu'on attrape pour tirer un bord ou un coin.
  /// Un bord s'attrape sur toute sa longueur (entre les deux coins).
  Widget _buildHandle(Alignment handle, Rect frame) {
    const double half = _handleSize / 2;
    // Point de la poignée : coin, ou milieu d'un bord
    final Offset point = Offset(
      frame.left + (handle.x + 1) / 2 * frame.width,
      frame.top + (handle.y + 1) / 2 * frame.height,
    );

    final Rect area;
    final MouseCursor cursor;
    if (handle.x != 0 && handle.y != 0) {
      // Coin : petit carré centré sur le coin
      area = Rect.fromCenter(center: point, width: _handleSize, height: _handleSize);
      // Haut-gauche / bas-droite : flèche "\" ; les deux autres : "/"
      cursor = handle.x == handle.y
          ? SystemMouseCursors.resizeUpLeftDownRight
          : SystemMouseCursors.resizeUpRightDownLeft;
    } else if (handle.x == 0) {
      // Bord haut ou bas : toute la largeur, moins les coins
      area = Rect.fromLTWH(
        frame.left + half, point.dy - half,
        math.max(0, frame.width - _handleSize), _handleSize,
      );
      cursor = SystemMouseCursors.resizeUpDown;
    } else {
      // Bord gauche ou droit : toute la hauteur, moins les coins
      area = Rect.fromLTWH(
        point.dx - half, frame.top + half,
        _handleSize, math.max(0, frame.height - _handleSize),
      );
      cursor = SystemMouseCursors.resizeLeftRight;
    }

    return Positioned.fromRect(
      rect: area,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque, // attrapable même si invisible
          onPanUpdate: (details) => _dragHandle(handle, details.delta),
        ),
      ),
    );
  }

  /// Image entière, Annuler / Valider.
  Widget _buildControls() {
    final bool ready = _displayImage != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          TextButton.icon(
            icon: const Icon(Icons.crop_free),
            label: const Text('Image entière'),
            onPressed: ready
                ? () => setState(
                    () => _crop = Rect.fromLTWH(0, 0, _imageWidth, _imageHeight))
                : null,
          ),
          const Spacer(),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: ready ? () => Navigator.pop(context, _computeCropArea()) : null,
            child: const Text('Valider'),
          ),
        ],
      ),
    );
  }
}


//////////////////////////////////////////////////////
//                  VOILE DU CADRE                  //
//////////////////////////////////////////////////////

/// Grise l'image hors du cadre, dessine la bordure du cadre et un petit
/// carré blanc sur chaque coin et au milieu de chaque bord.
class _CropOverlayPainter extends CustomPainter {
  final Rect imageRect;
  final Rect frame;

  _CropOverlayPainter(this.imageRect, this.frame);

  @override
  void paint(Canvas canvas, Size size) {
    // evenOdd : le cadre "perce" le rectangle de l'image
    final Path veil = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addRect(frame);
    canvas.drawPath(veil, Paint()..color = Colors.black.withValues(alpha: 0.6));

    canvas.drawRect(
      frame,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Petits carrés des poignées
    final Paint fill = Paint()..color = Colors.white;
    final Paint border = Paint()
      ..color = Colors.black54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final double fx in [0, 0.5, 1]) {
      for (final double fy in [0, 0.5, 1]) {
        if (fx == 0.5 && fy == 0.5) continue; // pas au centre
        final Offset point = Offset(
          frame.left + fx * frame.width,
          frame.top + fy * frame.height,
        );
        final Rect square = Rect.fromCenter(center: point, width: 10, height: 10);
        canvas.drawRect(square, fill);
        canvas.drawRect(square, border);
      }
    }
  }

  @override
  bool shouldRepaint(_CropOverlayPainter oldDelegate) =>
      oldDelegate.frame != frame || oldDelegate.imageRect != imageRect;
}
