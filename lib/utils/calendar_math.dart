import 'dart:math' as math;

import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';


//////////////////////////////////////////////////////
//            CALCULS D'UN CALENDRIER               //
//////////////////////////////////////////////////////

/// Les calculs de dates d'un calendrier, d'après ses réglages : années
/// bissextiles, durée des mois, jour de la semaine, nom des années.
///
/// ANNÉES : pour calculer, on compte sans trou : …, -1, 0, 1, 2…
/// À l'affichage, il n'y a pas d'an 0 : l'année 0 est « l'an 1 avant »,
/// l'année -1 « l'an 2 avant »… (voir [yearLabel]).
///
/// MOIS : désignés par leur place parmi les VRAIS mois (0 = le premier),
/// sans compter les jours hors mois (voir [months]).
///
/// SEMAINE : le tout premier jour de l'an 1 est le 1er jour de la semaine.
/// (Dans le vrai calendrier, c'était bien un lundi.)
class CalendarMath {
  final CalendarSettings settings;

  /// Les vrais mois, dans l'ordre (sans les jours hors mois).
  final List<CalendarMonth> months;

  CalendarMath(this.settings)
      : months = settings.months.where((month) => month.isMonth).toList();


  //////////////////////////////////////////////////////
  //                ANNÉES BISSEXTILES                //
  //////////////////////////////////////////////////////

  /// L'année [year] a-t-elle un jour en plus ?
  bool isLeapYear(int year) {
    final LeapRule? rule = settings.leapRule;
    if (rule == null || year % rule.every != 0) return false;
    if (rule.except == null || year % rule.except! != 0) return true;
    return rule.unless != null && year % rule.unless! == 0;
  }

  /// Combien d'années bissextiles de l'an 1 à l'an [year] compris (négatif
  /// avant l'an 1). Calculé d'un coup, sans parcourir les années :
  /// les multiples de « tous les », moins ceux qui sont aussi multiples de
  /// « sauf », plus ceux qui sont multiples des trois.
  int _leapYearsUpTo(int year) {
    final LeapRule? rule = settings.leapRule;
    if (rule == null) return 0;
    int count = _divide(year, rule.every);
    if (rule.except != null) {
      final int both = _commonMultiple(rule.every, rule.except!);
      count -= _divide(year, both);
      if (rule.unless != null) {
        count += _divide(year, _commonMultiple(both, rule.unless!));
      }
    }
    return count;
  }

  /// Division arrondie vers le BAS, même pour un nombre négatif (~/ de Dart
  /// arrondit vers zéro : -1 ~/ 4 = 0, alors qu'il nous faut -1).
  static int _divide(int a, int b) => (a - a % b) ~/ b;

  /// Plus petit multiple commun de [a] et [b].
  static int _commonMultiple(int a, int b) => a ~/ a.gcd(b) * b;


  //////////////////////////////////////////////////////
  //                 MOIS ET SEMAINE                  //
  //////////////////////////////////////////////////////

  /// Nombre de jours de [month] l'année [year] (jour en plus compris).
  int lengthOf(CalendarMonth month, int year) =>
      month.days + (month.hasLeapDay && isLeapYear(year) ? 1 : 0);

  /// Combien de jours [entry] (mois ou jour hors mois) fait avancer la
  /// semaine : 0 pour un jour hors mois qui n'y compte pas.
  int _weekLengthOf(CalendarMonth entry, int year) =>
      entry.isMonth ? lengthOf(entry, year) : (entry.hasWeekday ? 1 : 0);

  /// Le jour de la semaine (0 = le premier) où commence [entry] : un mois
  /// ou un jour hors mois de l'année [year].
  int firstWeekdayOf(CalendarMonth entry, int year) =>
      _weeksBefore(entry, year).days % settings.weekdays.length; // (jamais négatif en Dart)

