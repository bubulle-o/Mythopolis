import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/screens/widgets/calendar_date_fields.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/event_repeat_fields.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/screens/widgets/pick_image.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/services/calendar_event_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//       FENÊTRE POUR CRÉER / MODIFIER UN ÉVÈNEMENT //
//////////////////////////////////////////////////////

/// Fenêtre d'un évènement. À la création, on choisit d'abord son type :
/// - ÉVÈNEMENT : début (« depuis toujours » : jour et mois seulement, ou « à
///   une date »), fin ou durée, « toute la journée », répétition ;
/// - NAISSANCE : date de naissance, date de mort et fiche facultatives.
/// Pour les deux : nom, couleur, icône, description, et, repliés dans
/// « Plus d'options » : lieu, participants, liens, images.
/// Seuls le nom et la première date sont obligatoires (la fin suit le début
/// toute seule).
class EventEditDialog extends StatefulWidget {
  final CalendarMath calendarMath;

  /// L'évènement à modifier. Nouveau : un évènement sans ID ni nom, au jour
  /// voulu.
  final CalendarEvent initial;

  const EventEditDialog({super.key, required this.calendarMath, required this.initial});

  /// Ouvre la fenêtre. Retourne true si l'évènement a été enregistré.
  static Future<bool?> show(
    BuildContext context, {
    required CalendarMath calendarMath,
    required CalendarEvent initial,
  }) =>
      showDialog<bool>(
        context: context,
        barrierDismissible: false, // un clic à côté ne perd pas la saisie
        builder: (context) => EventEditDialog(calendarMath: calendarMath, initial: initial),
      );

  @override
  State<EventEditDialog> createState() => _EventEditDialogState();
}

class _EventEditDialogState extends State<EventEditDialog> {
  CalendarMath get _math => widget.calendarMath;
  CalendarEvent get _initial => widget.initial;

  /// Un évènement tout neuf (sinon : on en modifie un, ou la suite d'un).
  late final bool _isNew = _initial.id.isEmpty && _initial.name.isEmpty;

  /// Naissance ou évènement ? Ne se choisit qu'à la création.
  late bool _isBirth = _initial.isBirth;

  // ── Naissance ──
  /// Y a-t-il une date de mort ? Et laquelle (null : pas une date correcte).
  late bool _hasDeath = _initial.death != null;
  late CalendarDate? _death = _initial.death;

  /// La fiche, la note ou la rubrique de la personne (null : aucune).
  late String? _birthTarget = _initial.birthTarget;

  // ── Champs visibles ──
  late final TextEditingController _name = TextEditingController(text: _initial.name);
  late int _color = _initial.color;
  late String? _icon = _initial.icon;
  late bool _allDay = _initial.isAllDay;

  /// Les deux dates (null : ce qui est écrit n'est pas une date correcte).
  late CalendarDate? _start = _initial.start;
  late CalendarDate? _end = _initial.end;

  /// Numéro du dernier jour de début correct : sert à décaler la fin.
  late int _startDay = _math.dayNumberOfDate(_initial.start);

  /// Augmente quand la fin est décalée : ses champs sont alors refaits.
  int _endVersion = 0;

  // Heures : au départ, celles de l'évènement ; sinon une heure, au tiers
  // du jour (8 h – 9 h pour un jour de 24 h)
  late final TextEditingController _startHour =
      TextEditingController(text: '${_initial.startTime?.hour ?? _defaultHour}');
  late final TextEditingController _startMinute =
      TextEditingController(text: '${_initial.startTime?.minute ?? 0}');
  late final TextEditingController _endHour = TextEditingController(
      text: '${_initial.endTime?.hour ?? math.min(_defaultHour + 1, _math.settings.hoursPerDay - 1)}');
  late final TextEditingController _endMinute =
      TextEditingController(text: '${_initial.endTime?.minute ?? 0}');
  int get _defaultHour => _math.settings.hoursPerDay ~/ 3;

  /// La répétition, en cours de choix.
  late final RepeatDraft _repeat = RepeatDraft(_initial.repeat);

  late final QuillController _description;
  // Créés UNE fois (sinon l'éditeur perd son focus, voir WordEditDialog)
  final FocusNode _editorFocus = FocusNode();
  final ScrollController _editorScroll = ScrollController();

