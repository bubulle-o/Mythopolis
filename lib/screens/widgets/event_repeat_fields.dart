import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/widgets/calendar_date_fields.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//               RÉPÉTITION EN COURS DE CHOIX       //
//////////////////////////////////////////////////////

/// Les choix du menu « Répétition ».
enum RepeatChoice {
  week('Chaque semaine'),
  month('Chaque mois'),
  year('Chaque année'),
  custom('Personnalisé…');

  final String label;
  const RepeatChoice(this.label);
}

/// Les choix du menu « Fin de la répétition ».
enum RepeatEnd {
  never('Jamais'),
  date('À une date'),
  count('Après un nombre de fois');

  final String label;
  const RepeatEnd(this.label);
}

/// Ce qui est écrit dans les champs de la répétition, pendant qu'on les
/// remplit (voir EventRepeatFields). [result] en fait une vraie répétition.
class RepeatDraft {
  /// « Depuis toujours » : chaque année, sans début (voir EventRepeat).
  bool always;

  RepeatChoice choice;

  /// « Personnalisé » : tous les [every] [customUnit].
  RepeatUnit customUnit;
  int every;

  /// Jours de la semaine cochés en plus de celui du début.
  final Set<int> weekdays;

  RepeatEnd end = RepeatEnd.never;
  CalendarDate? until;
  int count = 10;

  /// Part de la répétition [repeat].
  RepeatDraft(EventRepeat repeat)
      : always = repeat.always,
        customUnit = repeat.unit,
        every = repeat.every,
        weekdays = {...repeat.weekdays},
        choice = repeat.every > 1
            ? RepeatChoice.custom
            : switch (repeat.unit) {
                RepeatUnit.day => RepeatChoice.custom,
                RepeatUnit.week => RepeatChoice.week,
                RepeatUnit.month => RepeatChoice.month,
                RepeatUnit.year => RepeatChoice.year,
              } {
    if (repeat.until != null) {
      end = RepeatEnd.date;
      until = repeat.until;
    } else if (repeat.count != null) {
      end = RepeatEnd.count;
      count = repeat.count!;
    }
  }

  /// Des jours, des semaines…
  RepeatUnit get unit => switch (choice) {
        RepeatChoice.week => RepeatUnit.week,
        RepeatChoice.month => RepeatUnit.month,
        RepeatChoice.year => RepeatUnit.year,
        RepeatChoice.custom => customUnit,
      };

  /// L'évènement commence maintenant un jour hors mois : il ne peut plus se
  /// répéter par semaine ou par mois, on passe à l'année.
  void leaveMonths() {
    if (choice == RepeatChoice.week || choice == RepeatChoice.month) choice = RepeatChoice.year;
    if (customUnit == RepeatUnit.week || customUnit == RepeatUnit.month) {
      customUnit = RepeatUnit.year;
    }
  }

  /// Ce qui ne va pas, si l'évènement commence le jour [startDay] (null :
  /// rien).
  String? problem(CalendarMath calendarMath, int startDay) {
    if (always) {
      return end == RepeatEnd.date && until == null
          ? "La date de fin de la répétition n'existe pas."
          : null;
    }
    if (choice == RepeatChoice.custom && every < 1) return 'La répétition va de 1 à 99.';
    if (end == RepeatEnd.count && count < 1) return 'Il faut au moins une fois.';
    if (end == RepeatEnd.date) {
      if (until == null) return "La date de fin de la répétition n'existe pas.";
      if (calendarMath.dayNumberOfDate(until!) < startDay) {
        return 'La répétition finit avant le début.';
      }
    }
    return null;
  }

  /// Coche « Depuis toujours » ([always]) ou « À une date ». Sans début, on
  /// ne peut pas compter un nombre de fois : la fin redevient « Jamais ».
  void setAlways(bool always) {
    this.always = always;
    if (always && end == RepeatEnd.count) end = RepeatEnd.never;
  }

  /// La répétition choisie.
  EventRepeat get result {
    final CalendarDate? untilDate = end == RepeatEnd.date ? until : null;
    if (always) return EventRepeat(unit: RepeatUnit.year, always: true, until: untilDate);
    return EventRepeat(
      unit: unit,
      every: choice == RepeatChoice.custom ? every : 1,
      weekdays: unit == RepeatUnit.week ? weekdays : const {},
      until: untilDate,
      count: end == RepeatEnd.count ? count : null,
    );
  }
}


//////////////////////////////////////////////////////
//               CHAMPS DE LA RÉPÉTITION            //
//////////////////////////////////////////////////////