  /// Ce qui s'est écoulé depuis l'an 1 quand commence [entry] :
  /// - la semaine continue : [days] jours de semaine ([weeks] vaut 0) ;
  /// - elle recommence à chaque mois : [weeks] semaines, puis [days] jours
  ///   dans celles du mois en cours.
  ({int weeks, int days}) _weeksBefore(CalendarMonth entry, int year) {
    final bool restarts = settings.weekRestarts;
    final int yearsBefore = year - 1;
    final int leapYears = _leapYearsUpTo(yearsBefore);
    int weeks = 0;
    int days = 0;

    // D'abord toutes les années d'avant
    if (restarts) {
      final int normalYear = _weeksInYear(isLeap: false);
      weeks = yearsBefore * normalYear + leapYears * (_weeksInYear(isLeap: true) - normalYear);
    } else {
      final int normalYear = settings.months.fold(
          0,
          (total, e) =>
              total + (e.isMonth ? e.days : (e.hasWeekday ? 1 : 0)));
      days = yearsBefore * normalYear + leapYears;
    }

    // Puis ce qui précède dans l'année
    for (final CalendarMonth other in settings.months) {
      // La semaine recommence : on repart de 0 à chaque vrai mois
      if (restarts && other.isMonth) {
        weeks += (days / settings.weekdays.length).ceil();
        days = 0;
      }
      if (identical(other, entry)) break;
      days += _weekLengthOf(other, year);
    }
    return (weeks: weeks, days: days);
  }

  /// Nombre de semaines d'une année quand la semaine recommence à chaque
  /// mois (la dernière d'un mois peut être incomplète).
  int _weeksInYear({required bool isLeap}) {
    int weeks = 0;
    int days = 0;
    for (final CalendarMonth entry in settings.months) {
      if (entry.isMonth) {
        weeks += (days / settings.weekdays.length).ceil();
        days = entry.days + (entry.hasLeapDay && isLeap ? 1 : 0);
      } else if (entry.hasWeekday) {
        days++;
      }
    }
    return weeks + (days / settings.weekdays.length).ceil();
  }

  /// La semaine du jour numéro [number] (comptée depuis l'an 1), et son jour
  /// de la semaine (null : un jour hors mois qui n'en a pas).
  ({int week, int? weekday}) weekOf(int number) {
    final date = dateOf(number);
    final before = _weeksBefore(date.entry, date.year);
    final int days = before.days + date.day - 1;
    final int perWeek = settings.weekdays.length;
    return (
      week: before.weeks + _divide(days, perWeek),
      weekday: date.entry.isMonth || date.entry.hasWeekday ? days % perWeek : null,
    );
  }

  /// Les jours hors mois à montrer avec le mois [index] :
  /// - [after] : ceux qui le suivent, jusqu'au mois suivant ;
  /// - [before] : ceux du tout début de l'année (1er mois seulement, il n'y
  ///   a pas de mois avant eux).
  ({List<CalendarMonth> before, List<CalendarMonth> after}) outsideDaysAround(int index) {
    final List<CalendarMonth> all = settings.months;
    final int position = all.indexOf(months[index]);
    return (
      before: index == 0 ? all.sublist(0, position) : const [],
      after: all.skip(position + 1).takeWhile((entry) => !entry.isMonth).toList(),
    );
  }


  //////////////////////////////////////////////////////
  //                NOMS DES SEMAINES                 //
  //////////////////////////////////////////////////////

  /// Montrer les noms des semaines ? Il faut l'avoir choisi, ET que chaque
  /// mois commence en début de semaine.
  bool get showWeekNames => settings.hasWeekNames && settings.weekRestarts;

  /// Le plus grand nombre de semaines d'un mois (jour bissextile compris) :
  /// c'est le nombre de noms à donner.
  int get maxWeeksPerMonth {
    int longest = 0;
    for (final CalendarMonth month in months) {
      final int days = month.days + (month.hasLeapDay && settings.leapRule != null ? 1 : 0);
      if (days > longest) longest = days;
    }
    return (longest / settings.weekdays.length).ceil();
  }

