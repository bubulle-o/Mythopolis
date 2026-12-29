import 'dart:math' as math;

import 'package:mythopolis/utils/timeline_order.dart';

/// Une pile de scènes ponctuelles placée sur le dessin (toutes au même
/// moment) :
/// - [x] : le milieu de sa tige ;
/// - [isTop] : au-dessus de la flèche, ou en dessous ;
/// - [row] : la hauteur de sa première scène (1 = tige courte, 2 = longue).
///   Les autres scènes de la pile sont aux hauteurs suivantes ;
/// - [textWidth] : la largeur de son plus large texte ;
/// - [isGroup] : plusieurs moments trop serrés, réunis en un seul anneau
///   « +3 » (sans texte).
typedef PlacedStop = ({
  List<TimelineScene> scenes,
  double x,
  bool isTop,
  int row,
  double textWidth,
  bool isGroup,
});

/// Une scène qui dure, placée dans la flèche :
/// - [from], [to] : ses deux points, sur le bord ; [ring] : son anneau ;
/// - [isTop] : accrochée au bord du haut, ou du bas ;
/// - [lane] : sa ligne, en comptant depuis ce bord (0 = la plus proche).
typedef PlacedPeriod = ({
  TimelineScene scene,
  double from,
  double to,
  double ring,
  bool isTop,
  int lane,
  double textWidth,
});

/// Une place prise : de [left] à [right], d'un côté, à une hauteur.
typedef _Taken = ({bool isTop, int row, double left, double right});

/// Une pile à placer : les scènes d'un moment ([x] : sa place) qui vont du
/// même côté ([isTop] ; null : au choix).
typedef _Stack = ({List<TimelineScene> scenes, double x, bool? isTop, double textWidth});

/// Une pile posée (ou plusieurs, réunies), avec la place qu'elle prend.
typedef _Done = ({List<_Stack> stacks, PlacedStop placed, List<_Taken> taken});

//////////////////////////////////////////////////////
//           PLACER LES SCÈNES SUR LA FLÈCHE        //
//////////////////////////////////////////////////////

/// Calcule où va chaque scène d'une frise. Aucun dessin ici : seulement
/// des nombres, en pixels.
///
/// SCÈNES PONCTUELLES (dehors). En haut ; en bas si le texte toucherait celui
/// du voisin ; sinon une tige plus longue, en haut puis en bas ; sinon la
/// scène est réunie avec sa voisine en un anneau « +2 », « +3 »… On place de
/// DROITE à GAUCHE : une tige longue monte alors toujours à gauche des textes
/// déjà posés, sans les traverser.
///
/// ZOOM. Il écarte ou rapproche les moments, sans changer la taille des
/// anneaux ni des textes : en zoomant, un anneau « +3 » se sépare. (La
/// taille du dessin à l'écran est un autre réglage : voir
/// timeline_drawing.dart.)
///
/// SCÈNES QUI DURENT (dedans). Accrochées au bord du haut ; au bord du bas si
/// une autre y est déjà en même temps. À partir de trois, chacune a sa ligne,
/// les plus courtes près du bord. Son début ou sa fin au même instant qu'une
/// autre scène : les deux points sont alignés (sur le même bord, ils n'en font
/// qu'un).
///
/// PLUSIEURS FRISES ENSEMBLE. Mêmes règles, mais chaque scène reste du côté de
/// sa frise (TimelineScene.isTop) : elle ne change jamais de bord.
class TimelineLayout {
  final List<PlacedStop> stops;
  final List<PlacedPeriod> periods;

  /// La place de tous les moments, dans l'ordre (même réunis).
  final List<double> moments;

  /// Les morceaux de flèche en pointillés (longs moments sans scène).
  final List<({double from, double to})> dotted;

  /// Où finit le dernier texte.
  final double width;

  /// Nombre de hauteurs utilisées de chaque côté, dehors.
  final int topRows;
  final int bottomRows;

  /// Nombre de lignes accrochées à chaque bord, dedans.
  final int topLanes;
  final int bottomLanes;

