import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//               DATES DES SCÈNES                   //
//////////////////////////////////////////////////////

/// Les calculs d'un calendrier pour les dates de scènes, qui peuvent être
/// incomplètes (voir SceneDate).
extension SceneDates on CalendarMath {
  /// Le mois (ou jour hors mois) [id].
  CalendarMonth _monthOf(int id) =>
      settings.months.firstWhere((month) => month.id == id, orElse: () => months.first);

  /// Entre quand et quand se trouve [date], en minutes depuis l'an 1 :
  /// toute l'année, tout le mois, tout le jour, ou juste la minute, selon ce
  /// qui est précisé. ([to] est la première minute d'après.)
  ({int from, int to}) windowOf(SceneDate date) {
    final int? monthId = date.monthId;
    if (monthId == null) {
      final CalendarMonth first = settings.months.first;
      return (
        from: dayNumberOf(first, date.year, 1) * minutesPerDay,
        to: dayNumberOf(first, date.year + 1, 1) * minutesPerDay,
      );
    }
    final int? day = date.day;
    if (day == null) {
      final CalendarMonth month = _monthOf(monthId);
      final int start = dayNumberOf(month, date.year, 1);
      return (
        from: start * minutesPerDay,
        to: (start + lengthOf(month, date.year)) * minutesPerDay,
      );
    }
    final int start =
        dayNumberOfDate((year: date.year, monthId: monthId, day: day)) * minutesPerDay;
    final time = date.time;
    if (time == null) return (from: start, to: start + minutesPerDay);
    final int minute = start + minuteOf(time);
    return (from: minute, to: minute + 1);
  }

  /// [date] en toutes lettres : « an 3 », « Janvier, an 3 »,
  /// « 12 Janvier, an 3 », « 12 Janvier, an 3, 8 h 05 ».
  String sceneDateLabel(SceneDate date) {
    final String year = yearLabel(date.year);
    final int? monthId = date.monthId;
    if (monthId == null) return year;
    final CalendarMonth month = _monthOf(monthId);
    final String day = date.day == null || !month.isMonth ? '' : '${date.day} ';
    final time = date.time;
    return '$day${month.name}, $year${time == null ? '' : ', ${timeLabel(minuteOf(time))}'}';
  }

  /// L'âge, à la date [date], de quelqu'un né le jour numéro [birthDay] :
  /// « 24 ans ». Date incomplète : du plus jeune au plus vieux possible,
  /// « 24 ou 25 ans ». null : pas encore né.
  String? ageLabel(int birthDay, SceneDate date) {
    final window = windowOf(date);
    final int youngest = _ageOn(birthDay, (window.from / minutesPerDay).floor());
    final int oldest = _ageOn(birthDay, ((window.to - 1) / minutesPerDay).floor());
    if (oldest < 0) return null;
    final String unit = oldest < 2 ? 'an' : 'ans';
    return youngest == oldest || oldest == 0
        ? '$oldest $unit'
        : '${youngest < 0 ? 0 : youngest} ou $oldest $unit';
  }

  /// Le nombre d'anniversaires passés le jour [day] (négatif : pas né).
  int _ageOn(int birthDay, int day) {
    if (day < birthDay) return -1;
    final born = dateOf(birthDay);
    final int year = dateOf(day).year;
    // Né un 29 février : le dernier jour du mois les autres années
    final int length = lengthOf(born.entry, year);
    final int birthday =
        dayNumberOf(born.entry, year, born.day > length ? length : born.day);
    return year - born.year - (day < birthday ? 1 : 0);
  }

  /// [date] (de ce calendrier), écrite dans le calendrier associé [other],
  /// aussi précise qu'avant. Un mois ou une année ne tombe pas juste d'un
  /// calendrier à l'autre : on prend celui qui contient son MILIEU.
  SceneDate convertTo(RelatedCalendar other, SceneDate date) {
    final CalendarMath there = other.calendarMath;
    final window = windowOf(date);
    // Avec une heure : elle, exactement. Sinon : le milieu.
    final num here = date.time != null ? window.from : (window.from + window.to) / 2;
    // Une heure dure pareil partout, mais pas forcément autant de minutes
    final int minutes = ((here / settings.minutesPerHour + other.offsetHours) *
            there.settings.minutesPerHour)
        .round();
    final int dayNumber = (minutes / there.minutesPerDay).floor();
    final found = there.dateOf(dayNumber);
    final int minute = minutes - dayNumber * there.minutesPerDay;
    return (
      year: found.year,
      monthId: date.monthId == null ? null : found.entry.id,
      day: date.day == null ? null : found.day,
      time: date.time == null
          ? null
          : (
              hour: minute ~/ there.settings.minutesPerHour,
              minute: minute % there.settings.minutesPerHour,
            ),
    );
  }
}
