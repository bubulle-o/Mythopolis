import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ClipOp;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/tag_pill.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/timeline_layout.dart';
import 'package:mythopolis/utils/timeline_order.dart';
import 'package:mythopolis/utils/timeline_ticks.dart';


//////////////////////////////////////////////////////
//                 MESURES DU DESSIN                //
//////////////////////////////////////////////////////

// ── La flèche ──

/// Son épaisseur sans scène qui dure, et ce qui dépasse de chaque côté de la
/// pointe.
const double _emptyArrowHeight = 64;
const double _headOverhang = 30;

// ── Dehors : les scènes ponctuelles ──

/// Du bord de la flèche au milieu du premier anneau, puis d'un anneau au
/// suivant.
const double _firstRow = 100;
const double _rowHeight = 130;

/// Hauteur de la place d'un texte, à côté de son anneau.
const double _textHeight = 110;

/// Largeur la plus grande d'un texte.
const double _maxTextWidth = 200;

// ── Dedans : les scènes qui durent ──

/// Hauteur d'une ligne : au-dessus du trait, les dates et le nom ; en
/// dessous, le résumé (40 px), puis la place des graduations.
const double _aboveLine = 94;
const double _summaryHeight = 40;
const double _belowLine = _summaryHeight + 24;
const double _laneHeight = _aboveLine + _belowLine;

/// Largeur la plus grande d'un texte (il y a deux dates).
const double _maxPeriodTextWidth = 260;

// ── Graduations ──

/// Hauteur des petits traits, sur les deux bords.
const double _tickHeight = 6;

/// La place des dates, juste au-dessus du bord du bas : sa hauteur, et
/// l'espace le plus petit entre deux dates.
const double _tickLabelHeight = 14;
const double _tickLabelGap = 10;

// ── Partout ──

/// L'espace dans une étiquette, à gauche et à droite.
const double _labelPadding = 6;

/// Point sur la flèche (son cercle, son rond intérieur), son arc, et petit
/// rond collé à l'anneau.
const double _dotRadius = 12;
const double _dotInnerRadius = 7;
const double _arcGap = 6;
const double _smallRadius = 5;

/// Épaisseur du grand anneau, et des autres traits.
const double _ringWidth = 8;

/// Épaisseur du cercle autour de l'anneau de la scène ouverte.
const double _highlightWidth = 4;
const double _lineWidth = 2.5;


/// Sur fond blanc (export), une frise blanche (la couleur d'une frise neuve) ou
/// presque ne se verrait pas : elle devient gris foncé.
int timelineColorOnWhite(int color) =>
    IconTextures.of(color) == null && Color(color).computeLuminance() > 0.8 ? 0xFF616161 : color;


//////////////////////////////////////////////////////
//                  DESSIN D'UNE FRISE              //
//////////////////////////////////////////////////////

/// La grande flèche, avec ses scènes ponctuelles à l'extérieur et ses scènes
/// qui durent à l'intérieur : celles d'une frise, ou de plusieurs (chaque
/// scène a la couleur de la sienne). On se déplace en faisant glisser le
/// dessin ; la molette, ou les boutons + et −, écartent ou rapprochent les
/// scènes.
class TimelineDrawing extends StatefulWidget {
  final TimelineOrder order;

  /// Le calendrier des graduations (null : aucune). En espacement régulier,
  /// il n'y en a pas : les distances ne veulent rien dire.
  final CalendarMath? calendarMath;

  /// Espacement régulier (sinon : temps réel).
  final bool isRegular;

  /// Un clic sur une scène.
  final ValueChanged<Scene> onOpen;

  /// La scène déjà ouverte (onglet « Frise » de sa page) : la vue commence
  /// sur elle, son anneau est entouré, et un clic sur elle ne fait rien.
  /// null : aucune.
  final String? currentId;

  /// Pour l'export en image (voir print_export.dart) : toute la frise d'un
  /// coup, à sa vraie taille, sans défilement ni boutons, et les scènes assez
  /// écartées pour qu'aucune ne soit réunie en « +3 ».
  final bool isWhole;

  const TimelineDrawing({
    super.key,
    required this.order,
    required this.calendarMath,
    required this.isRegular,
    required this.onOpen,
    this.currentId,
  }) : isWhole = false;

  const TimelineDrawing.whole({
    super.key,
    required this.order,
    required this.calendarMath,
    required this.isRegular,
    required this.onOpen,
  })  : currentId = null,
        isWhole = true;

  @override
  State<TimelineDrawing> createState() => _TimelineDrawingState();
}

class _TimelineDrawingState extends State<TimelineDrawing> {
  /// Où l'on en est dans le dessin.
  final TransformationController _view = TransformationController();

  /// La vue de départ est-elle réglée ?
  bool _isViewSet = false;

  // Deux réglages à part :
  // - _zoom écarte les scènes (molette seule, boutons + et −) : les
  //   graduations changent, pas la taille des anneaux ni des textes ;
  // - _size agrandit tout, comme une image (Ctrl + molette).

  /// 1 = normal (voir TimelineLayout).
  double _zoom = 1;

  /// 1 = normal (100 %) : toute la hauteur se voit (voir _scaleFor).
  double _size = 1;
  static const double _minSize = 0.5;
  static const double _maxSize = 4;