  /// Le nom de la semaine [index] d'un mois (0 = la première) :
  /// « Semaine 1 » tant qu'on n'en a pas choisi.
  String weekName(int index) =>
      index < settings.weekNames.length ? settings.weekNames[index] : 'Semaine ${index + 1}';

  /// Le jour [day] d'un mois de l'année [year], dit avec sa semaine :
  /// « 5e jour, semaine Fer, an 3 ». (Seulement si [showWeekNames] : le 1er
  /// du mois est alors le 1er jour de la semaine.)
  String weekDateLabel(int day, int year) {
    final int daysPerWeek = settings.weekdays.length;
    final int place = (day - 1) % daysPerWeek + 1;
    final int week = (day - 1) ~/ daysPerWeek;
    // Semaine sans nom choisi : « Semaine 3 » (sans répéter « semaine »)
    final String name =
        week < settings.weekNames.length ? 'semaine ${weekName(week)}' : 'semaine ${week + 1}';
    return '$place${place == 1 ? 'er' : 'e'} jour, $name, ${yearLabel(year)}';
  }


  //////////////////////////////////////////////////////
  //                     SAISONS                      //
  //////////////////////////////////////////////////////

  /// Les saisons de [entry] (mois ou jour hors mois) l'année [year], dans
  /// l'ordre, avec le jour où chacune commence. La première est celle qui
  /// est déjà en cours le 1er : son [fromDay] vaut 1.
  /// Vide si le calendrier n'a pas de saison.
  List<({CalendarSeason season, int fromDay})> seasonsOf(CalendarMonth entry, int year) {
    final int here = settings.months.indexOf(entry);

    // Le début de chaque saison : la place de son mois dans l'année, et le
    // jour (le dernier du mois si le mois est trop court)
    final List<({CalendarSeason season, int place, int day})> starts = [];
    for (final CalendarSeason season in settings.seasons) {
      final int place = settings.months.indexWhere((month) => month.id == season.monthId);
      if (place < 0) continue; // (mois supprimé : ne devrait pas arriver)
      final int length = lengthOf(settings.months[place], year);
      starts.add((
        season: season,
        place: place,
        day: season.day > length ? length : season.day,
      ));
    }
    if (starts.isEmpty) return const [];
    starts.sort((a, b) => a.place != b.place ? a.place - b.place : a.day - b.day);

    // En cours le 1er : la dernière déjà commencée cette année ; sinon la
    // dernière de l'année d'avant (l'hiver, en janvier)
    final current = starts.lastWhere(
      (start) => start.place < here || (start.place == here && start.day == 1),
      orElse: () => starts.last,
    );
    return [
      (season: current.season, fromDay: 1),
      // Puis celles qui commencent pendant le mois
      for (final start in starts)
        if (start.place == here && start.day > 1 && starts.length > 1)
          (season: start.season, fromDay: start.day),
    ];
  }


  //////////////////////////////////////////////////////
  //                NUMÉRO D'UN JOUR                  //
  //////////////////////////////////////////////////////

  // Chaque jour a un NUMÉRO, qui compte tous les jours sans exception
  // depuis le début : 0 = le tout premier jour de l'an 1, 1 = le suivant,
  // -1 = la veille… C'est ce qui permet de passer d'un calendrier à
  // l'autre (voir RelatedCalendar).

  /// Numéro du premier jour de l'année [year].
  int _firstDayOfYear(int year) =>
      (year - 1) * settings.daysPerYear + _leapYearsUpTo(year - 1);

  /// Numéro du [day]-ième jour de [entry] (mois ou jour hors mois) l'année
  /// [year].
  int dayNumberOf(CalendarMonth entry, int year, int day) {
    int number = _firstDayOfYear(year);
    for (final CalendarMonth other in settings.months) {
      if (identical(other, entry)) break;
      number += lengthOf(other, year);
    }
    return number + day - 1;
  }

  /// Numéro du jour d'une date enregistrée. Si le mois a été raccourci
  /// depuis, on prend son dernier jour.
  int dayNumberOfDate(CalendarDate date) {
    final CalendarMonth month = settings.months
        .firstWhere((entry) => entry.id == date.monthId, orElse: () => months.first);
    final int length = lengthOf(month, date.year);
    return dayNumberOf(month, date.year, date.day > length ? length : date.day);
  }