  const TimelineLayout._({
    required this.stops,
    required this.periods,
    required this.moments,
    required this.dotted,
    required this.width,
    required this.topRows,
    required this.bottomRows,
    required this.topLanes,
    required this.bottomLanes,
  });

  /// Rayon du grand anneau, et espace avant son texte.
  static const double ringRadius = 34;
  static const double textGap = 10;

  /// Zoom le plus petit.
  static const double minZoom = 0.1;

  /// Zoom le plus grand. En temps réel, à 16, même deux scènes du même jour
  /// sont assez loin l'une de l'autre pour être séparées. En espacement
  /// régulier, à 4, l'écart est déjà le plus grand possible.
  static double maxZoom({required bool isRegular}) => isRegular ? 4 : 16;

  /// Écart entre deux moments en espacement régulier, sans zoom. En temps
  /// réel, c'est l'écart le plus courant (la médiane) qui prend cette taille.
  static const double _step = 180;

  /// Jamais plus loin. En temps réel, au-delà : raccourci, en pointillés.
  static const double _maxGap = 4 * _step;

  /// En temps réel, jamais plus près : entre deux scènes ponctuelles (sans
  /// zoom), et à côté d'un bout de scène qui dure (les points se
  /// toucheraient).
  static const double _minGap = 12;
  static const double _minPeriodGap = 40;

  /// Espace vide au bord du dessin, et entre deux textes.
  static const double _edge = 40;
  static const double _between = 14;

  /// Trop serrée, une pile est réunie avec une autre de SA frise si elle n'est
  /// pas plus loin que ça ; sinon avec la plus proche, d'une autre frise.
  static const double _sameTimelineReach = 300;

  /// Place les scènes de [order].
  /// - [stackWidthOf], [periodWidthOf] : la largeur du plus large texte d'une
  ///   pile de scènes, et d'une scène qui dure ;
  /// - [isRegular] : espacement régulier, sinon temps réel ;
  /// - [zoom] : 1 = normal.
  factory TimelineLayout.of(
    TimelineOrder order, {
    required double Function(List<TimelineScene> scenes) stackWidthOf,
    required double Function(TimelineScene scene) periodWidthOf,
    required bool isRegular,
    required double zoom,
  }) {
    final List<TimelineStop> stops = order.stops;
    final List<double> periodWidths = [
      for (final TimelinePeriod period in order.periods) periodWidthOf(period.scene),
    ];
    final gaps = isRegular
        ? [for (final _ in stops) (size: math.min(_step * zoom, _maxGap), isShortened: false)]
        : _realGaps(stops, zoom);
    // Les moments alignés avec le précédent : aucun écart
    final List<bool> isAligned = [
      for (int i = 0; i < stops.length; i++) _isAligned(order, i),
    ];

    // ── La place de chaque moment, de droite à gauche ──
    final List<double> xs = List.filled(stops.length, 0);
    double x = 0;
    for (int i = stops.length - 1; i >= 0; i--) {
      if (i < stops.length - 1 && !isAligned[i + 1]) x -= gaps[i + 1].size;
      // Le début d'une scène qui dure : assez loin de sa fin pour que
      // l'anneau et le texte tiennent entre les deux
      for (int p = 0; p < order.periods.length; p++) {
        if (order.periods[p].start != i) continue;
        x = math.min(x, xs[order.periods[p].end] - _blockWidth(periodWidths[p]) - 2 * _between);
      }
      xs[i] = x;
      // S'il vient d'être poussé à gauche, ceux alignés avec lui le suivent
      for (int next = i + 1; next < stops.length && isAligned[next]; next++) {
        xs[next] = x;
      }
    }
    // Tout est décalé pour commencer au bord gauche
    final double shift = _edge + ringRadius - x;
    for (int i = 0; i < xs.length; i++) {
      xs[i] += shift;
    }

    // ── Les piles : une par moment, ou une de chaque côté ──
    final List<_Stack> stacks = [];
    for (int i = 0; i < stops.length; i++) {
      for (final bool? isTop in {for (final s in stops[i].scenes) s.isTop}) {
        final scenes = stops[i].scenes.where((s) => s.isTop == isTop).toList();
        stacks.add((scenes: scenes, x: xs[i], isTop: isTop, textWidth: stackWidthOf(scenes)));
      }
    }

    final List<PlacedStop> placed = _placeStacks(stacks);
    final List<PlacedPeriod> periods = _placePeriods(order.periods, xs, periodWidths);
    int rowsOf(bool isTop) => placed.where((p) => p.isTop == isTop).fold(
        0, (rows, p) => math.max(rows, p.row - 1 + (p.isGroup ? 1 : p.scenes.length)));
    int lanesOf(bool isTop) =>
        periods.where((p) => p.isTop == isTop).fold(0, (lanes, p) => math.max(lanes, p.lane + 1));
    return TimelineLayout._(
      stops: placed,
      periods: periods,
      moments: xs,
      dotted: [
        for (int i = 1; i < stops.length; i++)
          if (gaps[i].isShortened) (from: xs[i - 1] + _edge, to: xs[i] - _edge),
      ],
      width: placed.fold(
              xs.lastOrNull ?? 0.0,
              (width, p) =>
                  math.max(width, p.x - ringRadius + _blockWidth(p.textWidth))) +
          _edge,
      topRows: rowsOf(true),
      bottomRows: rowsOf(false),
      topLanes: lanesOf(true),
      bottomLanes: lanesOf(false),
    );
  }

