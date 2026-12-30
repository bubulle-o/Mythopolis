import 'dart:math' as math;

import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/utils/sorting.dart';


//////////////////////////////////////////////////////
//              LES SCÈNES D'UNE FRISE              //
//////////////////////////////////////////////////////

/// Une scène, avec ce qu'il faut pour la placer sur une frise.
/// Les nombres sont des heures depuis l'an 1 du calendrier de la frise.
class TimelineScene {
  final Scene scene;

  /// Sa date, sa période ou sa durée en toutes lettres (null : aucune).
  final String? label;

  /// Le début de sa date : « an 3 » commence le 1er jour de l'an 3.
  final double? start;

  /// La fin de cette même date : « an 3 » finit au bout de l'an 3.
  final double? startEnd;

  /// La fin de la scène, si c'est une période.
  final double? end;

  /// Sa frise (la première, si elle est sur plusieurs de celles qu'on voit).
  final String timelineId;

  /// Les couleurs (ou textures) de ses frises : une seule, ou plusieurs.
  final List<int> colors;

  /// Le côté de sa frise, quand on en voit plusieurs ensemble. null = libre
  /// (une frise seule utilise les deux côtés).
  final bool? isTop;

  const TimelineScene({
    required this.scene,
    this.label,
    this.start,
    this.startEnd,
    this.end,
    required this.timelineId,
    required this.colors,
    this.isTop,
  });

  /// Dure-t-elle ? (période, ou durée seule)
  bool get lasts => scene.time?.end != null || scene.time?.count != null;
}

/// Une position entre deux scènes de la frise, comme en base (« avant »,
/// « pendant » ou « en parallèle »).
typedef TimelineRelation = ({String sceneId, PositionKind kind, String otherId});

/// Un moment de la frise : une scène ponctuelle, ou plusieurs empilées. Sans
/// scène : c'est le début ou la fin d'une scène qui dure.
/// - [time] : quand (null : on ne sait pas) ;
/// - [isDated] : false s'il est placé seulement par ses positions.
typedef TimelineStop = ({List<TimelineScene> scenes, double? time, bool isDated});

/// Une scène qui dure, du moment numéro [start] au moment numéro [end].
typedef TimelinePeriod = ({TimelineScene scene, int start, int end});


//////////////////////////////////////////////////////
//               L'ORDRE DANS LE TEMPS              //
//////////////////////////////////////////////////////

/// Range les scènes d'une frise dans l'ordre, d'après leurs dates ET leurs
/// positions.
///
/// PRINCIPE. Chaque scène ponctuelle est un moment ; une scène qui dure en
/// est deux (son début, sa fin). Des flèches relient les moments : « celui-ci
/// passe avant celui-là ». On suit ensuite les flèches, en prenant toujours
/// le plus ancien des moments possibles.
class TimelineOrder {
  /// Tous les moments, du plus ancien au plus récent.
  final List<TimelineStop> stops;

  /// Les scènes qui durent, dans l'ordre de leur début.
  final List<TimelinePeriod> periods;

  /// Les scènes sans date ni position.
  final List<TimelineScene> toPlace;

  const TimelineOrder._(this.stops, this.periods, this.toPlace);