  /// L'inverse : l'année, le mois (ou jour hors mois) et le jour qui
  /// portent le numéro [number].
  ({int year, CalendarMonth entry, int day}) dateOf(int number) {
    // L'année est entre ces deux bornes : une année dure au moins
    // daysPerYear jours, et au plus un de plus
    final int a = _divide(number, settings.daysPerYear);
    final int b = _divide(number, settings.daysPerYear + 1);
    int low = (a < b ? a : b) - 1;
    int high = (a > b ? a : b) + 2;
    // On coupe l'intervalle en deux jusqu'à trouver la dernière année qui
    // commence avant ce jour (ou ce jour même)
    while (low < high) {
      final int middle = low + (high - low + 1) ~/ 2;
      if (_firstDayOfYear(middle) <= number) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }

    // Puis le mois : on enlève la durée de chacun jusqu'à tomber dessus
    int remaining = number - _firstDayOfYear(low);
    for (final CalendarMonth entry in settings.months) {
      final int length = lengthOf(entry, low);
      if (remaining < length) return (year: low, entry: entry, day: remaining + 1);
      remaining -= length;
    }
    throw StateError('Jour $number introuvable'); // (impossible)
  }

  /// La date du jour numéro [number] : « 12 Février, an 312 apr. J.-C. »,
  /// ou « Fête du Feu, an 312… » pour un jour hors mois.
  String dateLabel(int number) {
    final date = dateOf(number);
    final String day =
        date.entry.isMonth ? '${date.day} ${date.entry.name}' : date.entry.name;
    return '$day, ${yearLabel(date.year)}';
  }


  /// La date du jour numéro [number], sous la forme enregistrée en base.
  CalendarDate dateAt(int number) {
    final date = dateOf(number);
    return (year: date.year, monthId: date.entry.id, day: date.day);
  }


  //////////////////////////////////////////////////////
  //              HEURES ET ÉVÈNEMENTS                //
  //////////////////////////////////////////////////////

  /// Nombre de minutes dans un jour.
  int get minutesPerDay => settings.hoursPerDay * settings.minutesPerHour;

  /// [time] en minutes depuis minuit. Si les jours ou les heures ont été
  /// raccourcis depuis, on prend la dernière heure (ou minute) possible.
  int minuteOf(EventTime time) =>
      math.min(time.hour, settings.hoursPerDay - 1) * settings.minutesPerHour +
      math.min(time.minute, settings.minutesPerHour - 1);

  /// « 8 h », « 8 h 05 » : l'heure à [minute] minutes après minuit.
  String timeLabel(int minute) {
    final int hours = minute ~/ settings.minutesPerHour;
    final int minutes = minute % settings.minutesPerHour;
    // Autant de chiffres que la plus grande minute (05, ou 005 s'il y a
    // plus de 100 minutes dans une heure)
    final int digits = '${settings.minutesPerHour - 1}'.length;
    return minutes == 0 ? '$hours h' : '$hours h ${'$minutes'.padLeft(digits, '0')}';
  }

  /// La place de [event] dans le temps (voir EventSpan). S'il finit avant
  /// d'avoir commencé (les mois ont été déplacés depuis), il ne dure que
  /// son premier jour.
  EventSpan spanOf(CalendarEvent event) {
    final int firstDay = dayNumberOfDate(event.start);
    int lastDay = math.max(firstDay, dayNumberOfDate(event.end));
    int from = 0;
    int to = minutesPerDay;
    if (!event.isAllDay) {
      from = minuteOf(event.startTime!);
      to = minuteOf(event.endTime!);
      if (lastDay == firstDay) {
        to = math.max(from, to);
      } else if (to == 0) {
        // Finit à minuit pile : la veille au soir, pas un jour de plus
        lastDay--;
        to = minutesPerDay;
      }
    }
    return EventSpan(
      event: event,
      firstDay: firstDay,
      lastDay: lastDay,
      from: from,
      to: to,
    );
  }