  /// Un anneau et son texte.
  static double _blockWidth(double textWidth) => 2 * ringRadius + textGap + textWidth;

  /// Où passe le point [x] de ce dessin dans [other], le même avec un autre
  /// zoom : entre les deux mêmes moments, à la même proportion.
  double moveTo(TimelineLayout other, double x) {
    // (Les scènes viennent de changer aussi : plus de repère commun)
    if (moments.length != other.moments.length) return x;
    final List<double> here = [0, ...moments, width];
    final List<double> there = [0, ...other.moments, other.width];
    // Le premier repère après [x]
    int next = here.indexWhere((point) => point > x);
    if (next < 0) return other.width + x - width; // après la fin
    if (next == 0) next = 1;
    final double part = (x - here[next - 1]) / (here[next] - here[next - 1]);
    return there[next - 1] + part * (there[next] - there[next - 1]);
  }


  //////////////////////////////////////////////////////
  //                DISTANCES EN TEMPS RÉEL           //
  //////////////////////////////////////////////////////

  /// Le moment numéro [i] est-il juste au même endroit que le précédent ? Oui
  /// si c'est exactement le même instant, et que l'un des deux est le début ou
  /// la fin d'une scène qui dure. (Deux scènes ponctuelles gardent un écart :
  /// « Janvier » et « 1 Janvier » commencent ensemble sans être la même date.)
  static bool _isAligned(TimelineOrder order, int i) {
    if (i == 0) return false;
    final TimelineStop stop = order.stops[i];
    final TimelineStop before = order.stops[i - 1];
    if (!stop.isDated || !before.isDated || stop.time != before.time) return false;
    if (stop.scenes.isNotEmpty && before.scenes.isNotEmpty) return false;
    // « Janvier → Janvier » : son début et sa fin restent séparés, sinon la
    // scène n'aurait aucune largeur
    return !order.periods.any((period) =>
        period.end == i && order.stops[period.start].time == stop.time);
  }