  /// Range [scenes] (données de A à Z).
  factory TimelineOrder.of(List<TimelineScene> scenes, List<TimelineRelation> relations) {
    // ── « À placer » : ni date, ni position ──
    final Set<String> related = {
      for (final relation in relations) ...[relation.sceneId, relation.otherId],
    };
    bool isPlaced(TimelineScene s) => s.start != null || related.contains(s.scene.id);
    final List<TimelineScene> placed = scenes.where(isPlaced).toList();

    // ── Les moments de chaque scène ──
    final Map<String, _Moment> startOf = {};
    final Map<String, _Moment> endOf = {};
    for (int i = 0; i < placed.length; i++) {
      final TimelineScene s = placed[i];
      // Au même instant : d'abord les fins (la plus courte scène en premier),
      // puis les débuts (la plus longue en premier : elle contient les
      // autres), puis les scènes ponctuelles
      final double length = s.end == null || s.start == null ? 0 : s.end! - s.start!;
      final _Moment start =
          _Moment(i, s.start, rank: s.lasts ? 1 : 2, length: s.lasts ? -length : 0);
      startOf[s.scene.id] = start;
      if (s.lasts) {
        _link(start, endOf[s.scene.id] = _Moment(i, s.end, rank: 0, length: length));
      } else {
        start.scenes.add(s);
        endOf[s.scene.id] = start; // ponctuelle : un seul moment
      }
    }

    // ── Les positions : d'abord les « avant »… ──
    for (final relation in relations.where((r) => r.kind == PositionKind.before)) {
      _link(endOf[relation.sceneId]!, startOf[relation.otherId]!);
    }
    // … puis les « pendant » et « en parallèle ». Deux scènes ponctuelles :
    // c'est le même moment, elles sont empilées.
    for (final relation in relations.where((r) => r.kind != PositionKind.before)) {
      final _Moment startA = startOf[relation.sceneId]!, endA = endOf[relation.sceneId]!;
      final _Moment startB = startOf[relation.otherId]!, endB = endOf[relation.otherId]!;
      if (startA == endA && startB == endB) {
        _merge(startB, startA, [startOf, endOf]);
      } else if (relation.kind == PositionKind.during) {
        _link(startB, startA);
        _link(endA, endB);
      } else {
        _link(startA, endB);
        _link(startB, endA);
      }
    }

    // ── Exactement la même date : empilées aussi ──
    final Map<(double, double), String> firstAt = {};
    for (final TimelineScene s in placed) {
      if (s.lasts || s.start == null) continue;
      final String first = firstAt.putIfAbsent((s.start!, s.startEnd!), () => s.scene.id);
      _merge(startOf[first]!, startOf[s.scene.id]!, [startOf, endOf]);
    }

    final List<_Moment> sorted = _sort({...startOf.values, ...endOf.values});
    return TimelineOrder._(
      [
        for (final _Moment moment in sorted)
          (scenes: moment.scenes, time: moment.key, isDated: moment.time != null),
      ],
      [
        for (final TimelineScene s in placed)
          if (s.lasts)
            (
              scene: s,
              start: sorted.indexOf(startOf[s.scene.id]!),
              end: sorted.indexOf(endOf[s.scene.id]!),
            ),
      ]..sort((a, b) => a.start - b.start),
      scenes.where((s) => !isPlaced(s)).toList(),
    );
  }


  //////////////////////////////////////////////////////
  //                RELIER ET EMPILER                 //
  //////////////////////////////////////////////////////

  /// [a] passe avant [b]. Ignoré si [b] passe déjà avant [a] : on tournerait
  /// en rond.
  static void _link(_Moment a, _Moment b) {
    if (a == b || _isBefore(b, a)) return;
    a.next.add(b);
    b.previous.add(a);
  }

  /// En suivant les flèches depuis [a], arrive-t-on à [b] ?
  static bool _isBefore(_Moment a, _Moment b) {
    final Set<_Moment> seen = {a};
    final List<_Moment> toVisit = [a];
    while (toVisit.isNotEmpty) {
      for (final _Moment next in toVisit.removeLast().next) {
        if (next == b) return true;
        if (seen.add(next)) toVisit.add(next);
      }
    }
    return false;
  }

