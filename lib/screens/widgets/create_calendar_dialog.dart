import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//          FENÊTRE « NOUVEAU CALENDRIER »          //
//////////////////////////////////////////////////////

/// Fenêtre de création d'un calendrier : son nom et ses options de base,
/// préremplies avec celles du vrai monde.
///
/// La longueur de l'année se saisit en jours OU en semaines (petit menu à
/// côté du nombre). En bas, un résumé montre l'année obtenue, ou ce qui ne
/// va pas (« Créer » est alors grisé).
class CreateCalendarDialog extends StatefulWidget {
  const CreateCalendarDialog({super.key});

  /// Ouvre la fenêtre. Retourne le calendrier créé (null si annulé).
  static Future<Calendar?> show(BuildContext context) => showDialog<Calendar>(
        context: context,
        barrierDismissible: false, // un clic à côté ne perd pas la saisie
        builder: (context) => const CreateCalendarDialog(),
      );

  @override
  State<CreateCalendarDialog> createState() => _CreateCalendarDialogState();
}

class _CreateCalendarDialogState extends State<CreateCalendarDialog> {
  // Un contrôleur par champ, prérempli avec le vrai monde
  final TextEditingController _name = TextEditingController();
  final TextEditingController _hours =
      TextEditingController(text: '${CalendarDefaults.hoursPerDay}');
  final TextEditingController _minutes =
      TextEditingController(text: '${CalendarDefaults.minutesPerHour}');
  final TextEditingController _weekdays =
      TextEditingController(text: '${CalendarDefaults.weekdayNames.length}');
  final TextEditingController _months =
      TextEditingController(text: '${CalendarDefaults.monthNames.length}');
  final TextEditingController _year =
      TextEditingController(text: '${CalendarDefaults.daysPerYear}');

  /// L'année est-elle saisie en semaines ? (Sinon, en jours.)
  bool _yearInWeeks = false;

  /// true pendant l'enregistrement (bouton grisé : pas de double clic).
  bool _saving = false;