  /// L'échelle du dernier dessin montré : 1 = grandeur nature.
  double _scale = 1;

  /// Le dernier dessin montré, et le milieu de sa flèche : pour ne pas perdre
  /// l'endroit qu'on regarde en zoomant.
  late TimelineLayout _layout;
  double _arrowMiddle = 0;

  /// Le zoom ou la taille vient de changer : l'endroit de l'écran qui ne doit
  /// pas bouger. null = rien à faire. Sans [y] : c'est la flèche qui reste à
  /// la même hauteur.
  ({double x, double? y})? _fixedPoint;

  /// Un cran de zoom, ou de taille.
  static const double _zoomStep = 1.25;

  @override
  void didUpdateWidget(TimelineDrawing old) {
    super.didUpdateWidget(old);
    // L'autre espacement : on revient au début, sans zoom
    if (old.isRegular != widget.isRegular) {
      _isViewSet = false;
      _zoom = 1;
      _size = 1;
    }
  }

  double get _maxZoom => TimelineLayout.maxZoom(isRegular: widget.isRegular);

  /// La taille est-elle à 100 % ? (À un rien près : agrandir puis réduire ne
  /// retombe pas toujours exactement sur 1)
  bool get _isNormalSize => (_size - 1).abs() < 0.001;

  /// Écarte les scènes de [factor], autour du point de l'écran [x].
  void _zoomBy(double factor, double x) {
    final double zoom = (_zoom * factor).clamp(TimelineLayout.minZoom, _maxZoom);
    if (zoom == _zoom) return; // déjà au plus loin
    setState(() {
      _zoom = zoom;
      // (Deux crans avant que l'écran soit redessiné : le premier point)
      _fixedPoint ??= (x: x, y: null);
    });
  }

  /// Change la taille du dessin, autour du point de l'écran [point].
  void _setSize(double value, Offset point) {
    final double size = value.clamp(_minSize, _maxSize);
    if (size == _size) return; // déjà au plus loin
    setState(() {
      _size = size;
      _fixedPoint ??= (x: point.dx, y: point.dy);
    });
  }

  /// L'échelle du dessin, haut de [height], dans un écran haut de [screen]. À
  /// 100 %, un dessin trop haut est réduit pour tenir en entier ; les autres
  /// sont en grandeur nature.
  double _scaleFor(double height, double screen) => math.min(1, screen / height) * _size;

  /// Montre le dessin, de taille [drawing] à l'écran, à partir de ([x], [y]),
  /// sans sortir du dessin.
  void _showAt(double x, double y, Size screen, Size drawing) {
    // (min : un arrondi peut rendre le dessin plus petit que l'écran, d'un rien)
    final double minX = math.min(0, screen.width - drawing.width);
    final double minY = math.min(0, screen.height - drawing.height);
    // (Les trois axes : InteractiveViewer lit la taille sur le plus grand)
    _view.value = Matrix4.diagonal3Values(_scale, _scale, _scale)
      ..setTranslationRaw(x.clamp(minX, 0.0), y.clamp(minY, 0.0), 0);
  }

  /// La molette : Maj → défilement horizontal ; Ctrl → agrandit ou réduit le
  /// dessin ; seule → écarte ou rapproche les scènes. Autour de la souris.
  /// [screen] : la place à l'écran ; [drawing] : la taille du dessin.
  void _onWheel(PointerScrollEvent event, Size screen, Size drawing) {
    final Offset scroll = event.scrollDelta;
    if (HardwareKeyboard.instance.isShiftPressed) {
      // Certaines souris envoient déjà dx avec Maj, d'autres seulement dy
      final double move = scroll.dx != 0 ? scroll.dx : scroll.dy;
      final before = _view.value.getTranslation();
      _showAt(before.x - move, before.y, screen, drawing);
      return;
    }
    if (scroll.dy == 0) return;
    final double factor = scroll.dy < 0 ? _zoomStep : 1 / _zoomStep;
    if (HardwareKeyboard.instance.isControlPressed) {
      _setSize(_size * factor, event.localPosition);
    } else {
      _zoomBy(factor, event.localPosition.dx);
    }
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                      TEXTES                      //
  //////////////////////////////////////////////////////

  /// Le fond de la date : la couleur de la frise ; celui du nom : la couleur
  /// de la scène, sinon celle de la frise.
  int _dateColor(TimelineScene s) => _shownColor(s.colors.first);
  int _nameColor(TimelineScene s) => _shownColor(s.scene.color ?? s.colors.first);

  /// Export : une couleur qui se voit sur le fond blanc.
  int _shownColor(int color) => widget.isWhole ? timelineColorOnWhite(color) : color;

  TextStyle _dateStyle(BuildContext context, TimelineScene s) => DefaultTextStyle.of(context)
      .style
      .copyWith(fontSize: 13, color: TagPill.textColorOn(_dateColor(s)));

  TextStyle _nameStyle(BuildContext context, TimelineScene s) =>
      DefaultTextStyle.of(context).style.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: TagPill.textColorOn(_nameColor(s)),
          );

  TextStyle _summaryStyle(BuildContext context) =>
      DefaultTextStyle.of(context).style.copyWith(fontSize: 12);