  //////////////////////////////////////////////////////
  //                   RÉPÉTITION                     //
  //////////////////////////////////////////////////////

  /// Les jours affichés avec le mois [month] (sa place parmi les vrais
  /// mois) : le mois, et les jours hors mois autour.
  ({int first, int last}) shownDays(int year, int month) {
    final CalendarMonth entry = months[month];
    final outside = outsideDaysAround(month);
    return (
      first: dayNumberOf(outside.before.firstOrNull ?? entry, year, 1),
      last: outside.after.isEmpty
          ? dayNumberOf(entry, year, lengthOf(entry, year))
          : dayNumberOf(outside.after.last, year, 1),
    );
  }

  /// Le premier et le dernier jour de l'année [year].
  ({int first, int last}) yearDays(int year) =>
      (first: _firstDayOfYear(year), last: _firstDayOfYear(year + 1) - 1);

  /// Toutes les fois où [event] a lieu entre les jours [first] et [last].
  List<EventSpan> occurrencesOf(CalendarEvent event, int first, int last) {
    if (event.isBirth) return occurrencesOfLife(lifeOf(event), first, last);
    final EventSpan span = spanOf(event);
    final Set<int> skipped = _skippedDays(event);
    // Une fois commencée avant [first] peut durer jusqu'à lui
    final int from = first - (span.lastDay - span.firstDay);
    final int to = math.min(last, _lastStart(event) ?? last);
    return [
      for (final int day in _starts(event, from: from, to: to))
        if (!skipped.contains(day)) span.movedTo(day),
    ];
  }

  /// Reste-t-il au moins une fois où [event] a lieu ? (Toutes ont pu être
  /// supprimées une à une.)
  bool hasOccurrence(CalendarEvent event) {
    if (event.repeat.always) return true; // toutes les années d'avant
    final Set<int> skipped = _skippedDays(event);
    return _starts(event, to: _lastStart(event)).any((day) => !skipped.contains(day));
  }

  /// Les numéros des jours enlevés de la répétition. (On ignore ceux d'un
  /// mois supprimé depuis.)
  Set<int> _skippedDays(CalendarEvent event) => {
        for (final CalendarDate date in event.skipped)
          if (settings.months.any((month) => month.id == date.monthId)) dayNumberOfDate(date),
      };

  /// Le dernier jour où [event] peut recommencer (null : pas de fin).
  int? _lastStart(CalendarEvent event) {
    final EventRepeat repeat = event.repeat;
    if (repeat.until != null) return dayNumberOfDate(repeat.until!);
    if (repeat.count != null) return _starts(event).take(repeat.count!).last;
    return null;
  }

