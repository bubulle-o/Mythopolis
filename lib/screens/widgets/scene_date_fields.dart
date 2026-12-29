import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/screens/widgets/pick_day_button.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//             CHAMPS D'UNE DATE DE SCÈNE           //
//////////////////////////////////////////////////////

/// Les champs d'une date qui peut être incomplète : jour, mois, année,
/// heure, et la case « avant l'an 1 ». Seule l'année est obligatoire. Le
/// jour attend un mois, et l'heure attend un jour (grisés sinon).
/// [onChanged] reçoit null si la date n'est pas correcte ; un message le
/// dit.
/// À gauche, une icône ouvre le calendrier pour y choisir un jour précis.
class SceneDateFields extends StatefulWidget {
  final String calendarId;
  final CalendarMath calendarMath;

  /// La date au départ (null : champs vides).
  final SceneDate? initial;

  /// Champs encore vides : la date où ouvrir le calendrier (pour une fin, le
  /// début). null : au dernier mois consulté.
  final SceneDate? near;
  final ValueChanged<SceneDate?> onChanged;

  const SceneDateFields({
    super.key,
    required this.calendarId,
    required this.calendarMath,
    required this.initial,
    this.near,
    required this.onChanged,
  });

  @override
  State<SceneDateFields> createState() => _SceneDateFieldsState();
}

class _SceneDateFieldsState extends State<SceneDateFields> {
  CalendarSettings get _settings => widget.calendarMath.settings;

  late CalendarMonth? _month =
      _settings.months.where((month) => month.id == widget.initial?.monthId).firstOrNull;
  late final TextEditingController _day = _field(widget.initial?.day);
  // L'année 0 des calculs est « l'an 1 avant »
  late bool _before = (widget.initial?.year ?? 1) < 1;
  late final TextEditingController _year =
      _field(_before ? 1 - widget.initial!.year : widget.initial?.year);
  late final TextEditingController _hour = _field(widget.initial?.time?.hour);
  late final TextEditingController _minute = _field(widget.initial?.time?.minute);

  /// Augmente quand le calendrier remplit les champs : le menu des mois est
  /// alors refait (sinon, il garderait son ancien mois).
  int _fillCount = 0;

  /// Ce qui ne va pas (null : rien, ou l'année n'est pas encore écrite).
  String? _problem;

  static TextEditingController _field(int? value) =>
      TextEditingController(text: value?.toString() ?? '');

  /// L'heure ne se remplit qu'avec un jour. (Un jour hors mois en est un.)
  bool get _canHaveTime => _month != null && (!_month!.isMonth || _day.text.isNotEmpty);

  @override
  void dispose() {
    for (final controller in [_day, _year, _hour, _minute]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Un champ a changé : relit la date et prévient la fenêtre.
  void _update() {
    setState(() => _problem = null);
    widget.onChanged(_readDate());
  }

  /// La date écrite (null si elle n'est pas correcte : voir [_problem]).
  SceneDate? _readDate() {
    final int? typedYear = int.tryParse(_year.text);
    if (typedYear == null) return null; // pas encore d'année
    if (typedYear < 1) return _refuse("L'année commence à 1.");
    final int year = _before ? 1 - typedYear : typedYear;

    final CalendarMonth? month = _month;
    if (month == null) return (year: year, monthId: null, day: null, time: null);

    // Un jour hors mois n'a qu'un jour : le 1
    final int? day = month.isMonth ? int.tryParse(_day.text) : 1;
    if (day == null) return (year: year, monthId: month.id, day: null, time: null);
    final int length = widget.calendarMath.lengthOf(month, year);
    if (day < 1 || day > length) {
      return _refuse('Cette année-là, ${month.name} va du 1 au $length.');
    }

    EventTime? time;
    if (_hour.text.isNotEmpty || _minute.text.isNotEmpty) {
      final int hour = int.tryParse(_hour.text) ?? -1; // des minutes sans heure
      final int minute = int.tryParse(_minute.text) ?? 0;
      if (hour < 0 || hour >= _settings.hoursPerDay || minute >= _settings.minutesPerHour) {
        return _refuse('Les heures vont de 0 à ${_settings.hoursPerDay - 1}, '
            'les minutes de 0 à ${_settings.minutesPerHour - 1}.');
      }
      time = (hour: hour, minute: minute);
    }
    return (year: year, monthId: month.id, day: day, time: time);
  }

  /// Où ouvrir le calendrier : à l'année et au mois écrits ; sans année
  /// correcte, à ceux de [SceneDateFields.near].
  ({int year, int? monthId})? get _openAt {
    final int typedYear = int.tryParse(_year.text) ?? 0;
    if (typedYear < 1) {
      final SceneDate? near = widget.near;
      return near == null ? null : (year: near.year, monthId: near.monthId);
    }
    return (year: _before ? 1 - typedYear : typedYear, monthId: _month?.id);
  }

  /// Un jour a été choisi dans le calendrier : remplit les champs. L'heure
  /// déjà écrite reste.
  void _fill(CalendarDate date) {
    _day.text = '${date.day}';
    _month = _settings.months.firstWhere((month) => month.id == date.monthId);
    _before = date.year < 1;
    _year.text = '${_before ? 1 - date.year : date.year}';
    _fillCount++;
    _update();
  }

  SceneDate? _refuse(String problem) {
    _problem = problem;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final String nameBefore = _settings.nameBeforeYearOne;
    void setBefore(bool? checked) {
      _before = checked!;
      _update();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 12,
          children: [
            PickDayButton(
              calendarId: widget.calendarId,
              from: _openAt,
              onPicked: _fill,
            ),
            _buildNumber(_day, label: 'Jour', enabled: _month?.isMonth ?? false),
            Expanded(
              child: DropdownButtonFormField<CalendarMonth?>(
                key: ValueKey(_fillCount),
                initialValue: _month,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Mois'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('—')),
                  for (final CalendarMonth month in _settings.months)
                    DropdownMenuItem(value: month, child: Text(month.name)),
                ],
                onChanged: (month) {
                  _month = month;
                  _update();
                },
              ),
            ),
            _buildNumber(_year, label: 'An *', width: 72, digits: 5),
          ],
        ),
        const SizedBox(height: 4),
        // L'heure, et « avant l'an 1 » ; trop étroit : l'un sous l'autre
        Wrap(
          spacing: 24,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _buildNumber(_hour, label: 'Heure', enabled: _canHaveTime),
                const Padding(padding: EdgeInsets.all(8), child: Text('h')),
                _buildNumber(_minute, label: 'Min.', enabled: _canHaveTime),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(value: _before, onChanged: setBefore),
                Text("avant l'an 1${nameBefore.isEmpty ? '' : ' ($nameBefore)'}"),
              ],
            ),
          ],
        ),
        if (_problem != null)
          Text(_problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    );
  }

  /// Un champ de nombre.
  Widget _buildNumber(
    TextEditingController controller, {
    required String label,
    bool enabled = true,
    double width = 56,
    int digits = 3,
  }) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        enabled: enabled,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(digits),
        ],
        onChanged: (_) => _update(),
      ),
    );
  }
}