  /// La date à écrire à côté de la scène numéro [index] de la pile [scenes].
  /// Même date pour toute la pile : une seule fois, tout au bout.
  String? _dateOf(List<TimelineScene> scenes, int index) {
    final Set<String> dates = {for (final s in scenes) ?s.label};
    if (dates.length > 1) return scenes[index].label;
    return index == scenes.length - 1 ? dates.firstOrNull : null;
  }

  /// Les dates d'une scène qui dure. Trop longues pour une ligne : la fin
  /// passe à la ligne, après la flèche.
  String? _datesOf(TimelineScene scene) {
    final String? label = scene.label;
    return label == null || label.length <= 34 ? label : label.replaceFirst(' → ', ' →\n');
  }

  /// La largeur du plus large texte de [s], écrite avec [date].
  double _textWidthOf(BuildContext context, TimelineScene s, String? date) {
    double widthOf(String? text, TextStyle style, double padding) {
      if (text == null) return 0;
      final TextPainter painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final double width = painter.width.ceil() + 1 + 2 * padding;
      painter.dispose();
      return width;
    }

    return [
      widthOf(date, _dateStyle(context, s), _labelPadding),
      widthOf(s.scene.name, _nameStyle(context, s), _labelPadding),
      widthOf(s.scene.summary, _summaryStyle(context), 0),
    ].reduce(math.max);
  }


  //////////////////////////////////////////////////////
  //                     LE DESSIN                    //
  //////////////////////////////////////////////////////

  /// La place de chaque scène, avec le zoom [zoom].
  TimelineLayout _layoutAt(BuildContext context, double zoom) => TimelineLayout.of(
        widget.order,
        stackWidthOf: (scenes) => math.min(_maxTextWidth, [
          for (int i = 0; i < scenes.length; i++)
            _textWidthOf(context, scenes[i], _dateOf(scenes, i)),
        ].reduce(math.max)),
        periodWidthOf: (scene) =>
            math.min(_maxPeriodTextWidth, _textWidthOf(context, scene, _datesOf(scene))),
        isRegular: widget.isRegular,
        zoom: zoom,
      );

  /// Export : le plus petit zoom où aucune scène n'est réunie avec une autre
  /// (ou le plus grand zoom, si ça ne suffit pas).
  TimelineLayout _layoutWithoutGroups(BuildContext context) {
    double zoom = 1;
    TimelineLayout layout = _layoutAt(context, zoom);
    while (zoom < _maxZoom && layout.stops.any((placed) => placed.isGroup)) {
      zoom = math.min(zoom * _zoomStep, _maxZoom);
      layout = _layoutAt(context, zoom);
    }
    return layout;
  }

