import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/widgets/event_dots.dart';
import 'package:mythopolis/screens/widgets/month_card_frame.dart';
import 'package:mythopolis/screens/widgets/month_look.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//                   VUE ANNÉE                      //
//////////////////////////////////////////////////////

/// Toute une année d'un calendrier : une petite carte par mois, plusieurs
/// côte à côte selon la largeur de l'écran. Une carte : un bandeau de la
/// couleur du mois avec son nom, puis ses jours sur le marbre, dans un
/// cadre doré (voir MonthCardFrame). Un clic sur un mois appelle
/// [onMonthTap] avec sa place parmi les vrais mois (voir CalendarMath).
///
/// Les jours hors mois sont écrits en or sous le mois qui les précède.
///
/// Sous chaque jour, un point par évènement, de sa couleur (voir EventDots).
class CalendarYearView extends StatelessWidget {
  final CalendarMath calendarMath;
  final int year;

  /// Les évènements et les scènes de l'année, dans l'ordre d'affichage.
  final List<EventSpan> events;

  /// Les couleurs des évènements de chaque jour (clé : numéro du jour, voir
  /// CalendarMath). Un évènement de plusieurs jours y est chaque jour.
  late final Map<int, List<int>> _colorsByDay = _sortByDay();

  final ValueChanged<int> onMonthTap;

  /// Couleur dorée des jours hors mois.
  final Color gold;

  CalendarYearView({
    super.key,
    required this.calendarMath,
    required this.year,
    required this.events,
    required this.onMonthTap,
    required this.gold,
  });

  /// Taille d'une case de jour : hauteur (le numéro, puis les points), et
  /// largeur minimale (4 chiffres tiennent dedans grâce au texte rétréci).
  /// Et hauteur de la ligne des initiales.
  static const double _dayHeight = 36;
  static const double _minDayWidth = 26;
  static const double _weekdaysHeight = 24;

  /// Largeur minimale d'un mois, et écart entre deux mois.
  static const double _minMonthWidth = 230;
  static const double _gap = 16;

  /// Les traits entre les jours : très discrets.
  static final BorderSide _line = BorderSide(color: Colors.white.withValues(alpha: 0.07));

  Map<int, List<int>> _sortByDay() {
    final days = calendarMath.yearDays(year);
    final Map<int, List<int>> result = {};
    for (final EventSpan span in events) {
      // (Il a pu commencer avant cette année, ou finir après)
      final int last = math.min(days.last, span.lastDay);
      for (int day = math.max(days.first, span.firstDay); day <= last; day++) {
        (result[day] ??= []).add(span.event.color);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final int monthCount = calendarMath.months.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Combien de mois tiennent côte à côte (au moins un). Une longue
        // semaine demande des mois plus larges.
        final double monthWidth = math.max(
          _minMonthWidth,
          calendarMath.settings.weekdays.length * _minDayWidth,
        );
        final int perRow =
            math.max(1, ((constraints.maxWidth + _gap) / (monthWidth + _gap)).floor());

        // Construit rangée par rangée : une année peut avoir 100 mois
        return ListView.builder(
          key: ValueKey(year), // autre année : on repart du haut
          itemCount: (monthCount / perRow).ceil(),
          itemBuilder: (context, row) => Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            // Toutes les cartes de la rangée ont la hauteur de la plus haute
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int column = 0; column < perRow; column++) ...[
                    if (column > 0) const SizedBox(width: _gap),
                    Expanded(
                      // Dernière rangée pas pleine : places vides
                      child: row * perRow + column < monthCount
                          ? _buildMonth(row * perRow + column)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// La carte d'un mois : bandeau, initiales des jours, semaines, jours
  /// hors mois.
  Widget _buildMonth(int index) {
    final CalendarMonth month = calendarMath.months[index];
    final outside = calendarMath.outsideDaysAround(index);
    final MonthLook look = MonthLook(month);
    return MonthCardFrame(
      bandColor: look.color,
      onBandColor: look.textColor,
      onTap: () => onMonthTap(index),
      title: Text(
        month.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: look.textColor, fontSize: 20, fontFamily: kTitleFont),
      ),
      child: Column(
        children: [
          for (final CalendarMonth day in outside.before) _buildOutsideDay(day),
          _buildWeekdays(),
          ..._buildWeeks(month),
          for (final CalendarMonth day in outside.after) _buildOutsideDay(day),
        ],
      ),
    );
  }

  /// Une ligne de cases, avec un trait discret en bas ([hasLine]) et entre
  /// les cases.
  Widget _buildRow(List<Widget> cells, {double height = _dayHeight, bool hasLine = true}) {
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < cells.length; i++)
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    right: hasLine && i < cells.length - 1 ? _line : BorderSide.none,
                    bottom: hasLine ? _line : BorderSide.none,
                  ),
                ),
                child: Center(child: cells[i]),
              ),
            ),
        ],
      ),
    );
  }

  /// La première ligne : l'initiale de chaque jour de la semaine.
  Widget _buildWeekdays() {
    return _buildRow(
      height: _weekdaysHeight,
      hasLine: false,
      [
        for (final CalendarWeekday day in calendarMath.settings.weekdays)
          Text(
            day.name.characters.take(1).toString(),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
      ],
    );
  }

  /// Les semaines de [month] : une ligne de numéros par semaine, avec des
  /// cases vides avant le 1 et après la fin.
  List<Widget> _buildWeeks(CalendarMonth month) {
    final int columns = calendarMath.settings.weekdays.length;
    final int length = calendarMath.lengthOf(month, year);
    final int first = calendarMath.firstWeekdayOf(month, year); // cases vides avant le 1
    final int weeks = ((first + length) / columns).ceil();
    final int firstNumber = calendarMath.dayNumberOf(month, year, 1);

    // Le numéro du jour, toujours à la même hauteur, et ses points dessous
    Widget cell(int day) => day < 1 || day > length
        ? const SizedBox.shrink()
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 16,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$day', style: const TextStyle(fontSize: 12)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: EventDots(_colorsByDay[firstNumber + day - 1] ?? const []),
              ),
            ],
          );
    return [
      for (int week = 0; week < weeks; week++)
        _buildRow([
          for (int column = 0; column < columns; column++)
            cell(week * columns + column - first + 1),
        ]),
    ];
  }

  /// Un jour hors mois : « ☆ Fête du Feu », et ses points à la suite.
  Widget _buildOutsideDay(CalendarMonth day) {
    final List<int> colors =
        _colorsByDay[calendarMath.dayNumberOf(day, year, 1)] ?? const [];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.star_outline, size: 14, color: gold),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              day.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: gold),
            ),
          ),
          if (colors.isNotEmpty) ...[
            const SizedBox(width: 6),
            SizedBox(width: 36, child: EventDots(colors)),
          ],
        ],
      ),
    );
  }
}
