import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/widgets/pick_day_button.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//               CHAMPS D'UNE DATE                  //
//////////////////////////////////////////////////////

/// Les champs d'une date : jour, mois, année, et la case « avant l'an 1 »
/// (à côté s'il y a la place, sinon dessous). [onChanged] reçoit null si la
/// date n'existe pas (ex. 31 février) ; un message le dit.
class CalendarDateFields extends StatefulWidget {
  final CalendarMath calendarMath;

  /// La date au départ (null : le tout premier jour de l'an 1).
  final CalendarDate? initial;

  /// true : on peut aussi choisir un jour hors mois.
  final bool withOutsideDays;

  /// false : juste le jour et le mois (évènement « depuis toujours »).
  /// L'année reste celle de [initial] ; si le jour n'y existe pas (29
  /// février), on prend la prochaine année où il existe.
  final bool withYear;

  /// L'ID du calendrier : une icône, à gauche, l'ouvre pour y choisir le
  /// jour.
  final String calendarId;

  final ValueChanged<CalendarDate?> onChanged;

  const CalendarDateFields({
    super.key,
    required this.calendarMath,
    this.initial,
    this.withOutsideDays = false,
    this.withYear = true,
    required this.calendarId,
    required this.onChanged,
  });

  @override
  State<CalendarDateFields> createState() => _CalendarDateFieldsState();
}

class _CalendarDateFieldsState extends State<CalendarDateFields> {
  /// Les mois du menu.
  late final List<CalendarMonth> _months = widget.withOutsideDays
      ? widget.calendarMath.settings.months
      : widget.calendarMath.months;

  late final TextEditingController _day =
      TextEditingController(text: '${widget.initial?.day ?? 1}');
  late CalendarMonth _month = _months.firstWhere(
    (month) => month.id == widget.initial?.monthId,
    orElse: () => widget.calendarMath.months.first,
  );
  // L'année 0 des calculs est « l'an 1 avant »
  late bool _before = (widget.initial?.year ?? 1) < 1;
  late final TextEditingController _year = TextEditingController(
      text: '${_before ? 1 - widget.initial!.year : widget.initial?.year ?? 1}');

  /// Ce qui ne va pas (null : la date existe).
  String? _problem;

  @override
  void dispose() {
    _day.dispose();
    _year.dispose();
    super.dispose();
  }

  /// Un champ a changé : vérifie la date et prévient la fenêtre.
  void _update() {
    final int day = int.tryParse(_day.text) ?? 0;
    final int typedYear = int.tryParse(_year.text) ?? 0;
    int year = _before ? 1 - typedYear : typedYear;
    // Sans année : le jour en plus des années bissextiles est permis. On
    // cherche une année qui l'a (au plus loin 10 000 ans après)
    if (!widget.withYear && day == _month.days + 1 && _month.hasLeapDay) {
      for (int next = year; next < year + 10000; next++) {
        if (widget.calendarMath.isLeapYear(next)) {
          year = next;
          break;
        }
      }
    }
    final int length = widget.calendarMath.lengthOf(_month, year);
    setState(() {
      if (typedYear < 1) {
        _problem = "L'année commence à 1.";
      } else if (day < 1 || day > length) {
        _problem = _month.isMonth
            ? '${widget.withYear ? 'Cette année-là, ' : ''}${_month.name} va du 1 au $length.'
            : '« ${_month.name} » ne dure qu\'un jour : le 1.';
      } else {
        _problem = null;
      }
    });
    widget.onChanged(_problem == null ? (year: year, monthId: _month.id, day: day) : null);
  }

  /// L'année et le mois écrits (null : pas d'année correcte).
  ({int year, int? monthId})? get _writtenMonth {
    final int typedYear = int.tryParse(_year.text) ?? 0;
    if (typedYear < 1) return null;
    return (year: _before ? 1 - typedYear : typedYear, monthId: _month.id);
  }

  /// Un jour a été choisi dans le calendrier : remplit les champs.
  void _fill(CalendarDate date) {
    _day.text = '${date.day}';
    _month = _months.firstWhere((month) => month.id == date.monthId);
    _before = date.year < 1;
    _year.text = '${_before ? 1 - date.year : date.year}';
    _update();
  }

  @override
  Widget build(BuildContext context) {
    final String nameBefore = widget.calendarMath.settings.nameBeforeYearOne;
    final String beforeLabel = "avant l'an 1${nameBefore.isEmpty ? '' : ' ($nameBefore)'}";
    void setBefore(bool? checked) {
      _before = checked!;
      _update();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool wide = constraints.maxWidth >= 480;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PickDayButton(
                  calendarId: widget.calendarId,
                  from: _writtenMonth,
                  withOutsideDays: widget.withOutsideDays,
                  onPicked: _fill,
                ),
                const SizedBox(width: 4),
                _buildNumber(_day),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<CalendarMonth>(
                    value: _month,
                    isExpanded: true,
                    items: [
                      for (final CalendarMonth month in _months)
                        DropdownMenuItem(value: month, child: Text(month.name)),
                    ],
                    onChanged: (month) {
                      _month = month!;
                      if (!_month.isMonth) _day.text = '1'; // un seul jour
                      _update();
                    },
                  ),
                ),
                if (widget.withYear) ...[
                  const SizedBox(width: 12),
                  const Text('an'),
                  const SizedBox(width: 8),
                  _buildNumber(_year),
                ],
                if (widget.withYear && wide) ...[
                  const SizedBox(width: 12),
                  Checkbox(value: _before, onChanged: setBefore),
                  Text(beforeLabel),
                ],
              ],
            ),
            if (widget.withYear && !wide)
              CheckboxListTile(
                value: _before,
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(beforeLabel),
                onChanged: setBefore,
              ),
            if (_problem != null)
              Text(_problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        );
      },
    );
  }

  /// Un champ de nombre (jour ou année).
  Widget _buildNumber(TextEditingController controller) {
    return SizedBox(
      width: 64,
      child: TextField(
        controller: controller,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        onChanged: (_) => _update(),
      ),
    );
  }
}