  @override
  Widget build(BuildContext context) {
    // La place des textes est mesurée ici : leur taille ne suit pas celle
    // choisie dans Windows, sinon ils se chevaucheraient
    return MediaQuery.withNoTextScaling(
      child: LayoutBuilder(builder: (context, constraints) {
        final TimelineLayout layout =
            widget.isWhole ? _layoutWithoutGroups(context) : _layoutAt(context, _zoom);

        // ── Taille du dessin (au moins tout l'écran) ──
        double sideHeight(int rows) => rows == 0
            ? _headOverhang + 20
            : _firstRow + (rows - 1) * _rowHeight + _textHeight / 2 + 20;
        final double arrowHeight =
            math.max(_emptyArrowHeight, (layout.topLanes + layout.bottomLanes) * _laneHeight);
        // Flèche épaisse : une pointe plus longue
        final double headLength = math.max(70, arrowHeight * 0.45);
        final double above = sideHeight(layout.topRows);
        final double natural = above + arrowHeight + sideHeight(layout.bottomRows);
        // Export : le dessin entier, et rien d'autre
        if (widget.isWhole) {
          final Size size = Size(layout.width + headLength, natural);
          final Rect arrow = Rect.fromLTWH(0, above, layout.width, arrowHeight);
          return _buildDrawing(context, layout, _Places(arrow), null, size);
        }

        // Réduit s'il est trop haut : l'écran en montre alors d'autant plus
        final Size screen = constraints.biggest;
        final double scale = _scaleFor(natural, screen.height);
        final double height = math.max(natural, screen.height / scale);
        final double width = math.max(layout.width + headLength, screen.width / scale);
        final Size shown = Size(width, height) * scale; // sa taille à l'écran
        // Le dessin est centré s'il reste de la place
        final double top = (height - natural) / 2 + above;
        final Rect arrow = Rect.fromLTWH(0, top, width - headLength, arrowHeight);
        final _Places places = _Places(arrow);
        final _Highlight? highlight = _findCurrent(layout, places);

        final double oldScale = _scale;
        _scale = scale;
        if (!_isViewSet) {
          _isViewSet = true;
          // On commence avec la scène ouverte au milieu ; sinon au début, avec
          // la flèche au milieu (si le dessin est trop haut)
          final Offset middle = highlight?.center ?? Offset(0, arrow.center.dy);
          _showAt(screen.width / 2 - middle.dx * scale, screen.height / 2 - middle.dy * scale,
              screen, shown);
        } else {
          // Le dessin a pu changer : la flèche reste à la même hauteur et, si
          // c'est le zoom, le même moment reste sous la souris (sans sortir
          // du dessin). Diviser par l'échelle : de l'écran au dessin ;
          // multiplier : l'inverse.
          final before = _view.value.getTranslation();
          final fixed = _fixedPoint;
          final double x = fixed == null
              ? before.x / oldScale * scale
              : fixed.x - _layout.moveTo(layout, (fixed.x - before.x) / oldScale) * scale;
          // La hauteur qui ne bouge pas, et sa distance à la flèche
          final double fixedY = fixed?.y ?? before.y + _arrowMiddle * oldScale;
          final double fromArrow = (fixedY - before.y) / oldScale - _arrowMiddle;
          final double y = fixedY - (arrow.center.dy + fromArrow) * scale;
          _showAt(x, y, screen, shown);
        }
        _fixedPoint = null;
        _layout = layout;
        _arrowMiddle = arrow.center.dy;

        final Widget drawing = InteractiveViewer(
          transformationController: _view,
          constrained: false, // le dessin peut dépasser de l'écran
          scaleEnabled: false, // la molette est à nous : voir _onWheel
          child: _buildDrawing(context, layout, places, highlight, Size(width, height)),
        );

        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    _onWheel(event, screen, shown);
                  }
                },
                child: drawing,
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: _buildZoomButtons(screen.center(Offset.zero)),
            ),
          ],
        );
      }),
    );
  }

  /// Le dessin lui-même, de taille [size] : la flèche, puis les scènes.
  Widget _buildDrawing(BuildContext context, TimelineLayout layout, _Places places,
      _Highlight? highlight, Size size) {
    final CalendarMath? calendarMath = widget.isRegular ? null : widget.calendarMath;
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: [
          Positioned.fill(
            // (À part : pas redessiné quand on fait glisser)
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _TimelinePainter(
                  layout: layout,
                  places: places,
                  highlight: highlight,
                  shownColor: _shownColor,
                  ticks:calendarMath == null
                      ? const []
                      : TimelineTicks(widget.order, layout, calendarMath).compute(),
                  tickStyle: DefaultTextStyle.of(context)
                      .style
                      .copyWith(fontSize: 10, height: 1.2, color: Colors.white70),
                ),
              ),
            ),
          ),
          for (final PlacedPeriod period in layout.periods)
            ..._buildPeriod(context, period, places.ringOfPeriod(period)),
          for (final PlacedStop placed in layout.stops)
            if (placed.isGroup)
              _buildGroup(placed.scenes, places.ringOf(placed, 0))
            else
              for (int i = 0; i < placed.scenes.length; i++)
                ..._buildScene(
                  context,
                  placed.scenes[i],
                  _dateOf(placed.scenes, i),
                  places.ringOf(placed, i),
                  placed.textWidth,
                ),
        ],
      ),
    );
  }

  /// L'anneau de la scène ouverte, ou celui du « +3 » où elle est (null : elle
  /// n'est pas dessinée).
  _Highlight? _findCurrent(TimelineLayout layout, _Places places) {
    if (widget.currentId == null) return null;
    for (final PlacedPeriod period in layout.periods) {
      if (period.scene.scene.id == widget.currentId) {
        return (
          center: places.ringOfPeriod(period),
          dots: [
            for (final double x in [period.from, period.to]) Offset(x, places.edge(period.isTop)),
          ],
          colors: period.scene.colors,
        );
      }
    }
    for (final PlacedStop placed in layout.stops) {
      final int index = placed.scenes.indexWhere((s) => s.scene.id == widget.currentId);
      if (index < 0) continue;
      return (
        center: places.ringOf(placed, placed.isGroup ? 0 : index),
        dots: [Offset(placed.x, places.edge(placed.isTop))],
        colors: placed.isGroup
            ? [for (final s in placed.scenes) ...s.colors]
            : placed.scenes[index].colors,
      );
    }
    return null;
  }

  /// Les boutons + et − (écarter, rapprocher), et celui qui remet la taille à
  /// 100 %. Autour du milieu de l'écran, [middle].
  Widget _buildZoomButtons(Offset middle) => Material(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          children: [
            IconButton(
              tooltip: 'Écarter les scènes',
              icon: const Icon(Icons.add),
              onPressed: _zoom >= _maxZoom ? null : () => _zoomBy(_zoomStep, middle.dx),
            ),
            IconButton(
              tooltip: 'Rapprocher les scènes',
              icon: const Icon(Icons.remove),
              onPressed: _zoom <= TimelineLayout.minZoom
                  ? null
                  : () => _zoomBy(1 / _zoomStep, middle.dx),
            ),
            IconButton(
              tooltip: 'Taille normale (100 %)',
              icon: const Icon(Icons.fit_screen),
              onPressed: _isNormalSize ? null : () => _setSize(1, middle),
            ),
          ],
        ),
      );


  //////////////////////////////////////////////////////
  //              SCÈNES TROP SERRÉES : « +3 »        //
  //////////////////////////////////////////////////////

  /// L'intérieur de l'anneau de plusieurs scènes réunies : « +3 » sur le
  /// marbre noir. Un clic ouvre leur liste.
  Widget _buildGroup(List<TimelineScene> scenes, Offset center) => Positioned.fromRect(
        rect: Rect.fromCircle(center: center, radius: TimelineLayout.ringRadius - _ringWidth),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _showGroup(scenes),
            child: ClipOval(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildMarble(),
                  Center(
                    child: Text(
                      '+${scenes.length}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  /// La liste des scènes réunies, dans l'ordre du temps ; un clic en ouvre
  /// une.
  Future<void> _showGroup(List<TimelineScene> scenes) async {
    final Scene? chosen = await showDialog<Scene>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text('${scenes.length} scènes'),
        content: SizedBox(
          width: 340,
          child: ListView(
            shrinkWrap: true, // seulement la hauteur utile
            children: [
              for (final TimelineScene s in scenes)
                ListTile(
                  leading: objectIconOf(s.scene),
                  title: Text(s.scene.name),
                  subtitle: s.label == null ? null : Text(s.label!),
                  // La scène déjà ouverte : en doré, sans clic
                  selected: s.scene.id == widget.currentId,
                  selectedColor: Colors.amber,
                  onTap: s.scene.id == widget.currentId
                      ? null
                      : () => Navigator.pop(dialogContext, s.scene),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) widget.onOpen(chosen);
  }


  //////////////////////////////////////////////////////
  //                     UNE SCÈNE                    //
  //////////////////////////////////////////////////////

  /// Une scène ponctuelle : son rond et, à droite, son nom, sa date et son
  /// résumé.
  List<Widget> _buildScene(
      BuildContext context, TimelineScene s, String? date, Offset center, double textWidth) {
    final Scene scene = s.scene;
    return [
      _buildDisc(scene, center),
      Positioned(
        left: center.dx + TimelineLayout.ringRadius + TimelineLayout.textGap,
        top: center.dy - _textHeight / 2,
        width: textWidth,
        height: _textHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: _buildLink(
            scene,
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                ..._buildLabels(context, s, date),
                if (scene.summary case final String summary) _buildSummary(context, summary),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  /// Une scène qui dure : son rond sur le trait et, à droite, son nom et
  /// ses dates au-dessus du trait, son résumé en dessous.
  List<Widget> _buildPeriod(BuildContext context, PlacedPeriod period, Offset center) {
    final Scene scene = period.scene.scene;
    final double left = center.dx + TimelineLayout.ringRadius + TimelineLayout.textGap;
    return [
      _buildDisc(scene, center),
      Positioned(
        left: left,
        top: center.dy - _aboveLine,
        width: period.textWidth,
        height: _aboveLine - 7, // juste au-dessus du trait
        child: Align(
          alignment: Alignment.bottomLeft,
          child: _buildLink(
            scene,
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: _buildLabels(context, period.scene, _datesOf(period.scene)),
            ),
          ),
        ),
      ),
      if (scene.summary case final String summary)
        Positioned(
          left: left,
          top: center.dy + 5, // juste en dessous
          width: period.textWidth,
          child: _buildLink(scene, _buildSummary(context, summary)),
        ),
    ];
  }

  /// L'intérieur de l'anneau : l'image de la scène, sinon du marbre noir,
  /// avec son icône si elle en a une.
  Widget _buildDisc(Scene scene, Offset center) {
    final String? image = scene.timelineImagePath;
    const double radius = TimelineLayout.ringRadius - _ringWidth;
    return Positioned.fromRect(
      rect: Rect.fromCircle(center: center, radius: radius),
      child: _buildLink(
        scene,
        ClipOval(
          child: image == null
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildMarble(),
                    if (scene.icon case final String icon) _buildIcon(icon),
                  ],
                )
              : Image.file(
                  File(image),
                  fit: BoxFit.cover,
                  // Décodée à la taille du rond : nette (voir _Layer dans
                  // object_icons.dart). Dessin agrandi : 2, 3 ou 4 fois plus
                  // grande, l'ancienne restant affichée en attendant
                  cacheWidth: (radius *
                          2 *
                          MediaQuery.devicePixelRatioOf(context) *
                          math.max(1, _scale.ceil()))
                      .ceil(),
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.high,
                  errorBuilder: imageNotFoundBuilder,
                ),
        ),
      ),
    );
  }

  /// Taille de l'icône d'une scène dans son anneau.
  static const double _iconSize = 32;

  /// L'icône d'une scène, en blanc. (Dessin agrandi : dessinée 2, 3 ou 4 fois
  /// plus grande, puis réduite à sa taille : elle reste nette.)
  Widget _buildIcon(String design) => Center(
        child: SizedBox.square(
          dimension: _iconSize,
          child: FittedBox(
            child: EventIcon(
              design: design,
              color: Colors.white.toARGB32(),
              size: _iconSize * math.max(1, _scale.ceil()),
            ),
          ),
        ),
      );

  /// Le marbre noir, décodé petit : un rond ne fait que 52 px.
  Widget _buildMarble() => Image(
        image: ResizeImage(AssetImage(IconTextures.darkMarble.asset), width: 256),
        fit: BoxFit.cover,
      );

  /// Les étiquettes de [s] : son nom, puis sa date.
  List<Widget> _buildLabels(BuildContext context, TimelineScene s, String? date) => [
        _buildLabel(s.scene.name, _nameColor(s), _nameStyle(context, s)),
        if (date != null) _buildLabel(date, _dateColor(s), _dateStyle(context, s), maxLines: 2),
      ];

  Widget _buildSummary(BuildContext context, String summary) => Text(
        summary,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: _summaryStyle(context),
      );

  /// [child], qui ouvre [scene] au clic (sauf si elle est déjà ouverte).
  Widget _buildLink(Scene scene, Widget child) => scene.id == widget.currentId
      ? child
      : MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(onTap: () => widget.onOpen(scene), child: child),
        );

  /// Un texte sur un fond de la couleur (ou texture) [color].
  Widget _buildLabel(String text, int color, TextStyle style, {int maxLines = 1}) {
    final IconTexture? texture = IconTextures.of(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: _labelPadding, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        color: texture == null ? Color(color) : null,
        image: texture == null
            ? null
            : DecorationImage(
                image: ResizeImage(AssetImage(texture.asset), width: 512),
                fit: BoxFit.cover,
              ),
      ),
      child: Text(text, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style),
    );
  }
}


//////////////////////////////////////////////////////
//                 MILIEU DES ANNEAUX               //
//////////////////////////////////////////////////////

/// L'anneau à entourer (celui de la scène ouverte) : son milieu, ses points
/// sur la flèche (deux si elle dure) et ses couleurs.
typedef _Highlight = ({Offset center, List<Offset> dots, List<int> colors});

/// Où tombent les anneaux, d'après la place de la flèche.
class _Places {
  /// Le corps de la flèche, sans la pointe.
  final Rect arrow;

  const _Places(this.arrow);

  /// La hauteur du bord du haut ou du bas.
  double edge(bool isTop) => isTop ? arrow.top : arrow.bottom;

  /// L'anneau de la scène numéro [index] de la pile [placed].
  Offset ringOf(PlacedStop placed, int index) {
    final double distance = _firstRow + (placed.row - 1 + index) * _rowHeight;
    return Offset(placed.x, edge(placed.isTop) + (placed.isTop ? -distance : distance));
  }

  /// L'anneau d'une scène qui dure : sur son trait.
  Offset ringOfPeriod(PlacedPeriod period) {
    final double lanes = period.lane * _laneHeight;
    return Offset(period.ring,
        period.isTop ? arrow.top + lanes + _aboveLine : arrow.bottom - lanes - _belowLine);
  }
}


//////////////////////////////////////////////////////
//            FLÈCHE, POINTS, TIGES, ANNEAUX        //
//////////////////////////////////////////////////////

class _TimelinePainter extends CustomPainter {
  final TimelineLayout layout;
  final _Places places;
  final _Highlight? highlight;

  /// La couleur à peindre pour celle d'une frise (voir _shownColor).
  final int Function(int color) shownColor;

  /// Les graduations, des plus importantes aux plus petites, et leur texte.
  final List<TickLevel> ticks;
  final TextStyle tickStyle;

  const _TimelinePainter({
    required this.layout,
    required this.places,
    required this.highlight,
    required this.shownColor,
    required this.ticks,
    required this.tickStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _paintArrow(canvas, size);
    if (ticks.isNotEmpty) _paintTicks(canvas);

    // Le pinceau de chaque couleur de frise (ou de sa texture)
    final Map<int, Paint> brushes = {};
    Paint brushOf(int color) => brushes.putIfAbsent(color, () {
          final IconTexture? texture = IconTextures.of(color);
          final Paint brush = Paint()..color = Color(texture?.plain ?? shownColor(color));
          if (texture != null) {
            brush.shader = IconTextures.shaderFor(texture, Offset.zero & size);
          }
          return brush;
        });

    for (final PlacedPeriod period in layout.periods) {
      _paintPeriod(canvas, period, brushOf);
    }
    for (final PlacedStop placed in layout.stops) {
      _paintStop(canvas, placed, brushOf);
    }
    if (highlight case final _Highlight ring) _paintHighlight(canvas, ring);
  }

  /// La scène ouverte : un fin cercle doré autour de son anneau, et le rond
  /// intérieur de ses points sur la flèche en doré (leur cercle garde la
  /// couleur de la frise). Un anneau déjà tout doré : en marbre blanc, sinon
  /// on ne le verrait pas.
  void _paintHighlight(Canvas canvas, _Highlight ring) {
    final IconTexture texture =
        ring.colors.every(_isGolden) ? IconTextures.lightMarble : IconTextures.gold;
    for (final Offset dot in ring.dots) {
      // (Un rien plus grand : la couleur d'en dessous ne dépasse pas)
      final Rect area = Rect.fromCircle(center: dot, radius: _dotInnerRadius + 0.5);
      canvas.drawOval(
        area,
        Paint()
          ..color = Color(texture.plain)
          ..shader = IconTextures.shaderFor(texture, area),
      );
    }
    final Rect circle = Rect.fromCircle(
        center: ring.center, radius: TimelineLayout.ringRadius + _highlightWidth / 2);
    canvas.drawOval(
      circle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _highlightWidth
        ..color = Color(texture.plain)
        ..shader = IconTextures.shaderFor(texture, circle.inflate(_highlightWidth)),
    );
  }

  /// La texture dorée, ou une couleur qui lui ressemble (jaune orangé vif).
  static bool _isGolden(int color) {
    if (IconTextures.of(color) case final IconTexture texture) {
      return texture == IconTextures.gold;
    }
    final HSVColor hsv = HSVColor.fromColor(Color(color));
    return hsv.hue >= 35 && hsv.hue <= 58 && hsv.saturation > 0.5 && hsv.value > 0.6;
  }


  //////////////////////////////////////////////////////
  //                    GRADUATIONS                   //
  //////////////////////////////////////////////////////

  /// Les petits traits sur les deux bords de la flèche et, au-dessus du bord
  /// du bas, les dates. Rien n'est dessiné sur une scène, ni sur une date déjà
  /// écrite.
  void _paintTicks(Canvas canvas) {
    final Rect(:left, :right, :top, :bottom) = places.arrow;
    final double labelBottom = bottom - _tickHeight - 3;
    final List<Rect> obstacles = _obstacles();

    // La flèche est découpée en cases de 4 px de large. Les cases prises,
    // dans trois bandes : les traits du haut, ceux du bas, et les dates.
    Iterable<int> cells(double from, double to) sync* {
      for (int cell = (from / 4).floor(); cell <= (to / 4).floor(); cell++) {
        yield cell;
      }
    }

    Set<int> takenIn(double from, double to) => {
          for (final Rect rect in obstacles)
            if (rect.top < to && rect.bottom > from) ...cells(rect.left, rect.right),
        };
    final Set<int> takenTop = takenIn(top, top + _tickHeight);
    final Set<int> takenBottom = takenIn(bottom - _tickHeight, bottom);
    final Set<int> takenLabels = takenIn(labelBottom - _tickLabelHeight, labelBottom);

    void drawTick(double x, Paint line) {
      final int cell = (x / 4).floor();
      if (!takenTop.contains(cell)) {
        canvas.drawLine(Offset(x, top), Offset(x, top + _tickHeight), line);
      }
      if (!takenBottom.contains(cell)) {
        canvas.drawLine(Offset(x, bottom - _tickHeight), Offset(x, bottom), line);
      }
    }

    // Un trait avec sa date est plus épais que les autres
    final Paint thin = Paint()
      ..strokeWidth = 1
      ..color = Colors.white54;
    final Paint thick = Paint()
      ..strokeWidth = 2.5
      ..color = Colors.white;
    for (final TickLevel level in ticks) {
      for (final tick in level.ticks) {
        drawTick(tick.x, thin);
      }

      // Les dates : toutes celles de même sorte, ou aucune si la plus large
      // toucherait la suivante
      final List<TextPainter> texts = [
        for (final tick in level.ticks)
          TextPainter(
            text: TextSpan(text: tick.label, style: tickStyle),
            textDirection: TextDirection.ltr,
          )..layout(),
      ];
      final bool fits = texts.every((text) => text.width + _tickLabelGap <= level.spacing);
      for (int i = 0; i < texts.length; i++) {
        final double from = level.ticks[i].x - texts[i].width / 2;
        final double to = from + texts[i].width;
        if (fits && from > left && to < right && !cells(from, to).any(takenLabels.contains)) {
          texts[i].paint(canvas, Offset(from, labelBottom - texts[i].height));
          drawTick(level.ticks[i].x, thick);
          takenLabels.addAll(cells(from - _tickLabelGap, to + _tickLabelGap));
        }
        texts[i].dispose();
      }
    }
  }

  /// La place des scènes, là où elles touchent la flèche : leurs points, et
  /// pour celles qui durent leur crochet, leur anneau et leur texte.
  List<Rect> _obstacles() {
    const double ring = TimelineLayout.ringRadius;
    Rect dotAt(double x, bool isTop) => Rect.fromCircle(
        center: Offset(x, places.edge(isTop)), radius: _dotRadius + _arcGap + _lineWidth);
    return [
      for (final PlacedStop placed in layout.stops) dotAt(placed.x, placed.isTop),
      for (final PlacedPeriod period in layout.periods)
        if (places.ringOfPeriod(period) case final Offset center) ...[
          for (final double x in [period.from, period.to]) ...[
            dotAt(x, period.isTop),
            Rect.fromPoints(
                Offset(x - 3, places.edge(period.isTop)), Offset(x + 3, center.dy)),
          ],
          Rect.fromCircle(center: center, radius: ring + 3),
          Rect.fromLTRB(
            center.dx + ring,
            center.dy - _aboveLine + 7,
            center.dx + ring + TimelineLayout.textGap + period.textWidth,
            // Sans résumé, rien sous le trait
            center.dy + (period.scene.scene.summary == null ? 3 : _summaryHeight),
          ),
        ],
    ];
  }


  //////////////////////////////////////////////////////
  //                FLÈCHE ET SCÈNES                  //
  //////////////////////////////////////////////////////

  /// La grande flèche : un contour gris, un peu clair à l'intérieur.
  void _paintArrow(Canvas canvas, Size size) {
    final Rect(:top, :bottom, right: neck) = places.arrow; // neck : début de la pointe
    final Path shape = Path()
      ..moveTo(0, top)
      ..lineTo(neck, top)
      ..lineTo(neck, top - _headOverhang)
      ..lineTo(size.width - 4, places.arrow.center.dy)
      ..lineTo(neck, bottom + _headOverhang)
      ..lineTo(neck, bottom)
      ..lineTo(0, bottom);
    canvas.drawPath(shape, Paint()..color = Colors.white.withValues(alpha: 0.07));

    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.grey;

    // Le contour, sauf là où il est en pointillés
    canvas.save();
    for (final part in layout.dotted) {
      canvas.clipRect(Rect.fromLTRB(part.from, top - 3, part.to, bottom + 3),
          clipOp: ClipOp.difference);
    }
    canvas.drawPath(shape, line);
    canvas.restore();
    for (final part in layout.dotted) {
      for (double x = part.from + 6; x < part.to - 6; x += 16) {
        final double end = math.min(x + 8, part.to);
        canvas.drawLine(Offset(x, top), Offset(end, top), line);
        canvas.drawLine(Offset(x, bottom), Offset(end, bottom), line);
      }
    }
  }

  /// Un moment, dehors : le point sur le bord de la flèche, puis pour chaque
  /// scène de la pile un arc, une tige, un petit rond et le grand anneau, de
  /// la couleur de sa frise.
  void _paintStop(Canvas canvas, PlacedStop placed, Paint Function(int color) brushOf) {
    final double way = placed.isTop ? -1 : 1; // la tige monte, ou descend
    Offset from = Offset(placed.x, places.edge(placed.isTop));
    double fromRadius = _dotRadius;
    _paintDot(canvas, from, brushOf(placed.scenes.first.colors.first));
    // Les couleurs de chaque anneau. (Des scènes réunies : un seul anneau, aux
    // couleurs de toutes leurs frises)
    final List<List<int>> rings = placed.isGroup
        ? [{for (final s in placed.scenes) ...s.colors}.toList()]
        : [for (final s in placed.scenes) s.colors];
    for (int i = 0; i < rings.length; i++) {
      final Offset ring = places.ringOf(placed, i);
      final Paint brush = brushOf(rings[i].first);
      _paintArc(canvas, from, fromRadius, way, brush);
      // La tige, jusqu'au petit rond collé à l'anneau
      final Offset small = ring.translate(0, -way * (TimelineLayout.ringRadius + _smallRadius));
      canvas.drawLine(from.translate(0, way * (fromRadius + _arcGap)),
          small.translate(0, -way * _smallRadius), _stroke(brush));
      canvas.drawCircle(small, _smallRadius, _stroke(brush));
      _paintRing(canvas, ring, rings[i].map(brushOf).toList());
      from = ring;
      fromRadius = TimelineLayout.ringRadius;
    }
  }

  /// Une scène qui dure, dedans : ses deux points sur le bord, reliés par un
  /// crochet, avec le grand anneau sur le trait.
  void _paintPeriod(Canvas canvas, PlacedPeriod period, Paint Function(int color) brushOf) {
    final Paint brush = brushOf(period.scene.colors.first);
    final double way = period.isTop ? 1 : -1; // vers l'intérieur
    final Offset ring = places.ringOfPeriod(period);
    // Les deux moitiés du crochet : du début à l'anneau, de l'anneau à la fin
    for (final (double x, double side) in [(period.from, -1.0), (period.to, 1.0)]) {
      final Offset dot = Offset(x, places.edge(period.isTop));
      final Offset small = ring.translate(side * (TimelineLayout.ringRadius + _smallRadius), 0);
      canvas.drawPath(
        Path()
          ..moveTo(x, dot.dy + way * (_dotRadius + _arcGap))
          ..lineTo(x, ring.dy)
          ..lineTo(small.dx + side * _smallRadius, ring.dy),
        _stroke(brush),
      );
      canvas.drawCircle(small, _smallRadius, _stroke(brush));
      _paintDot(canvas, dot, brush);
      _paintArc(canvas, dot, _dotRadius, way, brush);
    }
    _paintRing(canvas, ring, period.scene.colors.map(brushOf).toList());
  }

  /// Un trait de la couleur de la frise.
  Paint _stroke(Paint brush, [double width = _lineWidth]) => Paint.from(brush)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;

  /// Un point sur le bord de la flèche. (Un disque sombre dessous : le trait
  /// de la flèche ne passe pas dedans.)
  void _paintDot(Canvas canvas, Offset dot, Paint brush) {
    canvas.drawCircle(dot, _dotRadius, Paint()..color = const Color(0xFF292A35));
    canvas.drawCircle(dot, _dotRadius, _stroke(brush));
    canvas.drawCircle(dot, _dotInnerRadius, brush);
  }

  /// L'arc autour d'un rond (100° environ), vers le bas si [way] vaut 1,
  /// vers le haut s'il vaut -1.
  void _paintArc(Canvas canvas, Offset center, double radius, double way, Paint brush) =>
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius + _arcGap),
          way * math.pi / 2 - 0.9, 1.8, false, _stroke(brush));

  /// Le grand anneau, partagé en parts égales entre [brushes] (une scène sur
  /// plusieurs frises), en partant du haut.
  void _paintRing(Canvas canvas, Offset center, List<Paint> brushes) {
    final Rect circle =
        Rect.fromCircle(center: center, radius: TimelineLayout.ringRadius - _ringWidth / 2);
    final double part = 2 * math.pi / brushes.length;
    for (int i = 0; i < brushes.length; i++) {
      canvas.drawArc(
          circle, -math.pi / 2 + i * part, part, false, _stroke(brushes[i], _ringWidth));
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter old) => true; // redessiné seulement avec l'écran
}
