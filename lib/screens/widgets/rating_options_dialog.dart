import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/rating_zone.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';

/// Les 3 couleurs d'une jauge à colorier.
typedef RatingColors = ({
  Color fill,         // fond de l'icône pleine
  Color outline,      // contour de l'icône pleine
  Color empty,        // icône vide
});

/// Les couleurs enregistrées dans une jauge posée.
RatingColors ratingColorsOf(RatingZone zone) => (
      fill: Color(zone.fillColor),
      outline: Color(zone.outlineColor),
      empty: Color(zone.emptyColor),
    );

/// Les options d'une jauge réglables au clic droit (template).
typedef RatingOptions = ({
  int count,          // nombre d'icônes (1 à 20)
  int value,          // valeur initiale = icônes pleines (0 à count)
  bool showEmpty,     // icônes vides visibles en lecture de fiche
  RatingLayout layout,
  int rowCount,       // nombre de lignes (disposition "plusieurs lignes")
  RatingColors colors, // jauge à colorier seulement
});

/// Les options d'une jauge dans une fiche en édition.
typedef SheetRatingOptions = ({
  int visibleCount,   // icônes affichées (pleines et vides comprises)
  RatingColors colors, // jauge à colorier seulement
});


//////////////////////////////////////////////////////
//            LES 3 COULEURS (RÉUTILISABLE)         //
//////////////////////////////////////////////////////

/// Les 3 lignes « Couleur du fond / du contour / des icônes vides », pour
/// une jauge à colorier. [onChanged] reçoit les 3 couleurs mises à jour.
class _RatingColorsEditor extends StatelessWidget {
  final RatingColors colors;
  final ValueChanged<RatingColors> onChanged;