/// La répétition, dans la fenêtre d'un évènement : tous les combien, les
/// jours (pour les semaines), et la fin. (« Depuis toujours » : c'est chaque
/// année, il ne reste que la fin.)
class EventRepeatFields extends StatelessWidget {
  final String calendarId;
  final CalendarMath calendarMath;

  /// Rempli directement par les champs ; [onChanged] prévient la fenêtre.
  final RepeatDraft draft;
  final VoidCallback onChanged;

  /// Numéro du jour où commence l'évènement.
  final int startDay;

  const EventRepeatFields({
    super.key,
    required this.calendarId,
    required this.calendarMath,
    required this.draft,
    required this.startDay,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    // Un jour hors mois n'a ni semaine ni mois
    final bool inMonth = calendarMath.dateOf(startDay).entry.isMonth;
    final String? problem = draft.problem(calendarMath, startDay);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!draft.always) _buildLine('Répétition', [
          _buildMenu(
            value: draft.choice,
            choices: {
              for (final RepeatChoice choice in RepeatChoice.values)
                if (inMonth || (choice != RepeatChoice.week && choice != RepeatChoice.month))
                  choice: choice.label,
            },
            onPicked: (choice) => draft.choice = choice,
          ),
          // Personnalisé : « tous les [2] [mois] »
          if (draft.choice == RepeatChoice.custom) ...[
            Text(draft.customUnit == RepeatUnit.week || draft.customUnit == RepeatUnit.year
                ? 'toutes les'
                : 'tous les'),
            _buildNumber(draft.every, 2, (value) => draft.every = value),
            _buildMenu(
              value: draft.customUnit,
              choices: {
                RepeatUnit.day: 'jours',
                if (inMonth) RepeatUnit.week: 'semaines',
                if (inMonth) RepeatUnit.month: 'mois',
                RepeatUnit.year: 'années',
              },
              onPicked: (unit) => draft.customUnit = unit,
            ),
          ],
        ]),
        if (!draft.always && draft.unit == RepeatUnit.week) _buildWeekdays(),
        _buildLine('Fin de la répétition', [
          _buildMenu(
            value: draft.end,
            choices: {
              for (final RepeatEnd end in RepeatEnd.values)
                if (!draft.always || end != RepeatEnd.count) end: end.label,
            },
            onPicked: (end) {
              draft.end = end;
              // Une date de départ : le début de l'évènement
              if (end == RepeatEnd.date) draft.until ??= calendarMath.dateAt(startDay);
            },
          ),
          if (draft.end == RepeatEnd.count) ...[
            _buildNumber(draft.count, 3, (value) => draft.count = value),
            const Text('fois'),
          ],
        ]),
        if (draft.end == RepeatEnd.date)
          CalendarDateFields(
            calendarMath: calendarMath,
            calendarId: calendarId,
            initial: draft.until,
            withOutsideDays: true,
            onChanged: (date) {
              draft.until = date;
              onChanged();
            },
          ),
        if (problem != null)
          Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    );
  }

  /// Un titre puis ses champs, à la ligne si l'écran est étroit.
  Widget _buildLine(String label, List<Widget> fields) => Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [Text(label), ...fields],
      );

  /// Un menu : les valeurs possibles et leur texte.
  Widget _buildMenu<T>({
    required T value,
    required Map<T, String> choices,
    required ValueChanged<T> onPicked,
  }) {
    return DropdownButton<T>(
      value: value,
      items: [
        for (final MapEntry(:key, value: label) in choices.entries)
          DropdownMenuItem(value: key, child: Text(label)),
      ],
      onChanged: (picked) {
        onPicked(picked as T);
        onChanged();
      },
    );
  }

  /// Un champ de nombre, de [digits] chiffres au plus (vide : 0, refusé par
  /// RepeatDraft.problem).
  Widget _buildNumber(int value, int digits, ValueChanged<int> onTyped) => SizedBox(
        width: 48,
        child: TextFormField(
          initialValue: '$value',
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(digits),
          ],
          onChanged: (text) {
            onTyped(int.tryParse(text) ?? 0);
            onChanged();
          },
        ),
      );

  /// Les jours de la semaine, à cocher. Celui du début l'est toujours.
  Widget _buildWeekdays() {
    final int? startWeekday = calendarMath.weekOf(startDay).weekday;
    final List<CalendarWeekday> weekdays = calendarMath.settings.weekdays;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (int i = 0; i < weekdays.length; i++)
            FilterChip(
              label: Text(weekdays[i].name),
              selected: i == startWeekday || draft.weekdays.contains(i),
              onSelected: i == startWeekday
                  ? null // grisé : c'est le jour du début
                  : (checked) {
                      checked ? draft.weekdays.add(i) : draft.weekdays.remove(i);
                      onChanged();
                    },
            ),
        ],
      ),
    );
  }
}
