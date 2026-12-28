import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/choice_zone.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';


//////////////////////////////////////////////////////
//          MENU DÉROULANT POSÉ SUR LA PAGE         //
//////////////////////////////////////////////////////

/// Un menu déroulant posé sur une page. Même principe que les autres
/// zones : à placer dans un Stack de la taille de la page.
///
/// - template        : clic = sélection, glisser = déplacer, poignées =
///                     redimensionner, double-clic = options, clic droit =
///                     menu commun des zones ;
/// - fiche (édition) : clic = la liste des choix ([onPick]) ;
/// - fiche (lecture) : le choix seul, sans cadre (rien si vide).
class ChoiceZoneWidget extends StatefulWidget {
  final ChoiceZone zone;

  /// Taille de la page en pixels (ex. 1240 × 1754 pour un A4).
  final Size canvasSize;

  /// Nombre de pixels de la page pour 1 pixel d'écran.
  final double uiScale;

  final bool isSelected;
  /// false : rendu final (lecture de fiche), sans cadre ni flèche.
  final bool decorated;
  /// true (template) : on déplace et redimensionne la zone.
  final bool canEditLayout;

  final VoidCallback onSelect;
  /// Double-clic (template) : ouvre les options.
  final VoidCallback onOpenOptions;
  /// Fin d'un déplacement / redimensionnement (fractions de la page).
  final ValueChanged<Rect> onRectChanged;
  /// Clic droit (template) : position de la souris à l'écran.
  final ValueChanged<Offset> onContextMenu;
  /// Fiche en édition : clic, avec la position de la souris à l'écran.
  /// null : pas de choix possible (template, lecture).
  final ValueChanged<Offset>? onPick;

  const ChoiceZoneWidget({
    super.key,
    required this.zone,
    required this.canvasSize,
    required this.uiScale,
    required this.isSelected,
    required this.decorated,
    required this.canEditLayout,
    required this.onSelect,
    required this.onOpenOptions,
    required this.onRectChanged,
    required this.onContextMenu,
    this.onPick,
  });

  @override
  State<ChoiceZoneWidget> createState() => _ChoiceZoneWidgetState();
}

class _ChoiceZoneWidgetState extends State<ChoiceZoneWidget> {

  // Cadre pendant un geste (pixels de la page) ; null = pas de geste, on
  // affiche le cadre enregistré. Sauvegardé seulement à la fin du geste.
  Rect? _gestureRect;

  @override
  void didUpdateWidget(covariant ChoiceZoneWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Nouvelle version venue de la base : le geste est terminé
    if (!identical(oldWidget.zone, widget.zone)) _gestureRect = null;
  }


  //////////////////////////////////////////////////////
  //                   GÉOMÉTRIE                      //
  //////////////////////////////////////////////////////

  /// Cadre affiché, en pixels de la page.
  Rect get _rect =>
      _gestureRect ??
      Rect.fromLTWH(
        widget.zone.topLeftCornerX * widget.canvasSize.width,
        widget.zone.topLeftCornerY * widget.canvasSize.height,
        widget.zone.width * widget.canvasSize.width,
        widget.zone.height * widget.canvasSize.height,
      );

  /// Demi-taille d'une poignée (≈ 6 px à l'écran).
  double get _handleHalf => 6 * widget.uiScale;

  /// Plus petit côté permis pour le cadre (en pixels de la page).
  static const double _minSide = 24;

  /// Comme clamp, mais sans erreur si les limites sont inversées.
  static double _clamp(double v, double lo, double hi) => math.max(lo, math.min(v, hi));

  /// Déplace la zone sans la faire sortir de la page.
  void _move(Offset delta) {
    final Rect r = _rect;
    setState(() {
      _gestureRect = Rect.fromLTWH(
        _clamp(r.left + delta.dx, 0, widget.canvasSize.width - r.width),
        _clamp(r.top + delta.dy, 0, widget.canvasSize.height - r.height),
        r.width,
        r.height,
      );
    });
  }

  /// Redimensionne depuis la poignée (ax, ay) : -1 gauche/haut, 1
  /// droite/bas, 0 = ce sens ne bouge pas.
  void _resize(int ax, int ay, Offset delta) {
    final Rect r = _rect;
    double left = r.left, top = r.top, right = r.right, bottom = r.bottom;
    if (ax == -1) left = _clamp(left + delta.dx, 0, right - _minSide);
    if (ax == 1) right = _clamp(right + delta.dx, left + _minSide, widget.canvasSize.width);
    if (ay == -1) top = _clamp(top + delta.dy, 0, bottom - _minSide);
    if (ay == 1) bottom = _clamp(bottom + delta.dy, top + _minSide, widget.canvasSize.height);
    setState(() => _gestureRect = Rect.fromLTRB(left, top, right, bottom));
  }