  // ── Plus d'options ──
  late final TextEditingController _place = TextEditingController(text: _initial.place);
  late String? _placeTarget = _initial.placeTarget;
  late final List<String> _participants = [..._initial.participants];
  late final List<String> _writtenParticipants = [..._initial.writtenParticipants];

  /// Le nom de participant en train d'être écrit.
  final TextEditingController _participantName = TextEditingController();
  late final List<String> _links = [..._initial.links];
  late final List<String> _images = [..._initial.images];

  /// Tous les objets de l'appli (null : pas encore lus).
  List<ObjectNode>? _tree;

  /// true pendant l'enregistrement (bouton grisé : pas de double clic).
  bool _saving = false;


  //////////////////////////////////////////////////////
  //                 OUVERTURE, FERMETURE             //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    final String description = _initial.description;
    // Copier-coller sous Windows, sans les images (voir quill_clipboard.dart)
    _description = TextOnlyQuillController(
      document: description.isEmpty ? Document() : Document.fromJson(jsonDecode(description)),
      selection: const TextSelection.collapsed(offset: 0),
    );
    loadObjectTree(context).then((tree) {
      if (mounted) setState(() => _tree = tree);
    });
  }

  @override
  void dispose() {
    for (final controller in [
      _name, _startHour, _startMinute, _endHour, _endMinute, _place, _participantName,
    ]) {
      controller.dispose();
    }
    _description.dispose();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //              VÉRIFICATION, ENREGISTREMENT        //
  //////////////////////////////////////////////////////

  /// L'heure écrite dans deux champs (null : elle n'existe pas).
  EventTime? _timeIn(TextEditingController hourField, TextEditingController minuteField) {
    final int? hour = int.tryParse(hourField.text);
    final int? minute = int.tryParse(minuteField.text.isEmpty ? '0' : minuteField.text);
    if (hour == null || minute == null) return null;
    if (hour >= _math.settings.hoursPerDay || minute >= _math.settings.minutesPerHour) return null;
    return (hour: hour, minute: minute);
  }

  /// Ce qui ne va pas dans les heures ou dans l'ordre des dates (null :
  /// rien). Une date qui n'existe pas a déjà son message sous ses champs.
  String? get _problem {
    if (_isBirth) {
      if (!_hasDeath || _start == null || _death == null) return null;
      return _math.dayNumberOfDate(_death!) < _math.dayNumberOfDate(_start!)
          ? 'La mort est avant la naissance.'
          : null;
    }
    final EventTime? from = _timeIn(_startHour, _startMinute);
    final EventTime? to = _timeIn(_endHour, _endMinute);
    if (!_allDay && (from == null || to == null)) {
      return 'Les heures vont de 0 à ${_math.settings.hoursPerDay - 1}, '
          'les minutes de 0 à ${_math.settings.minutesPerHour - 1}.';
    }
    if (_repeat.always && _end == null) return 'La durée est de 1 jour au moins.';
    if (_start == null || _end == null) return null;
    final int days = _math.dayNumberOfDate(_end!) - _math.dayNumberOfDate(_start!);
    if (days < 0 || (days == 0 && !_allDay && _math.minuteOf(to!) < _math.minuteOf(from!))) {
      return 'La fin est avant le début.';
    }
    return null;
  }

  bool get _canSubmit =>
      !_saving &&
      _name.text.trim().isNotEmpty &&
      _start != null &&
      _problem == null &&
      (_isBirth
          ? !_hasDeath || _death != null
          : _end != null && _repeat.problem(_math, _startDay) == null);

  /// Les fois enlevées de la répétition. Si le début a été déplacé, elles se
  /// décalent avec lui : elles restent enlevées.
  List<CalendarDate> _movedSkipped() {
    if (_repeat.always) {
      // Il avait lieu plusieurs fois par an : elles ne veulent plus rien dire
      if (_initial.repeat.unit != RepeatUnit.year) return const [];
      // Une fois par an : la même année, au nouveau jour
      return [
        for (final CalendarDate date in _initial.skipped)
          (year: date.year, monthId: _start!.monthId, day: _start!.day),
      ];
    }
    final int shift = _startDay - _math.dayNumberOfDate(_initial.start);
    if (shift == 0) return _initial.skipped;
    return [
      for (final CalendarDate date in _initial.skipped)
        _math.dateAt(_math.dayNumberOfDate(date) + shift),
    ];
  }

  /// Le début change : la fin se décale d'autant (la durée reste la même).
  void _onStartChanged(CalendarDate? date) {
    setState(() {
      _start = date;
      if (date == null) return;
      final int newDay = _math.dayNumberOfDate(date);
      if (_end != null && newDay != _startDay) {
        _end = _math.dateAt(_math.dayNumberOfDate(_end!) + newDay - _startDay);
        _endVersion++;
      }
      _startDay = newDay;
      if (!_math.dateOf(newDay).entry.isMonth) _repeat.leaveMonths();
    });
  }

  /// Les champs vont être refaits (autre type, ou autre début) : une date
  /// fausse est remplacée par la dernière correcte.
  void _repairDates() {
    _start ??= _math.dateAt(_startDay);
    if (_end == null || _math.dayNumberOfDate(_end!) < _startDay) _end = _start;
    _endVersion++;
  }

  /// Choix du type.
  void _setBirth(bool isBirth) => setState(() {
        _repairDates();
        _isBirth = isBirth;
      });

  /// Choix du début : « Depuis toujours » ou « À une date ».
  void _setAlways(bool always) => setState(() {
        _repairDates();
        _repeat.setAlways(always);
      });

  Future<void> _submit() async {
    setState(() => _saving = true);
    _addWrittenParticipant(); // un nom écrit mais pas encore ajouté
    final String place = _place.text.trim();
    final bool hasDescription = _description.document.toPlainText().trim().isNotEmpty;
    try {
      await CalendarEventService().save(CalendarEvent(
        id: _initial.id,
        parentCalendar: _initial.parentCalendar,
        name: _name.text.trim(),
        color: _color,
        // (Naissance : l'icône ne se choisit pas ; une ancienne est gardée)
        icon: _isBirth ? _initial.icon : _icon,
        start: _start!,
        end: _isBirth ? _start! : _end!,
        startTime: _isBirth || _allDay ? null : _timeIn(_startHour, _startMinute),
        endTime: _isBirth || _allDay ? null : _timeIn(_endHour, _endMinute),
        repeat: _isBirth ? EventRepeat.everyYear : _repeat.result,
        skipped: _isBirth ? const [] : _movedSkipped(),
        isBirth: _isBirth,
        death: _isBirth && _hasDeath ? _death : null,
        birthTarget: _isBirth ? _birthTarget : null,
        description: hasDescription ? jsonEncode(_description.document.toDelta().toJson()) : '',
        place: place,
        placeTarget: place.isEmpty ? null : _placeTarget,
        participants: _participants,
        writtenParticipants: _writtenParticipants,
        links: _links,
        images: _images,
      ));
      if (mounted) Navigator.pop(context, true);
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
    final Size screen = MediaQuery.sizeOf(context);
    final String? problem = _problem;
    return FramedDialog.custom(
      child: SizedBox(
        // Assez large pour la barre d'outils, sans dépasser l'écran
        width: math.min(1000, screen.width * 0.9),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isBirth
                    ? (_isNew ? 'Nouvelle naissance' : 'Modifier la naissance')
                    : (_isNew ? 'Nouvel évènement' : "Modifier l'évènement"),
                style: MenuLook.title(context),
                textAlign: TextAlign.center,
              ),
              const MenuDivider(),
              // Le milieu défile si l'écran est petit
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // (Naissance demandée d'avance : pas de choix)
                      if (_isNew && !_initial.isBirth)
                        _buildRadios(
                          _isBirth,
                          const {false: 'Évènement', true: 'Naissance'},
                          _setBirth,
                        ),
                      _buildName(),
                      const SizedBox(height: 16),
                      ...(_isBirth ? _buildBirth(problem) : _buildDates(problem)),
                      const SizedBox(height: 12),
                      const Text('Description'),
                      const SizedBox(height: 4),
                      ..._buildDescription(),
                      _buildMoreOptions(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler'),
                  ),
                  TextButton(
                    // Grisé tant que le nom manque ou qu'une date est fausse
                    onPressed: _canSubmit ? _submit : null,
                    child: const Text('Valider'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Des choix côte à côte, un seul possible : ( • ) Évènement ( ) Naissance.
  /// [choices] : les valeurs et leur texte.
  Widget _buildRadios(bool value, Map<bool, String> choices, ValueChanged<bool> onPicked) {
    return RadioGroup<bool>(
      groupValue: value,
      onChanged: (picked) => onPicked(picked!),
      child: Wrap(
        spacing: 16,
        children: [
          for (final MapEntry(key: choice, value: label) in choices.entries)
            InkWell(
              onTap: () => onPicked(choice), // le texte se clique aussi
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [Radio<bool>(value: choice), Text(label), const SizedBox(width: 8)],
              ),
            ),
        ],
      ),
    );
  }

  /// Le message [problem], en rouge.
  Widget _buildProblem(String problem) =>
      Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error));

  /// Évènement : son début, sa fin et sa répétition.
  List<Widget> _buildDates(String? problem) {
    final bool always = _repeat.always;
    return [
      _buildMoment(
        'Début *',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildRadios(
              always,
              const {true: 'Depuis toujours, chaque année', false: 'À une date'},
              _setAlways,
            ),
            CalendarDateFields(
              key: ValueKey(always), // refaits si on change de choix
              calendarMath: _math,
              calendarId: _initial.parentCalendar,
              initial: _start ?? _initial.start,
              withOutsideDays: true,
              withYear: !always,
              onChanged: _onStartChanged,
            ),
          ],
        ),
        _startHour,
        _startMinute,
      ),
      const SizedBox(height: 8),
      if (always)
        _buildMoment('Durée', _buildDuration(), _endHour, _endMinute, timeWord: "jusqu'à")
      else
        _buildMoment(
          'Fin',
          CalendarDateFields(
            key: ValueKey(_endVersion),
            calendarMath: _math,
            calendarId: _initial.parentCalendar,
            initial: _end,
            withOutsideDays: true,
            onChanged: (date) => setState(() => _end = date),
          ),
          _endHour,
          _endMinute,
        ),
      if (problem != null) _buildProblem(problem),
      CheckboxListTile(
        value: _allDay,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('Toute la journée'),
        onChanged: (checked) => setState(() => _allDay = checked!),
      ),
      EventRepeatFields(
        calendarId: _initial.parentCalendar,
        calendarMath: _math,
        draft: _repeat,
        startDay: _startDay,
        onChanged: () => setState(() {}),
      ),
    ];
  }

  /// « Depuis toujours » : la fin n'a pas d'année, on écrit combien de jours
  /// ça dure. [_end] en est déduit.
  Widget _buildDuration() {
    final CalendarDate? end = _end;
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: TextFormField(
            key: ValueKey(_endVersion),
            initialValue: end == null ? '' : '${_math.dayNumberOfDate(end) - _startDay + 1}',
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            onChanged: (text) => setState(() {
              final int days = int.tryParse(text) ?? 0;
              _end = days < 1 ? null : _math.dateAt(_startDay + days - 1);
            }),
          ),
        ),
        const SizedBox(width: 8),
        const Text('jour(s)'),
      ],
    );
  }

  /// Naissance : ses dates, et la fiche de la personne.
  List<Widget> _buildBirth(String? problem) => [
        const Text('Date de naissance *'),
        CalendarDateFields(
          calendarMath: _math,
          calendarId: _initial.parentCalendar,
          initial: _start ?? _initial.start,
          withOutsideDays: true,
          onChanged: _onStartChanged,
        ),
        CheckboxListTile(
          value: _hasDeath,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Date de mort'),
          onChanged: (checked) => setState(() {
            _hasDeath = checked!;
            _death ??= _start; // une date de départ
          }),
        ),
        if (_hasDeath)
          CalendarDateFields(
            calendarMath: _math,
            calendarId: _initial.parentCalendar,
            initial: _death,
            withOutsideDays: true,
            onChanged: (date) => setState(() => _death = date),
          ),
        if (problem != null) _buildProblem(problem),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('Fiche, note ou rubrique'),
            const SizedBox(width: 12),
            if (_nodeOf(_birthTarget) case final ObjectNode node)
              Flexible(
                child: ObjectPill(
                  node: node,
                  onRemove: () => setState(() => _birthTarget = null),
                ),
              )
            else
              TextButton.icon(
                onPressed: _tree == null ? null : _pickBirthTarget, // objets pas encore lus
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Relier'),
              ),
          ],
        ),
      ];

  /// « Relier » : choisit la fiche de la personne. Nom encore vide : il
  /// prend celui de l'objet.
  Future<void> _pickBirthTarget() async {
    final ObjectNode? node = await showObjectPicker(
      context,
      title: 'Relier la naissance',
      // Sans les dossiers ni les cartes, donc sans décalage
      tree: [
        for (final ObjectNode node in _tree!)
          if (node.item is Sheet || node.item is Note || node.item is Rubric)
            (id: node.id, name: node.name, depth: 0, path: node.path, item: node.item),
      ],
    );
    if (node == null || !mounted) return;
    setState(() {
      _birthTarget = node.id;
      if (_name.text.trim().isEmpty) _name.text = node.name;
    });
  }

  /// Le nom, puis le rond de couleur et l'icône (sauf pour une naissance).
  Widget _buildName() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nom *'),
            onChanged: (_) => setState(() {}), // (dés)active « Valider »
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: () async {
            final Color? picked = await ColorChoiceDialog.show(
              context,
              title: "Couleur de l'évènement",
              initial: Color(_color),
            );
            if (picked != null && mounted) setState(() => _color = picked.toARGB32());
          },
          icon: Icon(Icons.circle, color: Color(_color)),
          tooltip: "Couleur de l'évènement",
        ),
        // L'icône choisie, ou un dessin « ajouter » s'il n'y en a pas
        // (une naissance n'a pas d'icône)
        if (!_isBirth) IconButton(
          onPressed: () async {
            final picked = await showEventIconPicker(context, current: _icon, color: _color);
            if (picked != null && mounted) setState(() => _icon = picked.icon);
          },
          icon: _icon == null
              ? const Icon(Icons.add_location_alt_outlined)
              : EventIcon(design: _icon!, color: _color, size: 24),
          tooltip: "Icône de l'évènement",
        ),
      ],
    );
  }

  /// Début ou fin : la date, et l'heure à côté (dessous sur un petit écran ;
  /// cachée si l'évènement dure toute la journée). [timeWord] : le mot devant
  /// l'heure.
  Widget _buildMoment(
    String label,
    Widget date,
    TextEditingController hour,
    TextEditingController minute, {
    String timeWord = 'à',
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool wide = constraints.maxWidth >= 700;
        final Widget time = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(timeWord),
            const SizedBox(width: 8),
            _buildTimeField(hour),
            const Text(' h '),
            _buildTimeField(minute),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: date),
                  if (!_allDay) ...[const SizedBox(width: 24), time],
                ],
              )
            else ...[
              date,
              if (!_allDay) time,
            ],
          ],
        );
      },
    );
  }

  /// Un champ d'heure ou de minute.
  Widget _buildTimeField(TextEditingController controller) => SizedBox(
        width: 48,
        child: TextField(
          controller: controller,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(3),
          ],
          onChanged: (_) => setState(() {}), // vérifie l'heure
        ),
      );

  /// La description : barre d'outils et éditeur (comme WordEditDialog).
  List<Widget> _buildDescription() => [
        Listener(
          // Clic sur la barre alors que le curseur est dans un autre champ :
          // l'éditeur prend d'abord le focus
          onPointerDown: (_) {
            if (!_editorFocus.hasFocus) _editorFocus.requestFocus();
          },
          child: QuillToolbar(controller: _description, kind: TextToolbarKind.pinText),
        ),
        Container(
          height: 160,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            border: Border.all(color: MenuLook.text(context).withValues(alpha: 0.25)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: QuillEditor.basic(
            controller: _description,
            focusNode: _editorFocus,
            scrollController: _editorScroll,
            config: const QuillEditorConfig(
              expands: true, // clic n'importe où dans le cadre
              customStyleBuilder: textTextureStyle,
            ),
          ),
        ),
      ];


  //////////////////////////////////////////////////////
  //                 PLUS D'OPTIONS                   //
  //////////////////////////////////////////////////////

  Widget _buildMoreOptions() {
    // Déjà ouvert si l'évènement utilise une de ces options
    final bool used = _initial.place.isNotEmpty ||
        _initial.participants.isNotEmpty ||
        _initial.writtenParticipants.isNotEmpty ||
        _initial.links.isNotEmpty ||
        _initial.images.isNotEmpty;
    return ExpansionTile(
      title: const Text("Plus d'options"),
      subtitle: const Text('Lieu, participants, liens, images'),
      initiallyExpanded: used,
      shape: const Border(), // pas de traits au-dessus et en dessous
      controlAffinity: ListTileControlAffinity.leading,
      expandedAlignment: Alignment.centerLeft,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      children: [
        // ── Lieu : texte libre, et l'objet qu'il ouvre ──
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _place,
                decoration: const InputDecoration(labelText: 'Lieu'),
              ),
            ),
            const SizedBox(width: 8),
            if (_nodeOf(_placeTarget) case final ObjectNode node)
              Flexible(
                child: ObjectPill(
                  node: node,
                  onRemove: () => setState(() => _placeTarget = null),
                ),
              )
            else
              TextButton.icon(
                onPressed: _pickPlace,
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Relier'),
              ),
          ],
        ),
        _buildParticipants(),
        _buildTitle('Liens', _tree == null ? null : () => _pickObject(_links, 'Ajouter un lien')),
        Wrap(spacing: 8, runSpacing: 6, children: _buildPills(_links)),
        _buildTitle('Images', _addImage),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final String path in _images) _buildImage(path)],
        ),
      ],
    );
  }

  /// L'objet [id] (null : pas d'objet, ou pas encore lu).
  ObjectNode? _nodeOf(String? id) => _tree?.where((node) => node.id == id).firstOrNull;

  /// « Participants  + » : le titre d'une liste et son bouton d'ajout.
  Widget _buildTitle(String title, VoidCallback? onAdd) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Text(title),
            IconButton(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 18),
              tooltip: 'Ajouter',
            ),
          ],
        ),
      );

  /// Choisit un objet de l'appli à ajouter à la liste [ids] (participants ou
  /// liens).
  Future<void> _pickObject(List<String> ids, String title) async {
    final ObjectNode? node = await showObjectPicker(
      context,
      title: title,
      // Sans ceux qui y sont déjà
      tree: _tree!.where((node) => !ids.contains(node.id)).toList(),
    );
    if (node != null && mounted) setState(() => ids.add(node.id));
  }

  /// Les objets de la liste [ids], en pastilles.
  List<Widget> _buildPills(List<String> ids) => [
        for (final String id in ids)
          if (_nodeOf(id) case final ObjectNode node)
            ObjectPill(node: node, onRemove: () => setState(() => ids.remove(id))),
      ];

  /// Les participants : un nom à écrire (Entrée ou « + » l'ajoute), ou un
  /// objet de l'appli à relier.
  Widget _buildParticipants() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _participantName,
                decoration: InputDecoration(
                  labelText: 'Participants',
                  hintText: 'Écrire un nom',
                  suffixIcon: IconButton(
                    onPressed: () => setState(_addWrittenParticipant),
                    icon: const Icon(Icons.add, size: 18),
                    tooltip: 'Ajouter ce nom',
                  ),
                ),
                // Entrée ajoute le nom et garde le curseur, pour le suivant
                onEditingComplete: () => setState(_addWrittenParticipant),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _tree == null
                  ? null // objets pas encore lus
                  : () => _pickObject(_participants, 'Ajouter un participant'),
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Relier'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ..._buildPills(_participants),
            for (final String name in _writtenParticipants)
              ObjectPill.text(
                name,
                onRemove: () => setState(() => _writtenParticipants.remove(name)),
              ),
          ],
        ),
      ],
    );
  }

  /// Ajoute le nom écrit dans le champ (rien s'il est vide ou déjà là).
  void _addWrittenParticipant() {
    final String name = _participantName.text.trim();
    if (name.isNotEmpty && !_writtenParticipants.contains(name)) _writtenParticipants.add(name);
    _participantName.clear();
  }

  /// « Relier » : choisit l'objet du lieu. Lieu encore vide : il prend le
  /// nom de l'objet.
  Future<void> _pickPlace() async {
    final List<ObjectNode>? tree = _tree;
    if (tree == null) return;
    final ObjectNode? node = await showObjectPicker(context, title: 'Relier le lieu', tree: tree);
    if (node == null || !mounted) return;
    setState(() {
      _placeTarget = node.id;
      if (_place.text.trim().isEmpty) _place.text = node.name;
    });
  }

  Future<void> _addImage() async {
    final String? path = await pickAndCropImage(context);
    if (path == null || !mounted || _images.contains(path)) return;
    setState(() => _images.add(path));
  }

  /// Une image en petit, avec une croix pour l'enlever.
  Widget _buildImage(String path) {
    return Stack(
      children: [
        Image.file(
          File(path),
          height: 80,
          cacheHeight: 160, // décodée petite : moins de mémoire
          errorBuilder: (_, _, _) => const ImageNotFound(width: 80, height: 80),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: () => setState(() => _images.remove(path)),
              customBorder: const CircleBorder(),
              child: const Tooltip(
                message: 'Enlever',
                child: Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
