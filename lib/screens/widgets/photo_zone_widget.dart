import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/photo_zone.dart';
import 'package:mythopolis/screens/widgets/dashed_border_painter.dart';
import 'package:mythopolis/screens/widgets/empty_photo_shape.dart';
import 'package:mythopolis/screens/widgets/photo_in_shape.dart';
import 'package:mythopolis/utils/shape_catalog.dart';


//////////////////////////////////////////////////////
//              WIDGET RÉUTILISABLE                 //
//////////////////////////////////////////////////////

/// Une zone photo posée sur la page d'une template.
///
/// Même principe que TextZoneWidget : à placer dans un Stack de la
/// taille du canvas ; coordonnées stockées en fractions de la page.
///
/// Comportement :
/// - clic        → sélectionne la zone (bordure + 4 poignées de coin)
/// - glisser     → déplace la zone
/// - poignées de COIN → redimensionne en GARDANT LES PROPORTIONS actuelles
/// - poignées de BORD (milieu des côtés) → change seulement la largeur ou
///   la hauteur : la forme se DÉFORME
/// - clic droit  → menu commun des zones (affiché par PageCanvas), avec
///   « Proportions initiales »
///
/// Dans la template, la forme est affichée en gris opaque avec une icône photo :
/// la vraie photo sera choisie dans la fiche.
/// Avec [outlineOnly] (photo placée sous l'image de fond), seul un contour
/// en pointillés est dessiné, par-dessus le fond.
class PhotoZoneWidget extends StatefulWidget {
  final PhotoZone zone;

  /// Taille du canvas en pixels (ex. 1240 × 1754 pour un A4).
  final Size canvasSize;

  /// Nombre de pixels du canvas pour 1 pixel d'écran (voir TextZoneWidget).
  final double uiScale;

  final bool isSelected;
  /// true : contour en pointillés seulement (photo sous le fond).
  final bool outlineOnly;
  /// false : rendu final (lecture de fiche). Une zone sans photo est
  /// alors invisible.
  final bool decorated;
  /// true (template) : on déplace et redimensionne la zone.
  /// false (fiche) : la zone est fixe.
  final bool canEditLayout;
  final VoidCallback onSelect;
  /// Fiche en édition : clic sur la zone = choisir la photo. null : rien.
  final VoidCallback? onPickPhoto;
  /// Fin d'un déplacement / redimensionnement, en fractions de la page.
  final ValueChanged<Rect> onRectChanged;
  /// Clic droit : position de la souris (écran). null : pas de menu.
  final ValueChanged<Offset>? onContextMenu;

  const PhotoZoneWidget({
    super.key,
    required this.zone,
    required this.canvasSize,
    required this.uiScale,
    required this.isSelected,
    this.outlineOnly = false,
    this.decorated = true,
    this.canEditLayout = true,
    required this.onSelect,
    this.onPickPhoto,
    required this.onRectChanged,
    required this.onContextMenu,
  });

  @override
  State<PhotoZoneWidget> createState() => _PhotoZoneWidgetState();
}

class _PhotoZoneWidgetState extends State<PhotoZoneWidget> {

  // Rectangle (pixels du canvas) pendant un geste en cours.
  // null = pas de geste : on affiche la position enregistrée.
  Rect? _gestureRect;