  /// [a] et [b] deviennent le même moment, [a]. Pas si l'un passe avant
  /// l'autre (« an 3 » peut être avant une autre scène de l'« an 3 »).
  /// [owners] : les tables « scène → son moment », à corriger.
  static void _merge(_Moment a, _Moment b, List<Map<String, _Moment>> owners) {
    if (a == b || _isBefore(a, b) || _isBefore(b, a)) return;
    a.scenes.addAll(b.scenes);
    a.scenes.sort((x, y) => compareText(x.scene.name, y.scene.name));
    a.time = _latest(a.time, b.time);
    for (final _Moment next in b.next) {
      next.previous.remove(b);
      _link(a, next);
    }
    for (final _Moment previous in b.previous) {
      previous.next.remove(b);
      _link(previous, a);
    }
    for (final Map<String, _Moment> owner in owners) {
      owner.updateAll((_, moment) => moment == b ? a : moment);
    }
  }

  /// Le plus tardif des deux (null = inconnu).
  static double? _latest(double? a, double? b) =>
      a == null ? b : (b == null ? a : math.max(a, b));


  //////////////////////////////////////////////////////
  //                      RANGER                      //
  //////////////////////////////////////////////////////

  static List<_Moment> _sort(Set<_Moment> moments) {
    // Au plus tôt : sa date, mais jamais avant ceux qui le précèdent
    final Map<_Moment, double?> earliest = {};
    double? earliestOf(_Moment moment) {
      if (earliest.containsKey(moment)) return earliest[moment];
      double? time = moment.time;
      for (final _Moment previous in moment.previous) {
        time = _latest(time, earliestOf(previous));
      }
      return earliest[moment] = time;
    }

    // Rien de connu avant lui : juste avant le premier qui le suit
    final Set<_Moment> known = {};
    double? keyOf(_Moment moment) {
      if (!known.add(moment)) return moment.key;
      double? key = earliestOf(moment);
      if (key == null) {
        for (final _Moment next in moment.next) {
          final double? time = keyOf(next);
          if (time != null && (key == null || time < key)) key = time;
        }
        moment.rank = -1; // avant tout ce qui a lieu à cet instant
      }
      return moment.key = key;
    }

    moments.forEach(keyOf);

    // Aucune date autour : les scènes reliées entre elles restent ensemble
    final Set<_Moment> grouped = {};
    for (final _Moment first in moments) {
      if (first.key != null || !grouped.add(first)) continue;
      final List<_Moment> toVisit = [first];
      while (toVisit.isNotEmpty) {
        final _Moment moment = toVisit.removeLast();
        moment.group = first.index;
        toVisit.addAll({...moment.next, ...moment.previous}.where(grouped.add));
      }
    }

    // À chaque tour : le plus ancien de ceux que plus rien ne précède
    int compare(_Moment a, _Moment b) {
      final double timeA = a.key ?? double.infinity, timeB = b.key ?? double.infinity;
      if (timeA != timeB) return timeA.compareTo(timeB);
      if (a.group != b.group) return a.group - b.group;
      if (a.rank != b.rank) return a.rank - b.rank;
      return a.length != b.length ? a.length.compareTo(b.length) : a.index - b.index;
    }

    final Set<_Moment> remaining = {...moments};
    final List<_Moment> sorted = [];
    while (remaining.isNotEmpty) {
      final _Moment first = remaining
          .where((moment) => !moment.previous.any(remaining.contains))
          .reduce((a, b) => compare(a, b) <= 0 ? a : b);
      remaining.remove(first);
      sorted.add(first);
    }
    return sorted;
  }
}

/// Un moment, pendant le calcul de l'ordre.
class _Moment {
  /// La place de sa scène de A à Z : départage deux moments égaux.
  final int index;

  /// Pour départager deux moments au même instant : voir TimelineOrder.of.
  int rank;
  final double length;

  /// Sa propre date (null : aucune).
  double? time;

  /// La date qui sert à le ranger : la sienne, ou celle d'un voisin.
  double? key;

  /// Pour garder ensemble des scènes reliées, sans aucune date autour.
  int group = -1;

  /// Les scènes ponctuelles qui ont lieu à ce moment.
  final List<TimelineScene> scenes = [];

  final Set<_Moment> next = {};
  final Set<_Moment> previous = {};

  _Moment(this.index, this.time, {required this.rank, required this.length});
}