  /// L'écart entre chaque moment et le précédent (le premier : inutilisé).
  static List<({double size, bool isShortened})> _realGaps(
      List<TimelineStop> stops, double zoom) {
    // Les durées entre deux dates qui se suivent, de la plus courte à la
    // plus longue
    final List<double> times = [for (final stop in stops) if (stop.isDated) stop.time!];
    final List<double> durations = [
      for (int i = 1; i < times.length; i++)
        if (times[i] > times[i - 1]) times[i] - times[i - 1],
    ]..sort();
    final double scale = durations.isEmpty
        ? 0
        : zoom * _step / durations[(durations.length - 1) ~/ 2]; // pixels par heure
    final double step = math.min(_step * zoom, _maxGap);
    // Le plus petit écart grandit aussi avec le zoom : même deux scènes
    // presque au même instant finissent par se séparer
    final double minGap = (_minGap * zoom).clamp(_minGap, _step);

    final List<({double size, bool isShortened})> gaps = [];
    double? lastTime; // la dernière date passée…
    double since = 0; // … et la distance parcourue depuis
    for (int i = 0; i < stops.length; i++) {
      final TimelineStop stop = stops[i];
      final bool isPeriodEnd = stop.scenes.isEmpty || (i > 0 && stops[i - 1].scenes.isEmpty);
      final double least = isPeriodEnd ? math.max(minGap, _minPeriodGap) : minGap;
      if (!stop.isDated || lastTime == null) {
        // On ne sait pas combien de temps : l'écart régulier
        final double size = math.max(least, step);
        gaps.add((size: size, isShortened: false));
        since += size;
      } else {
        final double real = (stop.time! - lastTime) * scale;
        gaps.add((
          size: math.max(least, math.min(real, _maxGap) - since),
          isShortened: real > _maxGap,
        ));
      }
      if (stop.isDated) {
        lastTime = stop.time;
        since = 0;
      }
    }
    return gaps;
  }


  //////////////////////////////////////////////////////
  //             DEHORS : PLACES LIBRES               //
  //////////////////////////////////////////////////////

  /// Place [stacks] (dans l'ordre du temps), et réunit celles qui n'ont pas de
  /// place.
  static List<PlacedStop> _placeStacks(List<_Stack> stacks) {
    final List<_Done> done = []; // de droite à gauche

    for (final _Stack stack in stacks.reversed) {
      List<_Stack> group = [stack];
      while (true) {
        final bool isGroup = group.length > 1;
        final double x = (group.first.x + group.last.x) / 2;
        final double textWidth = isGroup ? 0 : stack.textWidth;
        final int count = isGroup ? 1 : stack.scenes.length;
        final place = _freePlace(
            [for (final d in done) ...d.taken], stack.isTop, x, textWidth, count);
        if (place == null) {
          // Réunie avec une voisine du même côté, et on réessaie. (Sans
          // voisine, il y a toujours de la place.)
          final _Done neighbour = _neighbourOf(group, x, done);
          done.remove(neighbour);
          group = [...group, ...neighbour.stacks]..sort((a, b) => a.x.compareTo(b.x));
          continue;
        }
        done.add((
          stacks: group,
          placed: (
            scenes: [for (final _Stack s in group) ...s.scenes],
            x: x,
            isTop: place.isTop,
            row: place.row,
            textWidth: textWidth,
            isGroup: isGroup,
          ),
          taken: _takenBy(place, x, textWidth, count),
        ));
        break;
      }
    }
    return [for (final d in done.reversed) d.placed];
  }

  /// Avec qui réunir [group], placé en [x] : la plus proche pile de sa frise,
  /// sinon la plus proche tout court. Toujours du même côté.
  static _Done _neighbourOf(List<_Stack> group, double x, List<_Done> done) {
    Set<String> timelinesOf(List<_Stack> stacks) =>
        {for (final _Stack stack in stacks) for (final s in stack.scenes) s.timelineId};
    double distanceTo(_Done other) => (other.placed.x - x).abs();

    final Set<String> mine = timelinesOf(group);
    final List<_Done> sameSide =
        done.where((other) => other.stacks.first.isTop == group.first.isTop).toList();
    final List<_Done> sameTimeline = sameSide
        .where((other) =>
            distanceTo(other) <= _sameTimelineReach &&
            {...mine, ...timelinesOf(other.stacks)}.length == 1)
        .toList();
    return (sameTimeline.isEmpty ? sameSide : sameTimeline)
        .reduce((a, b) => distanceTo(b) < distanceTo(a) ? b : a);
  }

  /// La première place libre en [x] pour une pile de [count] scènes, du côté
  /// [side] (null : des deux). null : aucune.
  static ({bool isTop, int row})? _freePlace(
      List<_Taken> taken, bool? side, double x, double textWidth, int count) {
    for (final int row in [1, 2]) {
      for (final bool isTop in side == null ? [true, false] : [side]) {
        final place = (isTop: isTop, row: row);
        final bool isFree = _takenBy(place, x, textWidth, count).every((mine) => !taken.any(
            (other) =>
                other.isTop == mine.isTop &&
                other.row == mine.row &&
                mine.left < other.right + _between &&
                other.left < mine.right + _between));
        if (isFree) return place;
      }
    }
    return null;
  }