  /// Fin d'un geste : on enregistre, en fractions de la page.
  void _commit() {
    final Rect? r = _gestureRect;
    if (r == null) return;
    final Size c = widget.canvasSize;
    widget.onRectChanged(Rect.fromLTWH(
      r.left / c.width, r.top / c.height, r.width / c.width, r.height / c.height,
    ));
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final double h = _handleHalf;
    // Le widget déborde de h de chaque côté, pour que les poignées (à
    // cheval sur les bords) reçoivent les clics
    return Positioned.fromRect(
      rect: _rect.inflate(h),
      child: IgnorePointer(
        // Lecture de fiche : la zone ne réagit pas
        ignoring: !widget.canEditLayout && widget.onPick == null,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(padding: EdgeInsets.all(h), child: _buildBody()),
            ),
            if (widget.canEditLayout && widget.isSelected) ..._buildHandles(),
          ],
        ),
      ),
    );
  }

  /// Le cadre, avec ses gestes (différents dans la template et la fiche).
  Widget _buildBody() {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final double px = widget.uiScale; // 1 pixel d'écran

    final Widget content = Container(
      decoration: !widget.decorated
          ? null // lecture : pas de cadre
          : BoxDecoration(
              border: widget.isSelected && widget.canEditLayout
                  ? Border.all(color: colors.primary, width: 2 * px)
                  : Border.all(color: Colors.grey.withValues(alpha: 0.6), width: px),
            ),
      child: Stack(
        children: [
          Positioned.fill(child: _buildChoice()),
          // Petite flèche : montre que c'est un menu déroulant
          if (widget.decorated)
            Positioned(
              right: 0,
              bottom: 0,
              child: Icon(Icons.arrow_drop_down, size: 18 * px, color: Colors.grey),
            ),
        ],
      ),
    );

    // ── Fiche : un clic ouvre la liste des choix ──
    if (!widget.canEditLayout) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque, // tout le cadre est cliquable
        onTapUp: (details) => widget.onPick?.call(details.globalPosition),
        child: MouseRegion(cursor: SystemMouseCursors.click, child: content),
      );
    }

    // ── Template : mise en page ──
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onSelect,
      onDoubleTap: widget.onOpenOptions,
      onSecondaryTapUp: (details) {
        widget.onSelect();
        widget.onContextMenu(details.globalPosition);
      },
      onPanStart: (_) => widget.onSelect(),
      onPanUpdate: (details) => _move(details.delta),
      onPanEnd: (_) => _commit(),
      child: MouseRegion(
        cursor: widget.isSelected ? SystemMouseCursors.move : SystemMouseCursors.click,
        child: content,
      ),
    );
  }

  /// Ce qui est affiché dans le cadre :
  /// - template : le 1er choix, comme aperçu du style (« — » si aucun) ;
  /// - fiche    : le choix fait ; vide = « — » en édition, rien en lecture.
  Widget _buildChoice() {
    final ZoneChoice? choice =
        widget.canEditLayout ? widget.zone.choices.firstOrNull : widget.zone.selectedChoice;
    if (choice == null && !widget.decorated) return const SizedBox.shrink();

    final String? image = choice?.imagePath;
    final String? label = choice == null ? '—' : choice.label;
    final TextStyle style = TextStyle(
      fontSize: widget.zone.textSize,
      color: Color(widget.zone.textColor),
    );

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // L'image prend toute la place laissée par le texte
          if (image != null)
            Expanded(
              child: Image.file(File(image), fit: BoxFit.contain, errorBuilder: imageNotFoundBuilder),
            ),
          // Le texte, à la taille choisie. Trop long : il passe à la ligne,
          // puis rétrécit pour ne jamais dépasser du cadre (la moitié du
          // cadre au plus s'il y a une image)
          if (label != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: image == null ? constraints.maxHeight : constraints.maxHeight / 2,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: Text(label, textAlign: TextAlign.center, style: style),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Les 8 poignées : 4 coins + 4 milieux de bords.
  List<Widget> _buildHandles() {
    const List<(int, int)> positions = [
      (-1, -1), (0, -1), (1, -1),
      (-1, 0),           (1, 0),
      (-1, 1),  (0, 1),  (1, 1),
    ];
    return [
      for (final (ax, ay) in positions)
        Positioned.fill(
          child: Align(
            alignment: Alignment(ax.toDouble(), ay.toDouble()),
            child: GestureDetector(
              onPanUpdate: (details) => _resize(ax, ay, details.delta),
              onPanEnd: (_) => _commit(),
              child: MouseRegion(
                cursor: _cursorFor(ax, ay),
                // Petit carré blanc bordé
                child: Container(
                  width: 2 * _handleHalf,
                  height: 2 * _handleHalf,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: widget.uiScale,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  /// Curseur de redimensionnement selon la poignée.
  MouseCursor _cursorFor(int ax, int ay) {
    if (ax == 0) return SystemMouseCursors.resizeUpDown;
    if (ay == 0) return SystemMouseCursors.resizeLeftRight;
    return ax == ay
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.resizeUpRightDownLeft;
  }
}