  /// Les jours où commence [event], dans l'ordre, du jour [from] (null : la
  /// première fois) au jour [to] (null : sans fin ! à ne lire qu'en partie).
  /// Ne regarde ni la fin de la répétition, ni les fois enlevées.
  /// « Depuis toujours » : commence même avant la date de l'évènement.
  Iterable<int> _starts(CalendarEvent event, {int? from, int? to}) sync* {
    final EventRepeat repeat = event.repeat;
    final int start = dayNumberOfDate(event.start);
    final int begin = repeat.always ? from ?? start : math.max(start, from ?? start);
    bool isPast(int day) => to != null && day > to;

    switch (repeat.unit) {
      case RepeatUnit.day:
        // La première fois à partir de [begin], puis de [every] en [every]
        final int turns = ((begin - start) / repeat.every).ceil();
        for (int day = start + turns * repeat.every; !isPast(day); day += repeat.every) {
          yield day;
        }

      case RepeatUnit.week:
        final origin = weekOf(start);
        if (origin.weekday == null) {
          // (Jour hors mois sans jour de la semaine : une seule fois)
          if (start >= begin && !isPast(start)) yield start;
          return;
        }
        final Set<int> weekdays = {origin.weekday!, ...repeat.weekdays};
        int day = begin;
        while (!isPast(day)) {
          final place = weekOf(day);
          final int turn = (place.week - origin.week) % repeat.every;
          if (turn == 0) {
            if (weekdays.contains(place.weekday)) yield day;
            day++;
          } else {
            // Pas la bonne semaine : on avance d'un coup, sans risquer de
            // dépasser la prochaine bonne (une semaine a au moins un jour)
            day += math.max(1, repeat.every - turn - 1);
          }
        }

      case RepeatUnit.month:
      case RepeatUnit.year:
        final origin = dateOf(start);
        // (Un jour hors mois n'a lieu qu'une fois par an)
        final bool monthly = repeat.unit == RepeatUnit.month && origin.entry.isMonth;
        final int perYear = monthly ? months.length : 1;
        // Place du début, en comptant les mois (ou les années) sans arrêt
        final int first =
            origin.year * perYear + (monthly ? months.indexOf(origin.entry) : 0);
        // On démarre au début de l'année de [begin] (« depuis toujours » :
        // elle peut être avant celle du début, le nombre est négatif)
        int turns = (dateOf(begin).year * perYear - first) ~/ repeat.every;
        if (!repeat.always) turns = math.max(0, turns);
        for (int place = first + turns * repeat.every;; place += repeat.every) {
          final int year = _divide(place, perYear);
          final CalendarMonth entry = monthly ? months[place % perYear] : origin.entry;
          // Le 31 d'un mois de 30 jours : son dernier jour
          final int day =
              dayNumberOf(entry, year, math.min(event.start.day, lengthOf(entry, year)));
          if (isPast(day)) return;
          if (day >= begin) yield day;
        }
    }
  }

  /// La fois [span] d'un évènement et toutes les suivantes, détachées des
  /// précédentes : un nouvel évènement (sans ID), qui commence là. (Même si
  /// l'ancien existait « depuis toujours ».)
  CalendarEvent startingAt(EventSpan span) {
    final CalendarEvent event = span.event;
    final EventRepeat repeat = event.repeat;
    final int start = dayNumberOfDate(event.start);
    final int length = math.max(0, dayNumberOfDate(event.end) - start);
    final int? weekday = weekOf(start).weekday;
    return event.copyWithRepeat(
      EventRepeat(
        unit: repeat.unit,
        every: repeat.every,
        // Le jour du début n'est plus le même : on garde l'ancien
        weekdays: {...repeat.weekdays, ?weekday},
        until: repeat.until,
        // Les fois déjà passées ne comptent plus
        count: repeat.count == null
            ? null
            : repeat.count! - _starts(event, to: span.firstDay - 1).length,
      ),
      id: '',
      start: dateAt(span.firstDay),
      end: dateAt(span.firstDay + length),
    );
  }

  /// L'évènement de [span], sans cette fois-là ([withNext] : ni les
  /// suivantes).
  CalendarEvent without(EventSpan span, {required bool withNext}) {
    final CalendarEvent event = span.event;
    final EventRepeat repeat = event.repeat;
    if (!withNext) {
      return event.copyWithRepeat(repeat, skipped: [...event.skipped, dateAt(span.firstDay)]);
    }
    return event.copyWithRepeat(EventRepeat(
      unit: repeat.unit,
      every: repeat.every,
      weekdays: repeat.weekdays,
      until: dateAt(span.firstDay - 1), // s'arrête la veille
      always: repeat.always,
    ));
  }