  const _RatingColorsEditor({required this.colors, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ColorChoiceRow(
          label: 'Couleur du fond',
          color: colors.fill,
          onChanged: (c) => onChanged((fill: c, outline: colors.outline, empty: colors.empty)),
        ),
        ColorChoiceRow(
          label: 'Couleur du contour',
          color: colors.outline,
          onChanged: (c) => onChanged((fill: colors.fill, outline: c, empty: colors.empty)),
        ),
        ColorChoiceRow(
          label: 'Couleur des icônes vides',
          color: colors.empty,
          onChanged: (c) => onChanged((fill: colors.fill, outline: colors.outline, empty: c)),
        ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//         OPTIONS DANS UNE FICHE EN ÉDITION        //
//////////////////////////////////////////////////////

/// Fenêtre du clic droit sur une jauge, dans une fiche en édition :
/// - combien d'icônes afficher (pleines et vides comprises), entre 1 et
///   [maxCount] (le nombre défini dans la template) ;
/// - les couleurs, si la jauge est à colorier ([tintable]).
/// Retourne les options choisies, ou null si annulé.
class SheetRatingOptionsDialog extends StatefulWidget {
  final SheetRatingOptions initial;
  final int maxCount;
  final bool tintable;

  const SheetRatingOptionsDialog({
    super.key,
    required this.initial,
    required this.maxCount,
    required this.tintable,
  });

  static Future<SheetRatingOptions?> show(
    BuildContext context, {
    required SheetRatingOptions initial,
    required int maxCount,
    required bool tintable,
  }) {
    return showDialog<SheetRatingOptions>(
      context: context,
      builder: (context) => SheetRatingOptionsDialog(
        initial: initial,
        maxCount: maxCount,
        tintable: tintable,
      ),
    );
  }

  @override
  State<SheetRatingOptionsDialog> createState() => _SheetRatingOptionsDialogState();
}

class _SheetRatingOptionsDialogState extends State<SheetRatingOptionsDialog> {
  late int _count = widget.initial.visibleCount.clamp(1, widget.maxCount);
  late RatingColors _colors = widget.initial.colors;

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Options de la jauge'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Icônes visibles : « [-] 6 / 10 [+] » ──
            Row(
              children: [
                const Expanded(child: Text('Icônes visibles')),
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: _count > 1 ? () => setState(() => _count--) : null,
                ),
                SizedBox(
                  width: 72,
                  child: Text('$_count / ${widget.maxCount}', textAlign: TextAlign.center),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: _count < widget.maxCount ? () => setState(() => _count++) : null,
                ),
              ],
            ),

            // ── Couleurs (jauge à colorier seulement) ──
            if (widget.tintable) ...[
              const Divider(),
              _RatingColorsEditor(
                colors: _colors,
                onChanged: (c) => setState(() => _colors = c),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop<SheetRatingOptions>(
            context,
            (visibleCount: _count, colors: _colors),
          ),
          child: const Text('Valider'),
        ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Fenêtre d'options d'une jauge. Retourne les nouvelles options, ou
/// null si annulé.
class RatingOptionsDialog extends StatefulWidget {
  final RatingOptions initial;
  /// Jauge à colorier : on affiche aussi le choix des 3 couleurs.
  final bool tintable;

  const RatingOptionsDialog({super.key, required this.initial, required this.tintable});

  /// Nombre maximal d'icônes dans une jauge.
  static const int maxCount = 20;

  /// Ouvre la fenêtre et attend le résultat.
  static Future<RatingOptions?> show(
    BuildContext context,
    RatingOptions initial, {
    required bool tintable,
  }) {
    return showDialog<RatingOptions>(
      context: context,
      builder: (context) => RatingOptionsDialog(initial: initial, tintable: tintable),
    );
  }

  @override
  State<RatingOptionsDialog> createState() => _RatingOptionsDialogState();
}

class _RatingOptionsDialogState extends State<RatingOptionsDialog> {

  // Copie modifiable des options (validées seulement avec "Valider")
  late int _count = widget.initial.count;
  late int _value = widget.initial.value;
  late bool _showEmpty = widget.initial.showEmpty;
  late RatingLayout _layout = widget.initial.layout;
  late int _rowCount = widget.initial.rowCount;
  late RatingColors _colors = widget.initial.colors;


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Options de la jauge'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Nombre d'icônes ──
              _buildCounter(
                label: "Nombre d'icônes",
                value: _count,
                min: 1,
                max: RatingOptionsDialog.maxCount,
                onChanged: (v) => setState(() {
                  _count = v;
                  // La valeur et les lignes ne peuvent pas dépasser le nombre
                  if (_value > _count) _value = _count;
                  if (_rowCount > _count) _rowCount = _count;
                }),
              ),

              // ── Valeur initiale ──
              _buildCounter(
                label: 'Valeur initiale',
                value: _value,
                min: 0,
                max: _count,
                onChanged: (v) => setState(() => _value = v),
              ),

              const Divider(),

              // ── Icônes vides en lecture ──
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Icônes vides visibles en lecture'),
                value: _showEmpty,
                onChanged: (v) => setState(() => _showEmpty = v),
              ),

              const Divider(),

              // ── Disposition ──
              const Text('Disposition'),
              const SizedBox(height: 8),
              SegmentedButton<RatingLayout>(
                segments: const [
                  ButtonSegment(
                    value: RatingLayout.line,
                    icon: Icon(Icons.more_horiz),
                    label: Text('Ligne'),
                  ),
                  ButtonSegment(
                    value: RatingLayout.rows,
                    icon: Icon(Icons.grid_view),
                    label: Text('Lignes'),
                  ),
                  ButtonSegment(
                    value: RatingLayout.circle,
                    icon: Icon(Icons.radio_button_unchecked),
                    label: Text('Cercle'),
                  ),
                ],
                selected: {_layout},
                onSelectionChanged: (set) => setState(() => _layout = set.first),
              ),

              // Nombre de lignes : seulement pour "plusieurs lignes"
              if (_layout == RatingLayout.rows) ...[
                const SizedBox(height: 8),
                _buildCounter(
                  label: 'Nombre de lignes',
                  value: _rowCount.clamp(1, _count),
                  min: 1,
                  max: _count,
                  onChanged: (v) => setState(() => _rowCount = v),
                ),
              ],

              // ── Couleurs (jauge à colorier seulement) ──
              // Ce sont les couleurs de départ des fiches ; chaque fiche
              // pourra ensuite les changer.
              if (widget.tintable) ...[
                const Divider(),
                _RatingColorsEditor(
                  colors: _colors,
                  onChanged: (c) => setState(() => _colors = c),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop<RatingOptions>(context, (
            count: _count,
            value: _value,
            showEmpty: _showEmpty,
            layout: _layout,
            rowCount: _rowCount.clamp(1, _count),
            colors: _colors,
          )),
          child: const Text('Valider'),
        ),
      ],
    );
  }

  /// Ligne "libellé   [-] valeur [+]" pour un nombre entier borné.
  Widget _buildCounter({
    required String label,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          icon: const Icon(Icons.remove),
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 32,
          child: Text('$value', textAlign: TextAlign.center),
        ),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
