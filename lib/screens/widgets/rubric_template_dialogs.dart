import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/rubric_choice.dart';
import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_grid.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/shape_picker_dialog.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/rubric_template_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';

//////////////////////////////////////////////////////
//     FENÊTRES DE L'ÉDITEUR DE TEMPLATE DE RUBRIQUE  //
//////////////////////////////////////////////////////

// Fenêtres simples (AlertDialog Flutter) : l'apparence définitive viendra
// plus tard. Si l'action échoue (ex. nom vide), le message s'affiche dans
// la fenêtre, qui reste ouverte.


//////////////////////////////////////////////////////
//                 FENÊTRE « NOM »                  //
//////////////////////////////////////////////////////

/// Fenêtre à un seul champ (nouvelle catégorie, renommer…). [initial] est
/// prérempli ; la touche Entrée fait comme le bouton [confirm].
/// [onSubmit] reçoit le texte tapé ; s'il lève une exception, le message
/// est affiché et la fenêtre reste ouverte.
Future<void> showRubricNameDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String confirm,
  String initial = '',
  required Future<void> Function(String name) onSubmit,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false, // un clic à côté ne perd pas la saisie
    builder: (_) => _NameDialog(
      title: title,
      hint: hint,
      confirm: confirm,
      initial: initial,
      onSubmit: onSubmit,
    ),
  );
}