  @override
  void dispose() {
    for (final TextEditingController controller
        in [_name, _hours, _minutes, _weekdays, _months, _year]) {
      controller.dispose();
    }
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                     CALCULS                      //
  //////////////////////////////////////////////////////

  /// Le nombre écrit dans un champ (0 s'il est vide).
  int _numberOf(TextEditingController controller) => int.tryParse(controller.text) ?? 0;

  /// La longueur de l'année en JOURS, quelle que soit l'unité choisie.
  int get _daysPerYear =>
      _yearInWeeks ? _numberOf(_year) * _numberOf(_weekdays) : _numberOf(_year);

  /// Ce qui ne va pas dans les nombres (null si tout est bon).
  String? get _problem {
    /// Message si le nombre n'est pas entre 1 et [max].
    String? check(String label, int value, int max) =>
        value < 1 || value > max ? '$label : entre 1 et $max.' : null;

    return check('Heures par jour', _numberOf(_hours), CalendarLimits.hoursPerDay) ??
        check('Minutes par heure', _numberOf(_minutes), CalendarLimits.minutesPerHour) ??
        check('Jours par semaine', _numberOf(_weekdays), CalendarLimits.weekdays) ??
        check('Mois par an', _numberOf(_months), CalendarLimits.months) ??
        check('Jours par an', _daysPerYear, CalendarLimits.daysPerYear) ??
        (_daysPerYear < _numberOf(_months) ? 'Il faut au moins un jour par mois.' : null);
  }

  /// Résumé de l'année : « Année de 304 jours : 4 mois de 31 jours, puis
  /// 6 mois de 30 jours. »
  String get _summary {
    final int count = _numberOf(_months);
    final int days = _daysPerYear;
    final String year = 'Année de $days jour${days > 1 ? 's' : ''}';
    // Les vrais mois : pas de répartition à expliquer
    if (CalendarDefaults.hasRealMonths(count, days)) return '$year, avec les vrais mois.';

    /// « 4 mois de 31 jours »
    String group(int number, int length) =>
        '$number mois de $length jour${length > 1 ? 's' : ''}';
    final int longer = days % count; // nombre de mois qui ont un jour de plus
    final int base = days ~/ count;
    return longer == 0
        ? '$year : ${group(count, base)}.'
        : '$year : ${group(longer, base + 1)}, puis ${group(count - longer, base)}.';
  }

  /// Change l'unité de l'année, en convertissant le nombre déjà écrit.
  /// (Jours → semaines : arrondi en dessous, 365 jours → 52 semaines.)
  void _setYearUnit(bool inWeeks) {
    if (inWeeks == _yearInWeeks) return;
    final int daysPerWeek = _numberOf(_weekdays);
    setState(() {
      if (daysPerWeek > 0) {
        final int value = _numberOf(_year);
        _year.text = '${inWeeks ? value ~/ daysPerWeek : value * daysPerWeek}';
      }
      _yearInWeeks = inWeeks;
    });
  }


  //////////////////////////////////////////////////////
  //                    VALIDATION                    //
  //////////////////////////////////////////////////////

  /// « Créer » possible : nom rempli, nombres corrects, pas déjà en cours.
  bool get _canSubmit => !_saving && _name.text.trim().isNotEmpty && _problem == null;

  /// Crée le calendrier, puis ferme la fenêtre. Erreur (nom déjà pris) →
  /// message, la fenêtre reste ouverte.
  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _saving = true);
    try {
      final Calendar calendar = await CalendarService().createCalendar((
        name: _name.text,
        hoursPerDay: _numberOf(_hours),
        minutesPerHour: _numberOf(_minutes),
        daysPerWeek: _numberOf(_weekdays),
        monthsPerYear: _numberOf(_months),
        daysPerYear: _daysPerYear,
      ));
      if (mounted) Navigator.pop(context, calendar);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final String? problem = _problem;
    return FramedDialog(
      title: const Text('Nouveau calendrier'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Nom du calendrier'),
                onChanged: (_) => setState(() {}), // (dés)active « Créer »
                onSubmitted: (_) => _submit(), // touche Entrée
              ),
              const SizedBox(height: 16),
              _buildRow('Heures par jour', _hours),
              _buildRow('Minutes par heure', _minutes),
              _buildRow('Jours par semaine', _weekdays),
              _buildRow('Mois par an', _months),
              _buildRow("Longueur de l'année", _year, unit: _buildYearUnit()),
              const SizedBox(height: 12),
              // Le résumé de l'année, ou ce qui ne va pas (en rouge)
              Text(
                problem ?? _summary,
                style: problem == null
                    ? null
                    : TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _canSubmit ? _submit : null,
          child: const Text('Créer'),
        ),
      ],
    );
  }

  /// Une option : son nom à gauche, son nombre à droite, puis [unit] (le
  /// menu jours / semaines, seulement pour l'année).
  Widget _buildRow(String label, TextEditingController controller, {Widget? unit}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          SizedBox(
            width: 72,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              // Des chiffres seulement, 5 au plus
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              onChanged: (_) => setState(() {}), // résumé recalculé
              onSubmitted: (_) => _submit(), // touche Entrée
            ),
          ),
          // Même largeur sur toutes les lignes : les nombres sont alignés
          SizedBox(
            width: 124,
            child: Padding(padding: const EdgeInsets.only(left: 12), child: unit),
          ),
        ],
      ),
    );
  }

  /// Le petit menu « jours » / « semaines » de la longueur de l'année.
  Widget _buildYearUnit() {
    return DropdownButton<bool>(
      value: _yearInWeeks,
      isExpanded: true,
      items: const [
        DropdownMenuItem(value: false, child: Text('jours')),
        DropdownMenuItem(value: true, child: Text('semaines')),
      ],
      onChanged: (inWeeks) => _setYearUnit(inWeeks!),
    );
  }
}