  /// La répétition de [event] en mots : « Toutes les 2 semaines : Lundi,
  /// Jeudi (10 fois) ».
  String repeatLabel(CalendarEvent event) {
    final EventRepeat repeat = event.repeat;
    final int every = repeat.every;
    String label = switch (repeat.unit) {
      RepeatUnit.day => every == 1 ? 'Chaque jour' : 'Tous les $every jours',
      RepeatUnit.week => every == 1 ? 'Chaque semaine' : 'Toutes les $every semaines',
      RepeatUnit.month => every == 1 ? 'Chaque mois' : 'Tous les $every mois',
      RepeatUnit.year => every == 1 ? 'Chaque année' : 'Tous les $every ans',
    };
    if (repeat.unit == RepeatUnit.week) {
      final int? first = weekOf(dayNumberOfDate(event.start)).weekday;
      label += ' : ${[
        for (int i = 0; i < settings.weekdays.length; i++)
          if (i == first || repeat.weekdays.contains(i)) settings.weekdays[i].name,
      ].join(', ')}';
    }
    if (repeat.always) label += ', depuis toujours';
    if (repeat.until != null) {
      label += ' (fin : ${dateLabel(dayNumberOfDate(repeat.until!))})';
    } else if (repeat.count != null) {
      label += ' (${repeat.count} fois)';
    }
    return label;
  }


  //////////////////////////////////////////////////////
  //         NAISSANCE, ANNIVERSAIRES, MORT           //
  //////////////////////////////////////////////////////

  /// La naissance et la mort de [event] : deux moments, à minuit.
  EventLife lifeOf(CalendarEvent event) {
    EventSpan momentOf(CalendarDate date) {
      final int day = dayNumberOfDate(date);
      return EventSpan(event: event, firstDay: day, lastDay: day, from: 0, to: 0);
    }

    final CalendarDate? death = event.death;
    return (birth: momentOf(event.start), death: death == null ? null : momentOf(death));
  }

  /// Ce qu'on montre de [life] entre les jours [first] et [last] : la
  /// naissance, un anniversaire par an avec l'âge, puis la mort. Le jour de
  /// la mort et après, plus d'anniversaire.
  ///
  /// Les anniversaires suivent CE calendrier, même si la naissance a été
  /// écrite dans un autre (voir RelatedCalendar.lifeOf) : l'âge se compte
  /// donc avec ses années à lui.
  List<EventSpan> occurrencesOfLife(EventLife life, int first, int last) {
    final EventSpan birth = life.birth;
    final EventSpan? death = life.death;
    final CalendarEvent event = birth.event;
    final born = dateOf(birth.firstDay);
    bool isShown(int day) => day >= first && day <= last;

    final List<EventSpan> result = [];
    if (isShown(birth.firstDay)) result.add(birth.titled('Naissance de ${event.name}'));
    final int lastYear = dateOf(last).year;
    for (int year = math.max(born.year + 1, dateOf(first).year); year <= lastYear; year++) {
      // Né un 29 février : le dernier jour du mois les autres années
      final int day =
          dayNumberOf(born.entry, year, math.min(born.day, lengthOf(born.entry, year)));
      if (!isShown(day) || (death != null && day >= death.firstDay)) continue;
      final int age = year - born.year;
      result.add(EventSpan(
        event: event,
        title: '${event.name} ($age ${age == 1 ? 'an' : 'ans'})',
        firstDay: day,
        lastDay: day,
        from: 0,
        to: 0,
      ));
    }
    if (death != null && isShown(death.firstDay)) {
      result.add(death.titled('Mort de ${event.name}'));
    }
    return result;
  }


  //////////////////////////////////////////////////////
  //                NOM DES ANNÉES                    //
  //////////////////////////////////////////////////////

  /// Le nom d'une année : « an 312 apr. J.-C. », « an 5 av. J.-C. », ou
  /// juste « an 312 » s'il n'y a pas d'ère.
  String yearLabel(int year) {
    // Avant l'an 1 : on compte à rebours, sans an 0
    if (year < 1) {
      final String name = settings.nameBeforeYearOne;
      return 'an ${1 - year} ${name.isEmpty ? "avant l'an 1" : name}';
    }
    // L'ère : la dernière qui a déjà commencé
    CalendarEra? current;
    for (final CalendarEra era in settings.eras) {
      if (era.startYear <= year && (current == null || era.startYear > current.startYear)) {
        current = era;
      }
    }
    return current == null ? 'an $year' : 'an $year ${current.name}';
  }
}