class _NameDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String confirm;
  final String initial;
  final Future<void> Function(String name) onSubmit;

  const _NameDialog({
    required this.title,
    required this.hint,
    required this.confirm,
    required this.initial,
    required this.onSubmit,
  });

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);
  String? _error; // message affiché sous le champ (null = aucun)
  bool _busy = false; // pendant l'enregistrement : pas de double clic

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Bouton de validation (ou touche Entrée).
  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onSubmit(_controller.text);
      if (mounted) Navigator.pop(context); // réussi : on ferme
    } catch (e) {
      if (mounted) setState(() { _error = errorMessage(e); _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(hintText: widget.hint, errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        TextButton(onPressed: _submit, child: Text(widget.confirm)),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//                 FENÊTRE « CHAMP »                //
//////////////////////////////////////////////////////

/// Ce que la fenêtre « champ » rend : libellé, type, unité, pour un
/// type qui peut être en tuile le style et le type de la petite valeur
/// (null = aucune), pour une photo sa forme et sa largeur en px, et pour
/// une date son calendrier.
typedef RubricFieldSettings = ({
  String label,
  RubricFieldType type,
  String? unit,
  RubricFieldStyle style,
  RubricFieldType? smallType,
  String? shapePath,
  int? photoWidth,
  int? gaugeMax,
  String? calendarId,
});

/// Fenêtre de création (ou de modification, si [initial] est donné) d'un
/// champ : libellé, type ; pour un nombre, unité, style (Selon la
/// catégorie / Ligne / Tuile) et petite valeur (Aucune / Nombre / Texte
/// simple) ; pour une photo, forme (menu des formes des zones photo) et
/// largeur en px.
/// [onSubmit] reçoit les valeurs ; s'il lève une exception, le message est
/// affiché et la fenêtre reste ouverte.
Future<void> showRubricFieldDialog(
  BuildContext context, {
  RubricField? initial,
  required Future<void> Function(RubricFieldSettings settings) onSubmit,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false, // un clic à côté ne perd pas la saisie
    builder: (_) => _FieldDialog(initial: initial, onSubmit: onSubmit),
  );
}

class _FieldDialog extends StatefulWidget {
  final RubricField? initial;
  final Future<void> Function(RubricFieldSettings settings) onSubmit;

  const _FieldDialog({required this.initial, required this.onSubmit});

  @override
  State<_FieldDialog> createState() => _FieldDialogState();
}

class _FieldDialogState extends State<_FieldDialog> {
  late final TextEditingController _label = TextEditingController(text: widget.initial?.label ?? '');
  late final TextEditingController _unit = TextEditingController(text: widget.initial?.unit ?? '');
  // Type choisi (texte par défaut pour un nouveau champ)
  late RubricFieldType _type = widget.initial?.type ?? RubricFieldType.text;
  // Style (tuile ou ligne) : seulement pour un type court. Nouveau champ :
  // celui par défaut de son type (tuile pour un nombre, sinon ligne)
  late RubricFieldStyle _style = widget.initial?.style ?? RubricFieldStyle.defaultFor(_type);
  // Type de la petite valeur, par son nom ; 'none' = aucune (une liste
  // déroulante ne sait pas bien afficher un choix « null »)
  late String _small = widget.initial?.small?.type.name ?? 'none';
  // Photo : forme choisie et largeur en px
  late String _shape = widget.initial?.photoShape ?? RubricField.defaultShape;
  late final TextEditingController _photoWidth = TextEditingController(
      text: '${widget.initial?.photoWidthPx ?? RubricField.defaultPhotoWidth}');
  // Jauge : le maximum (y)
  late final TextEditingController _gaugeMax = TextEditingController(
      text: '${widget.initial?.gaugeMaxValue ?? RubricField.defaultGaugeMax}');
  // Date : les calendriers de l'appli (null : pas encore lus), et l'id de
  // celui qui est choisi (null : aucun)
  List<Calendar>? _calendars;
  late String? _calendarId = widget.initial?.calendarId;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCalendars();
  }

  /// Lit la liste des calendriers (pour un champ Date).
  Future<void> _loadCalendars() async {
    // (Tutoriel masqué : son calendrier n'est proposé que s'il est déjà choisi)
    final List<Calendar> calendars = [
      for (final Calendar calendar in await CalendarService().getAllCalendars())
        if (isOffered(calendar.id, current: widget.initial?.calendarId)) calendar,
    ];
    if (!mounted) return;
    setState(() {
      _calendars = calendars;
      // Un seul calendrier : pas la peine de le faire choisir
      if (calendars.length == 1) _calendarId ??= calendars.first.id;
    });
  }

  @override
  void dispose() {
    _label.dispose();
    _unit.dispose();
    _photoWidth.dispose();
    _gaugeMax.dispose();
    super.dispose();
  }

  /// « Choisir… » : le menu des formes (le même que pour les zones photo).
  Future<void> _pickShape() async {
    final String? shape = await ShapePickerDialog.show(context);
    if (shape != null && mounted) setState(() => _shape = shape);
  }

  Future<void> _submit() async {
    if (_busy) return;
    // Photo : largeur entière entre les limites, sinon on le dit
    final bool isPhoto = _type == RubricFieldType.photo;
    final int? width = int.tryParse(_photoWidth.text.trim());
    if (isPhoto &&
        (width == null || width < RubricField.minPhotoWidth || width > RubricField.maxPhotoWidth)) {
      setState(() => _error = 'La largeur doit être entre ${RubricField.minPhotoWidth} '
          'et ${RubricField.maxPhotoWidth} px.');
      return;
    }
    // Jauge : maximum entier entre les limites, sinon on le dit
    final bool isGauge = _type == RubricFieldType.gauge;
    final int? max = int.tryParse(_gaugeMax.text.trim());
    if (isGauge && (max == null || max < RubricField.minGaugeMax || max > RubricField.maxGaugeMax)) {
      setState(() => _error = 'Le maximum doit être entre ${RubricField.minGaugeMax} '
          'et ${RubricField.maxGaugeMax}.');
      return;
    }
    // Date : il faut un calendrier
    final bool isDate = _type == RubricFieldType.date;
    if (isDate && _calendarId == null) {
      setState(() => _error = 'Choisis un calendrier.');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onSubmit((
        label: _label.text,
        type: _type,
        unit: _unit.text,
        style: _style,
        // 'none' → null ; jamais de petite valeur pour un type qui ne
        // sait pas l'afficher
        smallType: _type.canHaveSmall ? RubricFieldType.values.asNameMap()[_small] : null,
        shapePath: isPhoto ? _shape : null,
        photoWidth: isPhoto ? width : null,
        gaugeMax: isGauge ? max : null,
        calendarId: isDate ? _calendarId : null,
      ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() { _error = errorMessage(e); _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isNew = widget.initial == null;
    return AlertDialog(
      title: Text(isNew ? 'Nouveau champ' : 'Modifier le champ'),
      // Défile si la fenêtre est trop haute (beaucoup de choix)
      content: SingleChildScrollView(child: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Libellé
            TextField(
              controller: _label,
              autofocus: true,
              decoration: InputDecoration(labelText: 'Libellé', errorText: _error),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            // Type : une liste déroulante avec les types d'un champ normal
            DropdownButton<RubricFieldType>(
              value: _type,
              isExpanded: true,
              items: [
                for (final RubricFieldType type in RubricFieldType.mainTypes)
                  DropdownMenuItem(value: type, child: Text(type.label)),
              ],
              onChanged: (type) {
                if (type == null) return;
                setState(() {
                  _type = type;
                  // Nouveau champ : le style suit le type choisi (tuile pour
                  // un nombre, ligne sinon) ; un champ existant garde le sien
                  if (widget.initial == null) _style = RubricFieldStyle.defaultFor(type);
                });
              },
            ),
            // Unité : seulement pour un nombre
            if (_type == RubricFieldType.number) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _unit,
                decoration: const InputDecoration(
                  labelText: 'Unité (facultative)',
                  hintText: 'ex. ans, kg, m',
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
            // Style et petite valeur : seulement pour un type court
            if (_type.canBeTile) ...[
              const SizedBox(height: 16),
              const Text('Style', style: TextStyle(fontSize: 12, color: Colors.grey)),
              DropdownButton<RubricFieldStyle>(
                value: _style,
                isExpanded: true,
                items: [
                  for (final RubricFieldStyle style in RubricFieldStyle.values)
                    DropdownMenuItem(value: style, child: Text(style.label)),
                ],
                onChanged: (style) {
                  if (style != null) setState(() => _style = style);
                },
              ),
              // Petite valeur : seulement pour un type qui sait l'afficher
              // (un nombre : entre parenthèses sur une ligne, dans le rond
              // d'une tuile) ; un menu déroulant n'en a jamais
              if (_type.canHaveSmall) ...[
                const SizedBox(height: 8),
                const Text('Petite valeur', style: TextStyle(fontSize: 12, color: Colors.grey)),
                DropdownButton<String>(
                  value: _small,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(value: 'none', child: Text('Aucune')),
                    for (final RubricFieldType type in RubricFieldType.smallTypes)
                      DropdownMenuItem(value: type.name, child: Text(type.label)),
                  ],
                  onChanged: (small) {
                    if (small != null) setState(() => _small = small);
                  },
                ),
              ],
            ],
            // Choix : seulement pour un menu déroulant DÉJÀ enregistré
            // (chaque choix est enregistré tout de suite, il faut donc que
            // le champ existe)
            if (_type == RubricFieldType.choice) ...[
              const SizedBox(height: 16),
              const Text('Choix', style: TextStyle(fontSize: 12, color: Colors.grey)),
              if (widget.initial?.type == RubricFieldType.choice)
                _ChoicesEditor(fieldId: widget.initial!.id)
              else
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('Les choix s\'ajoutent juste après, une fois le champ enregistré.',
                      style: TextStyle(fontSize: 12)),
                ),
            ],
            // Maximum : seulement pour une jauge
            if (_type == RubricFieldType.gauge) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _gaugeMax,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly], // entier
                decoration: const InputDecoration(
                  labelText: 'Maximum (y)',
                  helperText: '${RubricField.minGaugeMax} à ${RubricField.maxGaugeMax} ; '
                      'dans la rubrique, x vaut y au départ',
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
            // Calendrier : seulement pour une date (une fois la liste lue)
            if (_type == RubricFieldType.date && _calendars != null) ...[
              const SizedBox(height: 16),
              const Text('Calendrier', style: TextStyle(fontSize: 12, color: Colors.grey)),
              if (_calendars!.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('Aucun calendrier : crée-en d\'abord un depuis l\'accueil.',
                      style: TextStyle(fontSize: 12)),
                )
              else
                DropdownButton<String>(
                  value: _calendarId,
                  isExpanded: true,
                  hint: const Text('Choisir un calendrier'),
                  items: [
                    for (final Calendar calendar in _calendars!)
                      DropdownMenuItem(value: calendar.id, child: Text(calendar.name)),
                  ],
                  onChanged: (id) => setState(() => _calendarId = id),
                ),
            ],
            // Forme et largeur : seulement pour une photo
            if (_type == RubricFieldType.photo) ...[
              const SizedBox(height: 16),
              const Text('Forme', style: TextStyle(fontSize: 12, color: Colors.grey)),
              Row(
                children: [
                  // Aperçu de la forme, en gris
                  SizedBox(width: 40, height: 40, child: _ShapePreview(_shape)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(ShapeCatalog.nameOf(_shape))),
                  TextButton(onPressed: _pickShape, child: const Text('Choisir…')),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _photoWidth,
                // Chiffres seulement
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Largeur (px)',
                  helperText: '${RubricField.minPhotoWidth} à ${RubricField.maxPhotoWidth} px ; '
                      'la hauteur suit la forme',
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ],
        ),
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        TextButton(onPressed: _submit, child: Text(isNew ? 'Créer' : 'Enregistrer')),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//          CHOIX D'UN MENU DÉROULANT               //
//////////////////////////////////////////////////////

/// La liste des choix du menu déroulant [fieldId], dans la fenêtre du
/// champ : chaque choix (image + texte) avec ✎ (modifier) et 🗑
/// (supprimer) ; la poignée à droite pour changer l'ordre ; « + Choix »
/// en bas. Tout est enregistré tout de suite.
class _ChoicesEditor extends StatelessWidget {
  final String fieldId;
  const _ChoicesEditor({required this.fieldId});

  @override
  Widget build(BuildContext context) {
    // Relu à chaque changement (le provider relit la template)
    final RubricTemplateProvider provider = context.watch<RubricTemplateProvider>();
    final List<RubricChoice> choices = provider.findField(fieldId)?.choices ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (choices.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text('Aucun choix pour l\'instant.', style: TextStyle(fontSize: 12)),
          ),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(), // la fenêtre défile
          // [to] : la place finale (Flutter tient déjà compte du retrait)
          onReorderItem: (from, to) {
            final List<String> ids = [for (final c in choices) c.id];
            ids.insert(to, ids.removeAt(from));
            provider.saveChoiceOrder(fieldId, ids);
          },
          children: [
            for (final RubricChoice choice in choices)
              ListTile(
                key: ValueKey(choice.id),
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 32,
                  height: 32,
                  child: choice.imagePath == null
                      ? null
                      : Image.file(File(choice.imagePath!), errorBuilder: imageNotFoundBuilder),
                ),
                title: Text(choice.label ?? '(image seule)'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Modifier',
                      icon: const Icon(Icons.edit, size: 18),
                      onPressed: () => showRubricChoiceDialog(context, fieldId: fieldId, initial: choice),
                    ),
                    IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.delete, size: 18),
                      onPressed: () => _delete(context, provider, choice),
                    ),
                    const SizedBox(width: 24), // place de la poignée
                  ],
                ),
              ),
          ],
        ),
        TextButton.icon(
          onPressed: () => showRubricChoiceDialog(context, fieldId: fieldId),
          icon: const Icon(Icons.add),
          label: const Text('Choix'),
        ),
      ],
    );
  }

  /// Supprime un choix. Confirmation seulement si des rubriques l'ont
  /// choisi (elles redeviendront vides).
  Future<void> _delete(BuildContext context, RubricTemplateProvider provider, RubricChoice choice) async {
    final int used = await provider.countRubricsWithChoice(choice);
    if (used > 0) {
      if (!context.mounted) return;
      final bool confirmed = await showRubricConfirmDialog(
        context,
        title: 'Supprimer ce choix ?',
        message: used == 1
            ? '1 rubrique a choisi « ${choice.label ?? 'cette image'} » : son champ redeviendra vide.'
            : '$used rubriques ont choisi « ${choice.label ?? 'cette image'} » : '
                'leur champ redeviendra vide.',
      );
      if (!confirmed) return;
    }
    await provider.deleteChoice(choice);
  }
}

/// Fenêtre d'un choix de menu déroulant de RUBRIQUE (nouveau, ou
/// [initial] à modifier).
Future<void> showRubricChoiceDialog(BuildContext context,
    {required String fieldId, RubricChoice? initial}) {
  final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
  return showChoiceDialog(
    context,
    isNew: initial == null,
    initialLabel: initial?.label,
    initialImage: initial?.imagePath,
    imagePixels: RubricTemplateService.choiceImagePixels,
    onSubmit: (label, newImage, removeImage) => initial == null
        ? provider.addChoice(fieldId, label: label, image: newImage)
        : provider.updateChoice(initial,
            label: label, newImage: newImage, removeImage: removeImage),
  );
}

/// Ce que la fenêtre d'un choix donne à enregistrer : le texte, la
/// nouvelle image (null = pas changée), et s'il faut retirer l'actuelle.
typedef ChoiceSubmit = Future<void> Function(
    String label, ChoiceImage? newImage, bool removeImage);

/// Fenêtre d'un choix de menu déroulant, commune aux rubriques et aux
/// fiches : un texte et/ou une image (au moins l'un des deux).
/// L'image se choisit sur l'ordinateur, puis se recadre en carré de
/// [imagePixels] px. [onSubmit] enregistre ; s'il lève une exception, le
/// message est affiché et la fenêtre reste ouverte.
Future<void> showChoiceDialog(
  BuildContext context, {
  required bool isNew,
  String? initialLabel,
  String? initialImage,
  required int imagePixels,
  required ChoiceSubmit onSubmit,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false, // un clic à côté ne perd pas la saisie
    builder: (_) => _ChoiceDialog(
      isNew: isNew,
      initialLabel: initialLabel,
      initialImage: initialImage,
      imagePixels: imagePixels,
      onSubmit: onSubmit,
    ),
  );
}

class _ChoiceDialog extends StatefulWidget {
  final bool isNew;
  final String? initialLabel;
  final String? initialImage;
  final int imagePixels;
  final ChoiceSubmit onSubmit;

  const _ChoiceDialog({
    required this.isNew,
    required this.initialLabel,
    required this.initialImage,
    required this.imagePixels,
    required this.onSubmit,
  });

  @override
  State<_ChoiceDialog> createState() => _ChoiceDialogState();
}

class _ChoiceDialogState extends State<_ChoiceDialog> {
  late final TextEditingController _label = TextEditingController(text: widget.initialLabel ?? '');
  // Nouvelle image choisie (pas encore enregistrée), ou null
  ChoiceImage? _newImage;
  // true : l'image actuelle sera retirée
  bool _removeImage = false;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  /// L'image à montrer dans la fenêtre : la nouvelle (fichier d'origine,
  /// pas encore recadré), sinon l'actuelle (si elle n'est pas retirée).
  String? get _shownImage =>
      _newImage?.sourcePath ?? (_removeImage ? null : widget.initialImage);

  /// « Choisir une image… » : explorateur, puis recadrage en carré.
  Future<void> _pickImage() async {
    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    final int size = widget.imagePixels;
    final CropArea? crop = await BackgroundCropDialog.show(
      context,
      imagePath: file.path,
      targetWidth: size,
      targetHeight: size,
      title: "Recadrer l'image",
    );
    if (crop == null || !mounted) return;
    setState(() {
      _newImage = (sourcePath: file.path, crop: crop);
      _removeImage = false;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onSubmit(_label.text, _newImage, _removeImage);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() { _error = errorMessage(e); _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? image = _shownImage;
    return AlertDialog(
      title: Text(widget.isNew ? 'Nouveau choix' : 'Modifier le choix'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _label,
              autofocus: true,
              decoration: InputDecoration(labelText: 'Texte (facultatif)', errorText: _error),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            const Text('Image (facultative)', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 4),
            Row(
              children: [
                SizedBox(
                  width: RubricChoice.imageSize,
                  height: RubricChoice.imageSize,
                  child: image == null
                      ? Container(color: Colors.black26)
                      : Image.file(File(image), fit: BoxFit.cover, errorBuilder: imageNotFoundBuilder),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: _pickImage, child: const Text('Choisir une image…')),
                if (image != null)
                  TextButton(
                    onPressed: () => setState(() {
                      _newImage = null;
                      _removeImage = true;
                    }),
                    child: const Text('Retirer'),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        TextButton(onPressed: _submit, child: Text(widget.isNew ? 'Ajouter' : 'Enregistrer')),
      ],
    );
  }
}


/// Petit aperçu d'une forme de photo : la forme en gris, entière (sans
/// déformation).
class _ShapePreview extends StatelessWidget {
  final String shapePath;
  const _ShapePreview(this.shapePath);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ShapeInfo>(
      future: ShapeCatalog.load(shapePath),
      builder: (context, snapshot) {
        final ShapeInfo? shape = snapshot.data;
        if (shape == null) return const SizedBox.shrink(); // pas encore chargée
        return Image.memory(
          shape.bytes,
          fit: BoxFit.contain,
          color: Colors.grey,
          colorBlendMode: BlendMode.srcIn, // la forme, coloriée en gris
        );
      },
    );
  }
}


//////////////////////////////////////////////////////
//              FENÊTRE DE CONFIRMATION             //
//////////////////////////////////////////////////////

/// Demande « Supprimer ? ». Retourne true si l'utilisateur confirme.
Future<bool> showRubricConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
      ],
    ),
  );
  return confirmed ?? false;
}


//////////////////////////////////////////////////////
//           FENÊTRE « LARGEUR DE LA CARTE »        //
//////////////////////////////////////////////////////

/// Demande la largeur de la carte d'une catégorie : un bouton par
/// largeur ; [current] est mise en avant. Retourne la largeur choisie
/// (null si annulé).
Future<RubricCardWidth?> showRubricWidthDialog(BuildContext context, {required RubricCardWidth current}) {
  return showDialog<RubricCardWidth>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Largeur de la carte'),
      content: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final RubricCardWidth width in RubricCardWidth.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: width == current
                  ? FilledButton(onPressed: () => Navigator.pop(context, width), child: Text(width.label))
                  : OutlinedButton(onPressed: () => Navigator.pop(context, width), child: Text(width.label)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      ],
    ),
  );
}


//////////////////////////////////////////////////////
//          FENÊTRE « NOMBRE DE COLONNES »          //
//////////////////////////////////////////////////////

/// Demande le nombre de colonnes d'un tableau (de RubricGrid.minColumns
/// à [max], qui dépend de la largeur de la catégorie) : un bouton par
/// nombre (sur plusieurs lignes s'il le faut). [current] est mis en avant.
/// Retourne le nombre choisi (null si annulé).
Future<int?> showRubricColumnsDialog(BuildContext context, {required int max, int? current}) {
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Nombre de colonnes'),
      content: Wrap(
        runSpacing: 8,
        children: [
          for (int n = RubricGrid.minColumns; n <= max; n++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: n == current
                  ? FilledButton(onPressed: () => Navigator.pop(context, n), child: Text('$n'))
                  : OutlinedButton(onPressed: () => Navigator.pop(context, n), child: Text('$n')),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      ],
    ),
  );
}
