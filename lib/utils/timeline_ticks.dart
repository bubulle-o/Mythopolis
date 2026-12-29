import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/timeline_layout.dart';
import 'package:mythopolis/utils/timeline_order.dart';

/// Des graduations de même sorte (tous les 10 ans, tous les mois…), entre deux
/// scènes ; [spacing] : l'écart entre elles, en pixels.
typedef TickLevel = ({double spacing, List<({double x, String label})> ticks});

/// Un morceau de flèche entre deux dates connues, en heures et en pixels.
typedef _Part = ({double fromTime, double toTime, double fromX, double toX});


//////////////////////////////////////////////////////
//               GRADUATIONS D'UNE FRISE            //
//////////////////////////////////////////////////////

/// Calcule les graduations de la flèche, en temps réel.
///
/// PRINCIPE. Entre deux scènes datées, le temps avance régulièrement : on
/// connaît donc la place de chaque date. On essaie toutes les sortes de
/// graduations, de la plus grande (10 000 ans) à la plus petite (1 heure), et
/// on garde celles qui ne sont pas trop serrées. En zoomant, tout s'écarte :
/// de plus petites apparaissent.
///
/// Elles sont rendues de la plus grande à la plus petite : si deux dates ne
/// tiennent pas côte à côte, c'est la plus importante qui est écrite.
class TimelineTicks {
  final CalendarMath _math;

  /// Les morceaux de flèche, de gauche à droite.
  final List<_Part> _parts;

  TimelineTicks(TimelineOrder order, TimelineLayout layout, this._math)
      : _parts = _partsOf(order, layout);

  /// Écart le plus petit entre deux graduations.
  static const double _minSpacing = 12;

  static List<_Part> _partsOf(TimelineOrder order, TimelineLayout layout) {
    final List<_Part> parts = [];
    int? last; // le dernier moment daté
    for (int i = 0; i < order.stops.length; i++) {
      if (!order.stops[i].isDated) continue;
      if (last != null && order.stops[i].time! > order.stops[last].time!) {
        parts.add((
          fromTime: order.stops[last].time!,
          toTime: order.stops[i].time!,
          fromX: layout.moments[last],
          toX: layout.moments[i],
        ));
      }
      last = i;
    }
    return parts;
  }

  List<TickLevel> compute() {
    final CalendarSettings settings = _math.settings;
    final double day = settings.hoursPerDay.toDouble();
    final double year = settings.daysPerYear * day;
    final int hours = settings.hoursPerDay;
    final int months = _math.months.length;

    // Chaque sorte : sa durée en heures, et ses dates dans un morceau
    final List<(double, Iterable<(double, String)> Function(_Part))> kinds = [
      for (final int step in [10000, 5000, 1000, 500, 100, 50, 10, 5, 1])
        (step * year, (part) => _years(part, step)),
      // Tous les 6 ou 3 mois, si ça tombe juste dans l'année ; puis chaque mois
      for (final int step in [6, 3, 1])
        if (step == 1 || (months > step && months % step == 0))
          (step * year / months, (part) => _months(part, step)),
      for (final int step in [10, 5, 1]) (step * day, (part) => _days(part, step)),
      // Tous les quarts de jour (6 h, 12 h, 18 h), si ça tombe juste
      if (hours > 4 && hours % 4 == 0) (day / 4, (part) => _hours(part, hours ~/ 4)),
      (1, (part) => _hours(part, 1)),
    ];

    final Set<double> seen = {}; // une date n'est graduée qu'une fois
    final List<TickLevel> levels = [];
    for (final (double duration, datesOf) in kinds) {
      for (final _Part part in _parts) {
        final double scale = (part.toX - part.fromX) / (part.toTime - part.fromTime);
        final double spacing = duration * scale;
        if (spacing < _minSpacing) continue;
        levels.add((
          spacing: spacing,
          ticks: [
            for (final (double time, String label) in datesOf(part))
              if (time >= part.fromTime && time <= part.toTime && seen.add(time))
                (x: part.fromX + (time - part.fromTime) * scale, label: label),
          ],
        ));
      }
    }
    return levels;
  }


  //////////////////////////////////////////////////////
  //          LES DATES D'UN MORCEAU DE FLÈCHE        //
  //////////////////////////////////////////////////////

