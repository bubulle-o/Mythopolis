import 'package:flutter_test/flutter_test.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/utils/calendar_math.dart';

/// Les calculs de dates.
void main() {
  /// Le vrai calendrier : celui créé quand on ne change aucune option.
  final CalendarMath real = CalendarMath(CalendarDefaults.settingsFor((
    name: 'Vrai monde',
    hoursPerDay: 24,
    minutesPerHour: 60,
    daysPerWeek: 7,
    monthsPerYear: 12,
    daysPerYear: 365,
  )));

  /// Un calendrier inventé : semaines de 10 jours qui recommencent à chaque
  /// mois, et une fête entre les deux mois.
  final CalendarMath invented = CalendarMath(CalendarSettings(
    hoursPerDay: 20,
    minutesPerHour: 100,
    weekdays: [for (int i = 1; i <= 10; i++) CalendarWeekday('Jour $i')],
    weekRestarts: true,
    months: [
      CalendarMonth(id: 1, name: 'Givre', days: 25),
      CalendarMonth(id: 2, name: 'Fête du Feu', days: 1, isMonth: false, hasWeekday: false),
      CalendarMonth(id: 3, name: 'Braise', days: 30),
    ],
  ));

  test('années bissextiles : 4, 100, 400', () {
    expect(real.isLeapYear(2024), isTrue);
    expect(real.isLeapYear(2023), isFalse);
    expect(real.isLeapYear(1900), isFalse);
    expect(real.isLeapYear(2000), isTrue);
    expect(real.lengthOf(real.months[1], 2024), 29);
  });

  test('le vrai calendrier tombe juste, comme celui de Dart', () {
    for (final (int year, int month, int day) in [
      (1, 1, 1), (1789, 7, 14), (2000, 2, 29), (2026, 12, 30),
    ]) {
      final int number = real.dayNumberOf(real.months[month - 1], year, day);
      expect(number, DateTime.utc(year, month, day).difference(DateTime.utc(1)).inDays);
      // Dart : lundi = 1 ; l'appli : lundi = 0
      expect(real.weekOf(number).weekday, DateTime.utc(year, month, day).weekday - 1);
    }
  });

  test('jour → date → jour, avant et après l\'an 1', () {
    for (final CalendarMath math in [real, invented]) {
      for (int number = -1500; number < 1500; number++) {
        final date = math.dateOf(number);
        expect(math.dayNumberOf(date.entry, date.year, date.day), number);
      }
    }
  });

  test('jour hors mois et semaine qui recommence', () {
    expect(invented.settings.daysPerYear, 56);
    final int feast = invented.dayNumberOf(invented.settings.months[1], 1, 1);
    expect(feast, 25);
    expect(invented.weekOf(feast).weekday, isNull); // hors de la semaine
    // Le 1er de chaque mois est un « Jour 1 »
    expect(invented.weekOf(feast + 1).weekday, 0);
    expect(invented.firstWeekdayOf(invented.months[0], 5), 0);
  });

  test('un mois raccourci : la date devient son dernier jour', () {
    expect(invented.dayNumberOfDate((year: 1, monthId: 1, day: 99)), 24);
  });
}