  // Forme à afficher (chargée et recadrée par ShapeCatalog)
  Future<ShapeInfo>? _shape;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _loadShape();
  }

  @override
  void didUpdateWidget(covariant PhotoZoneWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Nouvelle version venue de la base : le geste est terminé
    if (!identical(oldWidget.zone, widget.zone)) _gestureRect = null;
    if (oldWidget.zone.shapePath != widget.zone.shapePath) _loadShape();
  }

  void _loadShape() {
    final String? path = widget.zone.shapePath;
    _shape = path == null ? null : ShapeCatalog.load(path);
  }


  //////////////////////////////////////////////////////
  //                   GÉOMÉTRIE                      //
  //////////////////////////////////////////////////////

  /// Position enregistrée, convertie de fractions en pixels du canvas.
  Rect get _savedRect => Rect.fromLTWH(
        widget.zone.topLeftCornerX * widget.canvasSize.width,
        widget.zone.topLeftCornerY * widget.canvasSize.height,
        widget.zone.width * widget.canvasSize.width,
        widget.zone.height * widget.canvasSize.height,
      );

  /// Rectangle affiché : celui du geste en cours, sinon l'enregistré.
  Rect get _rect => _gestureRect ?? _savedRect;

  /// Proportions à conserver (largeur / hauteur), prises sur la position
  /// enregistrée : elles ne dérivent pas pendant le geste.
  double get _ratio => _savedRect.width / _savedRect.height;

  /// Demi-taille d'une poignée, en pixels du canvas (≈ 6 px à l'écran).
  double get _handleHalf => 6 * widget.uiScale;

  /// Taille minimale du plus petit côté (≈ 24 px à l'écran).
  double get _minSize => 24 * widget.uiScale;

  /// Déplace la zone sans la faire sortir de la page.
  void _move(Offset delta) {
    final Rect r = _rect;
    setState(() {
      _gestureRect = Rect.fromLTWH(
        (r.left + delta.dx).clamp(0, widget.canvasSize.width - r.width),
        (r.top + delta.dy).clamp(0, widget.canvasSize.height - r.height),
        r.width,
        r.height,
      );
    });
  }

  /// Redimensionne depuis le coin (ax, ay) — ax/ay valent -1 ou 1 —
  /// en gardant les proportions ACTUELLES (celles d'avant le geste,
  /// même si la zone a été déformée). Le coin opposé ne bouge pas.
  void _resize(int ax, int ay, Offset delta) {
    final Rect r = _rect;
    final double ratio = _ratio;
    final double pageW = widget.canvasSize.width;
    final double pageH = widget.canvasSize.height;

    // Coin fixe : l'opposé de celui qu'on tire
    final Offset anchor = Offset(
      ax == 1 ? r.left : r.right,
      ay == 1 ? r.top : r.bottom,
    );

    // Largeur voulue : moyenne de ce que demandent le mouvement
    // horizontal et le mouvement vertical (converti en largeur)
    final double widthFromX = r.width + ax * delta.dx;
    final double widthFromY = (r.height + ay * delta.dy) * ratio;
    double width = (widthFromX + widthFromY) / 2;

    // Limites : rester dans la page (depuis le coin fixe) et ne pas
    // devenir trop petit (aucun côté sous _minSize)
    final double spaceX = ax == 1 ? pageW - anchor.dx : anchor.dx;
    final double spaceY = ay == 1 ? pageH - anchor.dy : anchor.dy;
    final double maxWidth = math.min(spaceX, spaceY * ratio);
    final double minWidth = math.min(math.max(_minSize, _minSize * ratio), maxWidth);
    width = width.clamp(minWidth, maxWidth);
    final double height = width / ratio;

    setState(() {
      _gestureRect = Rect.fromLTWH(
        ax == 1 ? anchor.dx : anchor.dx - width,
        ay == 1 ? anchor.dy : anchor.dy - height,
        width,
        height,
      );
    });
  }

  /// Redimensionne depuis le milieu d'un BORD, sans garder les
  /// proportions (la forme se déforme) :
  /// - (ax, 0), ax = -1 ou 1 : bord gauche / droit → la largeur change ;
  /// - (0, ay), ay = -1 ou 1 : bord haut / bas → la hauteur change.
  /// Le bord opposé ne bouge pas.
  void _resizeEdge(int ax, int ay, Offset delta) {
    final Rect r = _rect;
    double left = r.left, top = r.top, right = r.right, bottom = r.bottom;

    if (ax == 1) {
      // Bord droit : entre (gauche + taille mini) et le bord de la page
      right = (r.right + delta.dx).clamp(r.left + _minSize, widget.canvasSize.width);
    } else if (ax == -1) {
      // Bord gauche : entre 0 et (droite - taille mini)
      left = (r.left + delta.dx).clamp(0, r.right - _minSize);
    }
    if (ay == 1) {
      // Bord bas
      bottom = (r.bottom + delta.dy).clamp(r.top + _minSize, widget.canvasSize.height);
    } else if (ay == -1) {
      // Bord haut
      top = (r.top + delta.dy).clamp(0, r.bottom - _minSize);
    }

    setState(() => _gestureRect = Rect.fromLTRB(left, top, right, bottom));
  }

  /// Fin d'un geste : on remonte la nouvelle position en fractions.
  void _commitGesture() {
    final Rect? r = _gestureRect;
    if (r == null) return;
    final Size c = widget.canvasSize;
    widget.onRectChanged(Rect.fromLTWH(
      r.left / c.width,
      r.top / c.height,
      r.width / c.width,
      r.height / c.height,
    ));
  }

  /// Menu du clic droit, ouvert à la position de la souris.
  void _showContextMenu(TapUpDetails details) {
    widget.onSelect();
    widget.onContextMenu?.call(details.globalPosition);
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // Lecture de fiche, pas de photo choisie : rien à montrer
    if (!widget.decorated && widget.zone.photoPath == null) {
      return const SizedBox.shrink();
    }

    final double h = _handleHalf;

    // Le widget déborde de h de chaque côté pour que les poignées, à
    // cheval sur la bordure, reçoivent les clics (voir TextZoneWidget).
    return Positioned.fromRect(
      rect: _rect.inflate(h),
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.all(h),
              child: _buildBody(),
            ),
          ),
          if (widget.isSelected && widget.canEditLayout) ..._buildHandles(),
        ],
      ),
    );
  }

  /// Couleur de la forme vide : le gris commun des zones photo vides.
  static const Color _shapeColor = kEmptyPhotoGrey;

  /// La photo si elle est choisie, sinon la forme en gris + icône photo,
  /// avec bordure si sélectionnée.
  Widget _buildBody() {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool canMove = widget.canEditLayout;
    final String? photoPath = widget.zone.photoPath;

    return GestureDetector(
      // opaque : tout le rectangle capte les clics, même transparent
      // (cas du contour seul)
      behavior: HitTestBehavior.opaque,
      // Template : sélection ; fiche : choix de la photo
      onTap: canMove ? widget.onSelect : widget.onPickPhoto,
      onSecondaryTapUp: widget.onContextMenu == null ? null : _showContextMenu,
      onPanStart: canMove ? (_) => widget.onSelect() : null,
      onPanUpdate: canMove ? (d) => _move(d.delta) : null,
      onPanEnd: canMove ? (_) => _commitGesture() : null,
      child: MouseRegion(
        cursor: !canMove
            ? (widget.onPickPhoto != null ? SystemMouseCursors.click : MouseCursor.defer)
            : widget.isSelected
                ? SystemMouseCursors.move
                : SystemMouseCursors.click,
        child: widget.outlineOnly
            ? _buildOutline(colors)
            : photoPath != null
                ? _buildPhoto(photoPath)
                : Container(
          decoration: widget.isSelected
              ? BoxDecoration(
                  border: Border.all(color: colors.primary, width: 2 * widget.uiScale),
                )
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // La forme : un masque PNG colorié en gris opaque, avec le
              // contour noir autour
              FutureBuilder<ShapeInfo>(
                future: _shape,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return _withOutline((tint) => ColoredBox(color: tint ?? _shapeColor));
                  }
                  return _withOutline((tint) => Image.memory(
                    snapshot.data!.bytes,
                    fit: BoxFit.fill,
                    color: tint ?? _shapeColor,
                    colorBlendMode: BlendMode.srcIn,
                    gaplessPlayback: true, // pas de clignotement au rebuild
                  ));
                },
              ),
              // Icône au centre, proportionnelle à la zone (commune à
              // toutes les zones photo vides)
              const EmptyPhotoIcon(),
            ],
          ),
        ),
      ),
    );
  }

  /// La photo choisie, découpée selon la forme, avec le contour noir autour.
  Widget _buildPhoto(String photoPath) {
    return FutureBuilder<ShapeInfo>(
      future: _shape,
      builder: (context, snapshot) {
        // Forme pas encore chargée : une image vide, le temps de la lire.
        // (Pas un SizedBox : l'export en PDF attend que les images vides
        // soient remplies, voir widget_capture.dart.)
        if (_shape != null && !snapshot.hasData && !snapshot.hasError) return const RawImage();
        // Forme introuvable : la photo entière
        return _withOutline((tint) =>
            PhotoInShape(path: photoPath, shape: snapshot.data, fit: BoxFit.fill, tint: tint));
      },
    );
  }

  /// Contour noir fin (≈ 1 px à l'écran) qui suit la FORME de la zone.
  ///
  /// Astuce : [image] dessine la forme ; appelée avec une couleur
  /// ([tint] = noir), elle dessine la même forme toute noire. On pose
  /// 8 copies noires décalées de 1 px (haut, bas, côtés, diagonales),
  /// puis la vraie image par-dessus : seul dépasse un liseré noir tout
  /// autour de la forme, quelle qu'elle soit (rond, étoile, cœur…).
  ///
  /// En lecture de fiche ([decorated] false) : PAS de contour, seulement
  /// l'image.
  Widget _withOutline(Widget Function(Color? tint) image) {
    if (!widget.decorated) return image(null);

    // 1 px d'écran, en pixels du canvas (le trait suit le zoom de la page)
    final double w = widget.uiScale;
    const List<Offset> directions = [
      Offset(-1, -1), Offset(0, -1), Offset(1, -1),
      Offset(-1, 0), /*  centre  */ Offset(1, 0),
      Offset(-1, 1), Offset(0, 1), Offset(1, 1),
    ];
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none, // le liseré dépasse de 1 px : ne pas couper
      children: [
        for (final Offset d in directions)
          Transform.translate(offset: d * w, child: image(Colors.black)),
        image(null), // la vraie image, au centre
      ],
    );
  }

  /// Contour seul, en pointillés : pour une photo SOUS l'image de fond.
  /// Le fond la cacherait ; ce contour, dessiné par-dessus le fond, permet
  /// de la voir et de la sélectionner. Intérieur transparent mais
  /// cliquable (HitTestBehavior.opaque est sur le GestureDetector parent).
  Widget _buildOutline(ColorScheme colors) {
    return CustomPaint(
      foregroundPainter: DashedBorderPainter(
        color: widget.isSelected ? colors.primary : Colors.grey.shade700,
        strokeWidth: (widget.isSelected ? 2 : 1.5) * widget.uiScale,
        dashLength: 6 * widget.uiScale,
      ),
      child: const SizedBox.expand(),
    );
  }

  /// Les 8 poignées : 4 coins (proportions gardées) et 4 milieux de bord
  /// (déformation). (ax, ay) : -1 = gauche / haut, 0 = milieu,
  /// 1 = droite / bas.
  List<Widget> _buildHandles() {
    const List<(int, int)> handles = [
      (-1, -1), (1, -1), (-1, 1), (1, 1), // coins
      (0, -1), (0, 1), (-1, 0), (1, 0), //   bords : haut, bas, gauche, droite
    ];
    return [
      for (final (ax, ay) in handles)
        Positioned.fill(
          child: Align(
            alignment: Alignment(ax.toDouble(), ay.toDouble()),
            child: _buildHandle(ax, ay),
          ),
        ),
    ];
  }

  /// Une poignée : petit carré blanc bordé, avec le curseur adapté.
  /// Coin (ax et ay non nuls) : proportions gardées ; bord : déformation.
  Widget _buildHandle(int ax, int ay) {
    final double size = 2 * _handleHalf;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool corner = ax != 0 && ay != 0;

    return GestureDetector(
      onPanUpdate: (d) =>
          corner ? _resize(ax, ay, d.delta) : _resizeEdge(ax, ay, d.delta),
      onPanEnd: (_) => _commitGesture(),
      child: MouseRegion(
        // Coins : diagonales ; bords : flèche gauche-droite ou haut-bas
        cursor: !corner
            ? (ax != 0 ? SystemMouseCursors.resizeLeftRight : SystemMouseCursors.resizeUpDown)
            : ax == ay
                ? SystemMouseCursors.resizeUpLeftDownRight
                : SystemMouseCursors.resizeUpRightDownLeft,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: colors.primary, width: widget.uiScale),
          ),
        ),
      ),
    );
  }
}