  // Chaque date : en heures depuis l'an 1, et son texte, court et toujours
  // avec l'année (sauf les heures) : « 312 », « 1er Janvier 312 »,
  // « Mars 312 », « 10 Mars 312 ». Il peut y en avoir un peu avant ou après
  // le morceau : compute les enlève.

  /// Le numéro affiché d'une année, négatif avant l'an 1 : …, -2, -1, 1, 2…
  /// (pas de 0)
  static int _shownYear(int year) => year < 1 ? year - 1 : year;

  /// L'année écrite, sans « an » : « 312 » ; avant l'an 1, avec le nom choisi
  /// dans le calendrier : « 5 av. J.-C. ».
  String _yearText(int year) =>
      year < 1 ? _math.yearLabel(year).substring('an '.length) : '$year';

  /// Largeur d'une année, en pixels, à partir de laquelle son premier jour
  /// s'écrit en entier : « 1er Janvier 312 », et plus seulement « 312 ».
  static const double _fullDateSpacing = 120;

  /// L'année où tombe [time].
  int _yearAt(double time) => _math.dateOf((time / _math.settings.hoursPerDay).floor()).year;

  /// Les années dont le numéro affiché est un multiple de [step].
  Iterable<(double, String)> _years(_Part part, int step) sync* {
    // Le début d'une année est vu de près : on écrit aussi le jour
    final double hoursPerYear = _math.settings.daysPerYear * _math.settings.hoursPerDay.toDouble();
    final double yearWidth =
        hoursPerYear * (part.toX - part.fromX) / (part.toTime - part.fromTime);
    final CalendarMonth first = _math.settings.months.first;
    // (Un jour hors mois n'a pas de numéro)
    final String firstDay = yearWidth < _fullDateSpacing
        ? ''
        : (first.isMonth ? '1er ${first.name} ' : '${first.name} ');
    final int last = _shownYear(_yearAt(part.toTime));
    for (int number = (_shownYear(_yearAt(part.fromTime)) / step).ceil() * step;
        number <= last;
        number += step) {
      if (number == 0) continue;
      final int year = number < 0 ? number + 1 : number;
      final int day = _math.dayNumberOf(first, year, 1);
      yield (day * _math.settings.hoursPerDay.toDouble(), '$firstDay${_yearText(year)}');
    }
  }

  /// Les mois et les jours hors mois du morceau ; [day] : le numéro de leur
  /// premier jour ; [name] : leur nom et l'année, « Mars 312 ».
  Iterable<({CalendarMonth entry, String name, int length, int day})> _entries(_Part part) sync* {
    final int hours = _math.settings.hoursPerDay;
    final int lastYear = _yearAt(part.toTime);
    for (int year = _yearAt(part.fromTime); year <= lastYear; year++) {
      int day = _math.dayNumberOf(_math.settings.months.first, year, 1);
      for (final CalendarMonth entry in _math.settings.months) {
        final int length = _math.lengthOf(entry, year);
        if ((day + length) * hours >= part.fromTime && day * hours <= part.toTime) {
          final String name = '${entry.name} ${_yearText(year)}';
          yield (entry: entry, name: name, length: length, day: day);
        }
        day += length;
      }
    }
  }

  /// Un mois sur [step], en commençant par le premier de l'année.
  Iterable<(double, String)> _months(_Part part, int step) sync* {
    for (final month in _entries(part)) {
      if (!month.entry.isMonth || _math.months.indexOf(month.entry) % step != 0) continue;
      yield (month.day * _math.settings.hoursPerDay.toDouble(), month.name);
    }
  }

  /// Un jour sur [step] : le 10, le 20, le 30…
  Iterable<(double, String)> _days(_Part part, int step) sync* {
    for (final month in _entries(part)) {
      for (int day = step; day <= month.length; day += step) {
        yield (
          (month.day + day - 1) * _math.settings.hoursPerDay.toDouble(),
          month.entry.isMonth ? '$day ${month.name}' : month.name,
        );
      }
    }
  }

  /// Une heure sur [step].
  Iterable<(double, String)> _hours(_Part part, int step) sync* {
    final int hours = _math.settings.hoursPerDay;
    for (int time = (part.fromTime / step).floor() * step; time <= part.toTime; time += step) {
      // (Minuit : c'est la graduation du jour)
      if (time % hours == 0) continue;
      yield (
        time.toDouble(),
        _math.timeLabel(time % hours * _math.settings.minutesPerHour),
      );
    }
  }
}
