import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/utils/calendar_math.dart';


//////////////////////////////////////////////////////
//               FENÊTRE « ALLER À »                //
//////////////////////////////////////////////////////

/// Petite fenêtre pour aller directement à un mois et une année.
/// L'année s'écrit comme on la lit (« 5 »), avec une case à cocher pour les
/// années avant l'an 1.
class GoToMonthDialog extends StatefulWidget {
  final CalendarMath math;

  /// Le mois affiché en ce moment (valeurs de départ).
  final int year;
  final int month;

  /// true : on ne choisit que l'année (vue année) ; le mois reste [month].
  final bool yearOnly;

  const GoToMonthDialog({
    super.key,
    required this.math,
    required this.year,
    required this.month,
    this.yearOnly = false,
  });

  /// Ouvre la fenêtre. Retourne le mois choisi (null si annulé).
  static Future<({int year, int month})?> show(
    BuildContext context, {
    required CalendarMath math,
    required int year,
    required int month,
    bool yearOnly = false,
  }) =>
      showDialog(
        context: context,
        builder: (context) =>
            GoToMonthDialog(math: math, year: year, month: month, yearOnly: yearOnly),
      );

  @override
  State<GoToMonthDialog> createState() => _GoToMonthDialogState();
}

class _GoToMonthDialogState extends State<GoToMonthDialog> {
  late int _month = widget.month;

  /// Case « avant l'an 1 ».
  late bool _before = widget.year < 1;

  /// L'année comme on la lit : l'année 0 des calculs est « l'an 1 avant ».
  late final TextEditingController _year =
      TextEditingController(text: '${_before ? 1 - widget.year : widget.year}');

  @override
  void initState() {
    super.initState();
    // Année sélectionnée : on tape directement la nouvelle
    _year.selection = TextSelection(baseOffset: 0, extentOffset: _year.text.length);
  }

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  /// L'année écrite (0 si le champ est vide : « Aller » est alors grisé).
  int get _typedYear => int.tryParse(_year.text) ?? 0;

  void _submit() {
    if (_typedYear < 1) return;
    Navigator.pop(
      context,
      (year: _before ? 1 - _typedYear : _typedYear, month: _month),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<CalendarMonth> months = widget.math.months;
    final String nameBefore = widget.math.settings.nameBeforeYearOne;
    return FramedDialog(
      title: const Text('Aller à'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!widget.yearOnly) ...[
                  Expanded(
                    child: DropdownButton<int>(
                      value: _month,
                      isExpanded: true,
                      items: [
                        for (int i = 0; i < months.length; i++)
                          DropdownMenuItem(value: i, child: Text(months[i].name)),
                      ],
                      onChanged: (month) => setState(() => _month = month!),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
                const Text('an'),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: _year,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(5),
                    ],
                    onChanged: (_) => setState(() {}), // (dés)active « Aller »
                    onSubmitted: (_) => _submit(), // touche Entrée
                  ),
                ),
              ],
            ),
            CheckboxListTile(
              value: _before,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text("avant l'an 1${nameBefore.isEmpty ? '' : ' ($nameBefore)'}"),
              onChanged: (checked) => setState(() => _before = checked!),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _typedYear < 1 ? null : _submit,
          child: const Text('Aller'),
        ),
      ],
    );
  }
}