  /// Ce que prend une pile à [place] : ses anneaux avec leur texte, et sa
  /// tige en dessous.
  static List<_Taken> _takenBy(
      ({bool isTop, int row}) place, double x, double textWidth, int count) => [
        for (int row = 1; row < place.row; row++)
          (isTop: place.isTop, row: row, left: x, right: x),
        for (int row = place.row; row < place.row + count; row++)
          (
            isTop: place.isTop,
            row: row,
            left: x - ringRadius,
            right: x - ringRadius + _blockWidth(textWidth),
          ),
      ];


  //////////////////////////////////////////////////////
  //            DEDANS : BORDS ET LIGNES              //
  //////////////////////////////////////////////////////

  /// Place [periods] (dans l'ordre de leur début) ; [xs] : la place de
  /// chaque moment.
  static List<PlacedPeriod> _placePeriods(
      List<TimelinePeriod> periods, List<double> xs, List<double> textWidths) {
    final int count = periods.length;
    bool overlap(int a, int b) =>
        periods[a].start < periods[b].end && periods[b].start < periods[a].end;
    double lengthOf(int p) => xs[periods[p].end] - xs[periods[p].start];

    // ── Le bord : celui de sa frise ; au choix, celui où il y en a le moins
    // en même temps (égalité : le haut) ──
    final List<bool> isTop = [];
    for (int p = 0; p < count; p++) {
      int busy(bool top) =>
          [for (int o = 0; o < p; o++) if (isTop[o] == top && overlap(o, p)) o].length;
      isTop.add(periods[p].scene.isTop ?? busy(true) <= busy(false));
    }

    // ── La ligne : de la plus courte à la plus longue, chacune plus loin du
    // bord que les plus courtes qu'elle croise ──
    final List<int> lanes = List.filled(count, 0);
    final List<int> byLength = [for (int p = 0; p < count; p++) p]
      ..sort((a, b) => lengthOf(a).compareTo(lengthOf(b)));
    for (int i = 0; i < count; i++) {
      final int p = byLength[i];
      for (final int shorter in byLength.take(i)) {
        if (isTop[shorter] == isTop[p] && overlap(shorter, p)) {
          lanes[p] = math.max(lanes[p], lanes[shorter] + 1);
        }
      }
    }

    // ── L'anneau : au milieu, ou décalé si le texte ne tient pas, ou si le
    // crochet d'une autre scène le traverserait ──
    double ringOf(int p) {
      final double block = _blockWidth(textWidths[p]);
      final double first = xs[periods[p].start] + _between + ringRadius;
      final double last = xs[periods[p].end] - _between - block + ringRadius;
      final double middle = math.max(
          first, math.min(last, (xs[periods[p].start] + xs[periods[p].end]) / 2));
      final List<double> hooks = [
        for (int o = 0; o < count; o++)
          if (isTop[o] == isTop[p] && lanes[o] > lanes[p]) ...[
            xs[periods[o].start],
            xs[periods[o].end],
          ],
      ];
      bool isClear(double ring) => !hooks.any((hook) =>
          hook > ring - ringRadius - _between && hook < ring - ringRadius + block + _between);
      // De plus en plus loin du milieu, à gauche puis à droite
      for (double away = 0; away <= last - first; away += 10) {
        for (final double ring in [middle - away, middle + away]) {
          if (ring >= first && ring <= last && isClear(ring)) return ring;
        }
      }
      return middle;
    }

    return [
      for (int p = 0; p < count; p++)
        (
          scene: periods[p].scene,
          from: xs[periods[p].start],
          to: xs[periods[p].end],
          ring: ringOf(p),
          isTop: isTop[p],
          lane: lanes[p],
          textWidth: textWidths[p],
        ),
    ];
  }
}
