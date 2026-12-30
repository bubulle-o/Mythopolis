import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/rubric_category.dart';
import 'package:mythopolis/models/rubric_choice.dart';
import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_line.dart';
import 'package:mythopolis/models/rubric_row.dart';
import 'package:mythopolis/models/rubric_tab.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/screens/modify_rubric_template_screen.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/calendar_date_dialog.dart';
import 'package:mythopolis/screens/widgets/confirm_delete_dialog.dart';
import 'package:mythopolis/screens/widgets/empty_photo_shape.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/photo_in_shape.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/screens/widgets/rubric_card_layout.dart';
import 'package:mythopolis/screens/widgets/rubric_gauge_bar.dart';
import 'package:mythopolis/screens/widgets/rubric_look.dart';
import 'package:mythopolis/screens/widgets/save_before_leaving.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/rubric_date_service.dart';
import 'package:mythopolis/services/rubric_service.dart';
import 'package:mythopolis/services/rubric_template_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Une rubrique : son nom en grand titre centré (police des titres, pas
/// dans la barre du haut), puis les catégories et les
/// champs de sa template (lus à chaque ouverture : la rubrique suit sa
/// template en direct).
///
/// Deux modes :
/// - LECTURE : seuls les champs remplis s'affichent ; une catégorie sans
///   champ rempli disparaît ; tout vide → un message. Les liens sont
///   cliquables.
/// - ÉDITION : tous les champs ; une barre d'outils fixe en haut agit sur
///   le champ texte où l'on écrit ; tout est enregistré pendant la frappe.
///   Bouton « Modifier la template ».
/// Dans les deux modes, un clic sur le titre d'une catégorie la replie
/// (tout est déplié à l'ouverture).
/// (Apparence provisoire : widgets Flutter simples.)
class RubricScreen extends StatefulWidget {
  final Rubric rubric;
  /// true : s'ouvre directement en édition (juste après la création).
  final bool startInEditMode;

  const RubricScreen({super.key, required this.rubric, this.startInEditMode = false});

  @override
  State<RubricScreen> createState() => _RubricScreenState();
}

class _RubricScreenState extends State<RubricScreen> {

  // Délai entre la dernière frappe et l'enregistrement
  static const Duration _saveDelay = Duration(milliseconds: 500);

  final RubricService _service = RubricService();

  // ── Données ──
  late Rubric _rubric = widget.rubric;
  // Les onglets de la template, de gauche à droite
  List<RubricTab> _tabs = [];
  // Toutes les catégories : onglet par onglet, de haut en bas
  List<RubricCategory> _categories = [];
  // Les lignes de chaque catégorie (id de catégorie → champs seuls et
  // grilles, de haut en bas)
  Map<String, List<RubricLine>> _lines = {};
  // Les lignes de chaque tableau de cette rubrique (id du tableau → ses
  // lignes, de haut en bas)
  Map<String, List<RubricRow>> _rows = {};
  // Les calendriers des champs Date (id → calendrier et ses calculs)
  Map<String, CalendarWithMath> _calendars = {};
  bool _loaded = false;

  // ── État de l'écran ──
  late bool _editMode = widget.startInEditMode;
  // Rubrique du tutoriel : lecture seule, sans crayon
  bool get _isLocked => isTutorialId(widget.rubric.id);
  final Set<String> _collapsed = {}; // catégories repliées
  // Onglet affiché (null = le premier ; voir _buildContent). À
  // l'ouverture : toujours le premier.
  String? _tabId;

  // ── Un éditeur par case à remplir ──
  // Une case = un champ seul, ou un champ dans UNE ligne de tableau. Les
  // tables ci-dessous sont rangées par CLÉ de case (voir _key) : l'id du
  // champ, suivi de celui de la ligne pour une case de tableau.
  // Champs texte : un QuillController (lecture ou édition selon le mode)
  final Map<String, QuillController> _quill = {};
  // Champs nombre : un TextEditingController
  final Map<String, TextEditingController> _numbers = {};
  // Focus de chaque champ (pour savoir sur quel texte agit la barre d'outils)
  final Map<String, FocusNode> _focus = {};
  // Enregistrements en attente (un minuteur par champ)
  final Map<String, Timer> _pendingSaves = {};
  // Cases dont la dernière valeur n'a pas pu être enregistrée (leurs clés) :
  // _saveAll les réessaie
  final Set<String> _failedSaves = {};
  // La dernière écriture demandée : elles se font l'une après l'autre, donc
  // attendre celle-ci, c'est les attendre toutes
  Future<void> _lastWrite = Future.value();
  // Fermeture de l'appli (croix) : enregistre d'abord ce qui est en attente
  late final AppLifecycleListener _exitListener;
  // true pendant qu'on quitte l'écran (un double clic sur « retour » ne
  // doit pas fermer aussi l'écran d'en dessous)
  bool _leaving = false;
  // Champs photo dont la photo est en cours de traitement
  final Set<String> _processingPhotos = {};
  // Jauge dont on tape x en ce moment (null = aucune), et sa case
  String? _typingGauge;
  final TextEditingController _gaugeInput = TextEditingController();
  final FocusNode _gaugeFocus = FocusNode();
  // Abonnements aux changements des textes Quill
  final List<StreamSubscription> _subscriptions = [];

  // Éditeur texte où l'on écrit en dernier : celui de la barre d'outils.
  // (Un éditeur vide tant qu'aucun champ texte n'a été cliqué.)
  QuillController _toolbarController = QuillController.basic();


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // Date de dernière modification (tri des dossiers)
    LastModified.touch('rubrics', widget.rubric.id);
    // Saisie de x d'une jauge : un clic ailleurs (perte du focus) valide
    _gaugeFocus.addListener(() {
      if (!_gaugeFocus.hasFocus) _commitGaugeTyping();
    });
    // Fermeture de l'appli : enregistrer d'abord (en cas d'échec, « Rester »
    // la laisse ouverte)
    _exitListener = AppLifecycleListener(
      onExitRequested: () async => await saveBeforeLeaving(context, _saveAll)
          ? AppExitResponse.exit
          : AppExitResponse.cancel,
    );
    _load();
  }

  /// (Re)lit la rubrique (valeurs) et la structure de sa template, puis
  /// crée les éditeurs des champs qui n'en ont pas encore.
  Future<void> _load() async {
    try {
      final Rubric rubric = await _service.loadRubric(widget.rubric.id);
      final RubricTemplateService templates = RubricTemplateService();
      final List<RubricTab> tabs = await templates.getTabs(rubric.templateId);
      final List<RubricCategory> categories = await templates.getCategories(rubric.templateId);
      final Map<String, List<RubricLine>> lines = {
        for (final RubricCategory category in categories)
          category.id: await templates.getLines(category.id),
      };
      final Map<String, List<RubricRow>> rows = await _service.getRows(rubric.id);
      final Map<String, CalendarWithMath> calendars = await _loadCalendars(lines.values);
      if (!mounted) return;
      setState(() {
        _rubric = rubric;
        _tabs = tabs;
        _categories = categories;
        _lines = lines;
        _rows = rows;
        _calendars = calendars;
        _loaded = true;
        _createEditors();
      });
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Lit les calendriers utilisés par les champs Date des lignes [lines]
  /// (aucun champ Date : rien à lire).
  Future<Map<String, CalendarWithMath>> _loadCalendars(Iterable<List<RubricLine>> lines) async {
    final Set<String> ids = {
      for (final RubricLine line in lines.expand((list) => list))
        for (final RubricField field in switch (line) {
          RubricFieldLine(:final field) => [field],
          RubricGridLine() => line.fields,
        })
          if (field.type == RubricFieldType.date) ?field.calendarId,
    };
    if (ids.isEmpty) return {};
    return {
      for (final Calendar calendar in await CalendarService().getAllCalendars())
        if (ids.contains(calendar.id))
          calendar.id: (
            calendar: calendar,
            calendarMath: CalendarMath(await CalendarService().loadSettings(calendar.id)),
          ),
    };
  }

  /// Tous les champs, dans l'ordre d'affichage (de haut en bas, et de
  /// gauche à droite dans une grille), chacun suivi de sa petite valeur
  /// s'il en a une.
  List<RubricField> get _allFields => [
        for (final RubricCategory category in _categories)
          for (final RubricLine line in _lines[category.id] ?? const <RubricLine>[])
            for (final RubricField field in switch (line) {
              RubricFieldLine(:final field) => [field],
              RubricGridLine() => line.fields,
            }) ...[
              field,
              if (field.small != null) field.small!,
            ],
      ];

  /// Toutes les cases à remplir : (champ, ligne de tableau). Un champ seul
  /// (et sa petite valeur) : une case, ligne null. Un champ de tableau (et
  /// sa petite valeur) : une case par ligne du tableau.
  List<(RubricField, String?)> get _allSlots => [
        for (final RubricCategory category in _categories)
          for (final RubricLine line in _lines[category.id] ?? const <RubricLine>[])
            ...switch (line) {
              RubricFieldLine(:final field) => [
                  (field, null),
                  if (field.small != null) (field.small!, null),
                ],
              RubricGridLine(:final grid) => [
                  for (final RubricRow row in _rows[grid.id] ?? const <RubricRow>[])
                    for (final RubricField field in line.fields) ...[
                      (field, row.id),
                      if (field.small != null) (field.small!, row.id),
                    ],
                ],
            },
      ];

  /// La clé d'une case : celle de sa valeur (voir Rubric.valueKey).
  String _key(RubricField field, [String? rowId]) => Rubric.valueKey(field.id, rowId);

  /// La case d'une clé : (champ, ligne) ; null si le champ n'existe plus.
  (RubricField, String?)? _slotOf(String key) {
    final int at = key.indexOf('@');
    final RubricField? field = _fieldById(at < 0 ? key : key.substring(0, at));
    if (field == null) return null;
    return (field, at < 0 ? null : key.substring(at + 1));
  }

  /// La ligne a-t-elle quelque chose d'écrit ? (Lecture : sinon elle est
  /// cachée. Un tableau s'affiche dès qu'UNE de ses lignes est remplie.)
  bool _lineIsFilled(RubricLine line) => switch (line) {
        RubricFieldLine(:final field) => _isFilled(field),
        RubricGridLine(:final grid) => (_rows[grid.id] ?? const <RubricRow>[])
            .any((row) => _rowIsFilled(line, row)),
      };

  /// Une ligne de tableau a-t-elle quelque chose d'écrit dans une de ses
  /// cases ? (Lecture : sinon elle est cachée.)
  bool _rowIsFilled(RubricGridLine line, RubricRow row) =>
      line.fields.any((field) => _isFilled(field, row.id));

  /// Crée l'éditeur de chaque case qui n'en a pas (à l'ouverture, pour un
  /// champ ajouté à la template entre-temps, ou une ligne de tableau
  /// ajoutée).
  void _createEditors() {
    for (final (RubricField field, String? rowId) in _allSlots) {
      final String key = _key(field, rowId);
      _focus.putIfAbsent(key, FocusNode.new);
      final String? value = _rubric.values[key];
      // Photo et menu déroulant : pas d'éditeur (on choisit un fichier,
      // voir _pickPhoto, ou un choix, voir _setChoice)
      // (Jauge : ses boutons − / +, et une case commune pour taper x,
      // voir _buildGauge)
      // (Date : choisie dans une fenêtre, voir _pickDate)
      if (field.type == RubricFieldType.photo ||
          field.type == RubricFieldType.choice ||
          field.type == RubricFieldType.date ||
          field.type == RubricFieldType.gauge) {
        continue;
      }

      if (field.type == RubricFieldType.number || field.type == RubricFieldType.plainText) {
        // Nombre, ou texte simple (petite valeur) : une case de texte
        // sans mise en forme
        if (_numbers.containsKey(key)) continue;
        // (Un champ passé de texte à nombre garde sa valeur : on montre
        // alors le texte brut, sans mise en forme)
        _numbers[key] = TextEditingController(text: _plainTextOf(value));
      } else {
        if (_quill.containsKey(key)) continue;
        // Copier-coller sous Windows, sans les images (voir quill_clipboard.dart)
        final QuillController controller = TextOnlyQuillController(
          document: _documentOf(value),
          selection: const TextSelection.collapsed(offset: 0),
          readOnly: !_editMode,
        );
        _quill[key] = controller;
        // Chaque changement du texte → enregistrement un peu plus tard
        _subscriptions.add(controller.document.changes.listen((_) {
          final RubricField? current = _fieldById(field.id); // type à jour
          if (current != null) _scheduleSave(current, rowId);
        }));
        // Cette case reçoit le focus → la barre d'outils agit sur elle
        _focus[key]!.addListener(() {
          if (_focus[key]!.hasFocus && mounted) {
            setState(() => _toolbarController = controller);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _exitListener.dispose();
    // Enregistre tout de suite ce qui était encore en attente
    for (final MapEntry<String, Timer> pending in _pendingSaves.entries.toList()) {
      pending.value.cancel();
      final slot = _slotOf(pending.key);
      if (slot != null) _saveNow(slot.$1, slot.$2);
    }
    for (final StreamSubscription subscription in _subscriptions) {
      subscription.cancel();
    }
    for (final QuillController controller in _quill.values) {
      controller.dispose();
    }
    for (final TextEditingController controller in _numbers.values) {
      controller.dispose();
    }
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    _gaugeInput.dispose();
    _gaugeFocus.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                VALEURS ET DOCUMENTS              //
  //////////////////////////////////////////////////////

  /// Une valeur enregistrée → document Quill. Valeur qui n'est pas du
  /// Delta JSON (ex. un ancien nombre) → texte simple.
  Document _documentOf(String? value) {
    if (value == null || value.isEmpty) return Document();
    try {
      return Document.fromJson(jsonDecode(value) as List);
    } catch (_) {
      return Document()..insert(0, value);
    }
  }

  /// Une valeur enregistrée → texte simple (pour un champ nombre).
  String _plainTextOf(String? value) {
    if (value == null || value.isEmpty) return '';
    return _documentOf(value).toPlainText().trim();
  }

  /// Le champ [id] (null s'il n'existe plus).
  RubricField? _fieldById(String id) {
    for (final RubricField field in _allFields) {
      if (field.id == id) return field;
    }
    return null;
  }

  /// La valeur à enregistrer pour [field] (dans la ligne de tableau
  /// [rowId], s'il y en a une), d'après son éditeur (null = case vide).
  String? _currentValue(RubricField field, [String? rowId]) {
    final String key = _key(field, rowId);
    // Photo : le chemin du fichier, enregistré dès qu'il est choisi
    if (field.type == RubricFieldType.photo) return _rubric.values[key];
    // Jauge : x tel qu'enregistré (null = jamais touchée : x vaut y)
    if (field.type == RubricFieldType.gauge) return _rubric.values[key];
    // Menu déroulant : l'id du choix, seulement s'il existe encore
    if (field.type == RubricFieldType.choice) {
      final String? id = _rubric.values[key];
      return field.choiceById(id) == null ? null : id;
    }
    // Date : seulement si c'en est une, et si son calendrier existe encore
    if (field.type == RubricFieldType.date) {
      final String? value = _rubric.values[key];
      return _calendars[field.calendarId] == null || RubricDateService.decode(value) == null
          ? null
          : value;
    }
    if (field.type == RubricFieldType.number) {
      final String text = _numbers[key]?.text.trim() ?? '';
      // Seulement un vrai nombre : « - » ou « . » tout seuls (nombre pas
      // encore fini d'écrire) comptent comme vide
      return double.tryParse(text) == null ? null : text;
    }
    if (field.type == RubricFieldType.plainText) {
      final String text = _numbers[key]?.text.trim() ?? '';
      return text.isEmpty ? null : text;
    }
    final QuillController? controller = _quill[key];
    if (controller == null || controller.document.toPlainText().trim().isEmpty) return null;
    return jsonEncode(controller.document.toDelta().toJson());
  }

  /// La case a-t-elle quelque chose d'écrit ? (Lecture : sinon elle est
  /// cachée.) Une jauge est toujours affichée (x vaut y tant qu'on n'y a
  /// pas touché).
  bool _isFilled(RubricField field, [String? rowId]) =>
      field.type == RubricFieldType.gauge || _currentValue(field, rowId) != null;


  //////////////////////////////////////////////////////
  //                 ENREGISTREMENT                   //
  //////////////////////////////////////////////////////

  /// Une frappe dans [field] (ligne de tableau [rowId]) : on attend un
  /// peu (d'autres frappes peuvent suivre), puis on enregistre.
  void _scheduleSave(RubricField field, [String? rowId]) {
    if (!_editMode) return; // lecture : rien ne change
    final String key = _key(field, rowId);
    _pendingSaves[key]?.cancel();
    _pendingSaves[key] = Timer(_saveDelay, () => _saveNow(field, rowId));
  }

  /// Enregistre tout de suite la valeur de [field] (ligne de tableau
  /// [rowId]).
  Future<void> _saveNow(RubricField field, [String? rowId]) async {
    final String key = _key(field, rowId);
    _pendingSaves.remove(key);
    final String? value = _currentValue(field, rowId);
    // Mémorisée aussi ici (pour la lecture)
    if (value == null) {
      _rubric.values.remove(key);
    } else {
      _rubric.values[key] = value;
    }
    await _writeValue(field, value, rowId);
  }

  /// Écrit [value] dans la base, après les écritures déjà demandées. En cas
  /// d'erreur : un message, et la case est retenue dans [_failedSaves].
  Future<void> _writeValue(RubricField field, String? value, String? rowId) {
    final String key = _key(field, rowId);
    return _lastWrite = _lastWrite.then((_) async {
      try {
        await _service.setValue(_rubric.id, field.id, value, rowId: rowId);
        _failedSaves.remove(key);
      } catch (e) {
        _failedSaves.add(key);
        if (mounted) _showError(e);
      }
    });
  }

  /// Enregistre tout ce qui ne l'est pas encore : la jauge en train d'être
  /// tapée, les cases en attente, et celles qui ont échoué. Retourne true si
  /// tout est enregistré (voir saveBeforeLeaving).
  Future<bool> _saveAll() async {
    _commitGaugeTyping();
    for (final String key in {..._pendingSaves.keys, ..._failedSaves}) {
      _pendingSaves.remove(key)?.cancel();
      final slot = _slotOf(key);
      if (slot == null) {
        _failedSaves.remove(key); // le champ n'existe plus
      } else {
        _saveNow(slot.$1, slot.$2); // (attendu juste en dessous)
      }
    }
    await _lastWrite;
    return _failedSaves.isEmpty;
  }


  //////////////////////////////////////////////////////
  //              LIGNES DES TABLEAUX                 //
  //////////////////////////////////////////////////////

  /// « + Ligne » : une ligne vide à la fin du tableau [gridId].
  Future<void> _addRow(String gridId) async {
    try {
      final RubricRow row = await _service.addRow(_rubric.id, gridId);
      if (!mounted) return;
      setState(() {
        _rows.putIfAbsent(gridId, () => []).add(row);
        _createEditors(); // les éditeurs des cases de la nouvelle ligne
      });
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Poubelle : supprime la ligne [row] et ses valeurs. Confirmation
  /// seulement si une de ses cases est remplie (une jauge jamais touchée
  /// compte comme vide).
  Future<void> _deleteRow(RubricRow row) async {
    final bool hasValues = _allSlots
        .any((slot) => slot.$2 == row.id && _currentValue(slot.$1, slot.$2) != null);
    if (hasValues) {
      final bool confirmed = await confirmDelete(
        context,
        title: 'Supprimer cette ligne ?',
        message: "Ce qu'elle contient sera effacé. Cette action est irréversible.",
      );
      if (!confirmed || !mounted) return;
    }

    // Ses enregistrements en attente sont annulés (sinon ils
    // réécriraient des valeurs dans une ligne supprimée)
    final String suffix = '@${row.id}';
    for (final String key in _pendingSaves.keys.where((k) => k.endsWith(suffix)).toList()) {
      _pendingSaves.remove(key)?.cancel();
    }
    await _lastWrite; // une écriture en cours se termine avant
    try {
      await _service.deleteRow(row);
      _failedSaves.removeWhere((key) => key.endsWith(suffix)); // plus rien à réessayer
      if (!mounted) return;
      setState(() {
        _rows[row.gridId]?.removeWhere((r) => r.id == row.id);
        _rubric.values.removeWhere((key, _) => key.endsWith(suffix));
      });
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Ligne glissée (poignée ≡) de la place [from] à la place [to] du
  /// tableau [gridId] : l'ordre est enregistré tout de suite.
  Future<void> _moveRow(String gridId, int from, int to) async {
    final List<RubricRow> rows = _rows[gridId] ?? [];
    if (from < 0 || from >= rows.length) return;
    setState(() => rows.insert(to.clamp(0, rows.length - 1), rows.removeAt(from)));
    try {
      await _service.saveRowOrder([for (final RubricRow row in rows) row.id]);
    } catch (e) {
      if (mounted) _showError(e);
    }
  }


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Retour (édition) : enregistre, puis ferme l'écran.
  Future<void> _leave() async {
    if (_leaving) return; // déjà en train de quitter
    _leaving = true;
    final bool canLeave = await saveBeforeLeaving(context, _saveAll);
    if (!mounted) return;
    if (canLeave) {
      Navigator.pop(context);
    } else {
      _leaving = false; // « Rester »
    }
  }

  /// Rouvre la rubrique telle qu'elle est dans la base. Sert après « Quitter
  /// sans enregistrer » : les cases ne doivent plus montrer ce qui a été
  /// abandonné.
  void _reopen({required bool editMode}) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => RubricScreen(rubric: _rubric, startInEditMode: editMode),
      ),
    );
  }

  /// Passe de lecture à édition, ou l'inverse.
  Future<void> _toggleMode() async {
    if (!await saveBeforeLeaving(context, _saveAll) || !mounted) return; // « Rester »
    if (_failedSaves.isNotEmpty) return _reopen(editMode: !_editMode); // abandonné
    setState(() {
      _editMode = !_editMode;
      for (final QuillController controller in _quill.values) {
        controller.readOnly = !_editMode;
      }
    });
  }

  /// « Modifier la template » : ouvre son éditeur ; au retour, la
  /// rubrique relit sa structure (nouveaux champs, ordre…).
  Future<void> _openTemplate() async {
    if (!await saveBeforeLeaving(context, _saveAll)) return; // « Rester »
    // « Quitter sans enregistrer » : ce qui a échoué est abandonné
    final bool abandoned = _failedSaves.isNotEmpty;
    _failedSaves.clear();
    try {
      final RubricTemplate template = await RubricTemplateService().loadTemplate(_rubric.templateId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => ModifyRubricTemplateScreen(template: template)),
      );
      if (!mounted) return;
      if (abandoned) return _reopen(editMode: true);
      await _load();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Replie ou déplie une catégorie.
  void _toggleCategory(String id) {
    setState(() => _collapsed.contains(id) ? _collapsed.remove(id) : _collapsed.add(id));
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // Le fond est SOUS tout l'écran, barre du haut comprise : la barre est
    // transparente (pas de bande violette), on voit le fond à travers.
    // PopScope : en édition, le retour passe par _leave, qui enregistre
    // d'abord (en lecture, il n'y a rien à enregistrer : retour normal).
    return PopScope(
      canPop: !_editMode,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Stack(
        children: [
          // Fond : le fond classique de l'accueil et des dossiers
          // (background.jpg du thème), répété vers le bas si besoin
          const Positioned.fill(child: BandBackground(repeat: true)),
          AppShortcuts(
            onToggleEdit: _isLocked ? null : _toggleMode, // Ctrl+E
            child: _buildScaffold(),
          ),
        ],
      ),
    );
  }

  /// L'écran lui-même, transparent, posé sur le fond (voir build).
  Widget _buildScaffold() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      // Pas de titre dans la barre : le nom est en haut du contenu
      appBar: AppBar(
        // Transparente, sans ombre ni teinte, même quand on fait défiler
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          // Édition seulement : raccourci vers la template (sauf celle du
          // tutoriel, qui ne se modifie pas)
          if (_editMode && !isTutorialId(_rubric.templateId))
            TextButton.icon(
              onPressed: _openTemplate,
              icon: const Icon(Icons.edit_note),
              label: const Text('Modifier la template'),
            ),
          // Changer de mode
          if (!_isLocked)
            IconButton(
              // En édition : l'œil, comme dans les notes (même icône, même nom)
              tooltip: _editMode ? 'Mode lecture (Ctrl+E)' : 'Éditer (Ctrl+E)',
              icon: Icon(_editMode ? Icons.remove_red_eye_rounded : Icons.edit),
              onPressed: _toggleMode,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Barre d'outils fixe (édition) : celle du remplissage
                // des zones de texte des fiches
                if (_editMode)
                  QuillToolbar(controller: _toolbarController, kind: TextToolbarKind.pinText),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: _buildContent(),
                  ),
                ),
              ],
            ),
    );
  }

  /// Les catégories visibles de l'onglet [tabId] : toutes en édition ;
  /// en lecture, seulement celles qui ont au moins un champ rempli.
  List<RubricCategory> _visibleCategories(String tabId) => [
        for (final RubricCategory category in _categories)
          if (category.tabId == tabId &&
              (_editMode || (_lines[category.id] ?? const []).any(_lineIsFilled)))
            category,
      ];

  /// Le titre, la barre d'onglets (s'il y a au moins 2 onglets à
  /// montrer), puis les catégories visibles de l'onglet affiché.
  Widget _buildContent() {
    // Onglets montrés : ceux qui ont au moins une catégorie visible (un
    // onglet sans catégorie n'apparaît jamais ; en lecture, un onglet
    // sans rien de rempli non plus)
    final List<RubricTab> tabs = [
      for (final RubricTab tab in _tabs)
        if (_visibleCategories(tab.id).isNotEmpty) tab,
    ];
    // L'onglet affiché : celui choisi, ou le premier montré (s'il vient
    // d'être caché, ou à l'ouverture)
    final RubricTab? current =
        tabs.isEmpty ? null : tabs.firstWhere((t) => t.id == _tabId, orElse: () => tabs.first);
    final List<RubricCategory> visible = current == null ? const [] : _visibleCategories(current.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Grand titre centré : le nom de la rubrique, dans la police des
        // titres (celle du nom des notes dans leur bande du haut)
        Text(
          _rubric.name,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 36, color: Colors.amber, fontFamily: kTitleFont),
        ),
        const Divider(color: Colors.amber, thickness: 2),
        // Un seul onglet à montrer : pas de barre
        if (tabs.length >= 2) _buildTabBar(tabs, current),
        const SizedBox(height: 8),
        if (visible.isEmpty && !_editMode)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Cette rubrique est vide. Passe en édition pour la remplir.',
              textAlign: TextAlign.center,
            ),
          ),
        // Les cartes, rangées toutes seules selon leur largeur (voir
        // RubricCardLayout)
        RubricCardLayout(
          widths: [for (final RubricCategory category in visible) category.width],
          children: [for (final RubricCategory category in visible) _buildCategory(category)],
        ),
      ],
    );
  }

  /// La barre d'onglets : un bouton par onglet montré ; celui affiché est
  /// souligné en jaune. Clic = afficher cet onglet. Trop d'onglets pour
  /// la largeur : ils passent à la ligne.
  Widget _buildTabBar(List<RubricTab> tabs, RubricTab? current) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          for (final RubricTab tab in tabs)
            InkWell(
              onTap: () => setState(() => _tabId = tab.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: tab.id == current?.id ? Colors.amber : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  tab.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: tab.id == current?.id ? FontWeight.bold : FontWeight.normal,
                    color: tab.id == current?.id ? Colors.amber : null,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Une catégorie, dans sa carte : son titre (clic = replier), puis ses
  /// lignes. Fond de la carte : le marbre sombre (dark_theme/back.jpg),
  /// coins arrondis, fin bord gris.
  Widget _buildCategory(RubricCategory category) {
    final bool collapsed = _collapsed.contains(category.id);
    final List<RubricLine> lines = (_lines[category.id] ?? const <RubricLine>[])
        .where((line) => _editMode || _lineIsFilled(line)) // lecture : remplies
        .toList();

    // Le cadre de la carte (voir rubric_look.dart)
    return RubricCardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => _toggleCategory(category.id),
            child: Row(
              children: [
                Icon(collapsed ? Icons.chevron_right : Icons.expand_more, color: Colors.amber),
                Text(
                  category.name,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.amber),
                ),
              ],
            ),
          ),
          // Barre jaune sous le nom (toute la largeur de la carte)
          const RubricCategoryBar(),
          if (!collapsed)
            // LayoutBuilder : la largeur de la carte, pour aligner les
            // réponses (voir rubricAnswerColumns, dans rubric_look.dart ;
            // TOUTES les lignes comptent, même celles cachées en lecture)
            LayoutBuilder(
              builder: (context, constraints) {
                final Map<String, double> columns = rubricAnswerColumns(
                    context, _lines[category.id] ?? const <RubricLine>[], constraints.maxWidth);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _buildLines(category, lines, columns),
                );
              },
            ),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                LIGNES D'UNE CATÉGORIE            //
  //////////////////////////////////////////////////////

  /// Les lignes d'une catégorie. Les tuiles qui se suivent sont réunies :
  /// elles se mettent côte à côte, passent à la ligne quand il n'y a plus
  /// de place, et chaque rangée est répartie sur toute la largeur (espaces
  /// égaux). Un champ en ligne ou une grille coupe la série.
  /// [columns] : où commencent les réponses des textes et menus (voir
  /// _answerColumns).
  List<Widget> _buildLines(RubricCategory category, List<RubricLine> lines, Map<String, double> columns) {
    final List<Widget> widgets = [];
    final List<RubricField> tiles = []; // série de tuiles en cours

    // La série en cours devient un bloc de tuiles
    void flushTiles() {
      if (tiles.isEmpty) return;
      widgets.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: double.infinity, // la rangée prend toute la carte
          child: Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 8,
            runSpacing: 8,
            children: [for (final RubricField field in tiles) _buildTile(field)],
          ),
        ),
      ));
      tiles.clear();
    }

    for (final RubricLine line in lines) {
      if (line is RubricFieldLine && line.field.isTile) {
        tiles.add(line.field);
        continue;
      }
      flushTiles();
      widgets.add(switch (line) {
        RubricFieldLine(:final field) => _buildField(field, columns[field.id]),
        final RubricGridLine grid => _buildTable(category, grid),
      });
    }
    flushTiles();
    return widgets;
  }

  //////////////////////////////////////////////////////
  //                   TABLEAU                        //
  //////////////////////////////////////////////////////

  // Trait entre les lignes d'un tableau (et sous ses libellés) : fin,
  // plus foncé que le gris des anciennes colonnes
  static final Color _tableLine = Colors.grey.shade700;
  // Taille des libellés du tableau (un peu plus gros que les valeurs, 14)
  static const double _tableHeaderSize = 16;
  // Largeur de la poignée ≡ (à gauche) et de la poubelle (à droite) des
  // lignes, en édition
  static const double _rowHandleWidth = 32;
  static const double _rowDeleteWidth = 40;

  /// Un tableau (« grille » dans le code) :
  /// - en haut, une seule fois : le libellé de chaque colonne, centré, en
  ///   gras, un peu plus gros que les valeurs ;
  /// - puis ses lignes (propres à cette rubrique) : juste les valeurs,
  ///   alignées à gauche dans leur colonne (largeurs de la template) ;
  /// - un fin trait foncé sous les libellés et entre chaque ligne.
  /// Édition : poignée ≡ à gauche de chaque ligne (glisser pour la
  /// déplacer), poubelle à droite, et « + Ligne » sous le tableau.
  /// Lecture : seulement les lignes remplies (le tableau entier est caché
  /// s'il n'en a aucune, voir _lineIsFilled).
  Widget _buildTable(RubricCategory category, RubricGridLine line) {
    final String gridId = line.grid.id;
    final List<double> widths = line.grid.cellWidths;
    final List<RubricRow> rows = [
      for (final RubricRow row in _rows[gridId] ?? const <RubricRow>[])
        if (_editMode || _rowIsFilled(line, row)) row,
    ];

    // Les colonnes, côte à côte : chacune prend sa part de la largeur
    // (flex = sa largeur en millièmes)
    Widget columnsRow(Widget Function(int column) cell) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int c = 0; c < line.cells.length; c++)
              Expanded(
                flex: math.max(1, (widths[c] * 1000).round()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: cell(c),
                ),
              ),
          ],
        );

    // Ligne des libellés (en édition : décalée comme les lignes, qui ont
    // leur poignée et leur poubelle)
    final Widget header = Row(
      children: [
        if (_editMode) const SizedBox(width: _rowHandleWidth),
        Expanded(
          child: columnsRow((c) {
            final RubricField? field = line.cells[c];
            return Text(
              field?.label ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: _tableHeaderSize, fontWeight: FontWeight.bold),
            );
          }),
        ),
        if (_editMode) const SizedBox(width: _rowDeleteWidth),
      ],
    );

    // Une ligne : le trait au-dessus, puis ses cases
    Widget rowWidget(RubricRow row, int index) => Column(
          key: ValueKey(row.id),
          mainAxisSize: MainAxisSize.min,
          children: [
            Divider(height: 1, thickness: 1, color: _tableLine),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editMode)
                  SizedBox(
                    width: _rowHandleWidth,
                    // Poignée : on la tire pour déplacer la ligne
                    child: ReorderableDragStartListener(
                      index: index,
                      child: const MouseRegion(
                        cursor: SystemMouseCursors.move,
                        child: Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.drag_handle, size: 18),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: columnsRow((c) {
                    final RubricField? field = line.cells[c];
                    if (field == null) return const SizedBox.shrink(); // colonne vide
                    return _buildTableCell(category, field, row.id);
                  }),
                ),
                if (_editMode)
                  SizedBox(
                    width: _rowDeleteWidth,
                    child: IconButton(
                      tooltip: 'Supprimer la ligne',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => _deleteRow(row),
                    ),
                  ),
              ],
            ),
          ],
        );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          if (!_editMode)
            for (int i = 0; i < rows.length; i++) rowWidget(rows[i], i)
          else ...[
            // Les lignes, déplaçables par leur poignée
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(), // la page défile
              buildDefaultDragHandles: false, // nos poignées ≡
              // [to] : la place finale (Flutter tient déjà compte du retrait)
              onReorderItem: (from, to) {
                if (from != to) _moveRow(gridId, from, to);
              },
              children: [for (int i = 0; i < rows.length; i++) rowWidget(rows[i], i)],
            ),
            Divider(height: 1, thickness: 1, color: _tableLine),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _addRow(gridId),
                icon: const Icon(Icons.add),
                label: const Text('Ligne'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// La valeur d'une case de tableau (champ [field], ligne [rowId]),
  /// sans libellé (il est en haut de la colonne), alignée à gauche. Un
  /// texte et une jauge prennent toute la largeur de la colonne. En
  /// lecture, une case vide reste vide.
  Widget _buildTableCell(RubricCategory category, RubricField field, String rowId) {
    if (!_editMode && !_isFilled(field, rowId)) return const SizedBox.shrink();
    Widget left(Widget child) => Align(alignment: Alignment.centerLeft, child: child);
    if (field.isTile) return left(_buildTile(field, rowId: rowId));
    return switch (field.type) {
      // Nombre : centré dans sa colonne
      RubricFieldType.number => Center(child: _buildNumber(field, rowId: rowId)),
      // Menu déroulant, date et photo : centrés dans leur colonne
      RubricFieldType.choice => Center(child: _buildChoice(field, rowId: rowId)),
      RubricFieldType.date => Center(child: _buildDate(field, rowId: rowId)),
      RubricFieldType.photo => _buildPhoto(field, rowId: rowId),
      RubricFieldType.gauge => _buildGauge(field, rowId: rowId, showLabel: false),
      _ => _buildText(field, rowId: rowId),
    };
  }

  /// Un champ seul sur sa ligne :
  /// - nombre : libellé en gras à gauche, le nombre dans sa boîte alignée
  ///   à droite (comme une liste de compétences) ;
  /// - texte, menu déroulant et date : libellé en gras à gauche, la réponse
  ///   commence à [column] px (alignée avec ses voisines, voir
  ///   _answerColumns) ;
  /// - photo : la photo seule, centrée (pas de libellé).
  Widget _buildField(RubricField field, [double? column]) {
    // (Toujours donnée pour un texte ou un menu ; 160 px par sécurité)
    final double answerAt = column ?? 160;
    if (field.type == RubricFieldType.photo) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: _buildPhoto(field),
      );
    }
    // Jauge : « Libellé x/y » centré au-dessus, la barre sur toute la
    // largeur (tout est dans _buildGauge)
    if (field.type == RubricFieldType.gauge) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: _buildGauge(field),
      );
    }
    // Menu déroulant et date : libellé à gauche, la réponse commence à
    // answerAt
    if (field.type == RubricFieldType.choice || field.type == RubricFieldType.date) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: answerAt,
              child: Text(rubricLineLabel(field), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            // Flexible : une réponse très longue ne déborde pas de la carte
            Flexible(
              child: field.type == RubricFieldType.date ? _buildDate(field) : _buildChoice(field),
            ),
          ],
        ),
      );
    }
    // Nombre : « Libellé : » à gauche, valeur alignée à droite
    if (field.type == RubricFieldType.number) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text('${field.label} :', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            _buildNumber(field),
          ],
        ),
      );
    }
    // Texte : libellé à gauche, le texte commence à answerAt
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: answerAt,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(rubricLineLabel(field), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          Expanded(child: _buildText(field)),
        ],
      ),
    );
  }

  /// Champ photo, centré : sa largeur est celle de la template (plus
  /// petite si la place manque), sa hauteur suit la forme (jamais
  /// déformée).
  /// - photo choisie : la photo, découpée dans la forme ;
  /// - vide, en édition : la forme en gris avec une icône photo ;
  /// - édition : clic = choisir (ou changer) la photo ; clic droit =
  ///   Changer la photo / Retirer la photo.
  /// (Vide en lecture : le champ n'est pas affiché du tout.)
  /// [rowId] : la ligne, pour une case de tableau ; [centered] false :
  /// calée à gauche (dans un tableau).
  Widget _buildPhoto(RubricField field, {String? rowId, bool centered = true}) {
    final String key = _key(field, rowId);
    final String? path = _rubric.values[key];
    return LayoutBuilder(builder: (context, constraints) {
      final double width = math.min(field.photoWidthPx.toDouble(), constraints.maxWidth);
      return FutureBuilder<ShapeInfo>(
        future: ShapeCatalog.load(field.photoShape),
        builder: (context, snapshot) {
          final ShapeInfo? shape = snapshot.data;
          if (shape == null) return SizedBox(height: width); // forme pas encore chargée
          final double height = width / shape.aspectRatio;

          final Widget picture = path != null
              // (cover : la photo remplit toujours la forme, sans se déformer)
              ? PhotoInShape(path: path, shape: shape, fit: BoxFit.cover)
              // Vide : la forme en gris + une icône photo au milieu (même
              // rendu que les zones photo des fiches)
              : EmptyPhotoShape(image: MemoryImage(shape.bytes));

          return Align(
            alignment: centered ? Alignment.center : Alignment.centerLeft,
            child: SizedBox(
              width: width,
              height: height,
              child: !_editMode
                  ? picture
                  : MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => _pickPhoto(field, shape, rowId: rowId),
                        onSecondaryTapUp: path == null
                            ? null
                            : (details) =>
                                _showPhotoMenu(field, shape, details.globalPosition, rowId: rowId),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            picture,
                            // Pendant le recadrage / l'enregistrement : un rond qui tourne
                            if (_processingPhotos.contains(key))
                              const Center(child: CircularProgressIndicator()),
                          ],
                        ),
                      ),
                    ),
            ),
          );
        },
      );
    });
  }

  /// Choisir (ou changer) la photo d'un champ, comme les zones photo des
  /// fiches : explorateur → recadrage dans la forme → enregistrement
  /// (recadrée, compressée à 1,5× sa taille à l'écran).
  Future<void> _pickPhoto(RubricField field, ShapeInfo shape, {String? rowId}) async {
    final String key = _key(field, rowId);
    if (_processingPhotos.contains(key)) return; // déjà en cours
    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return; // annulé

    // Taille finale : 1,5× la largeur du champ (nette, pas trop lourde),
    // au plus 4096 px de côté ; la hauteur suit la forme
    final int targetWidth = math.min(4096, (field.photoWidthPx * 1.5).round());
    final int targetHeight = math.min(4096, (targetWidth / shape.aspectRatio).round());

    final CropArea? crop = await BackgroundCropDialog.show(
      context,
      imagePath: file.path,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      title: 'Recadrer la photo',
      shapeMask: shape.bytes,
    );
    if (crop == null || !mounted) return; // annulé

    setState(() => _processingPhotos.add(key));
    try {
      final String path = await _service.setPhoto(
          _rubric.id, field.id, file.path, crop, targetWidth, targetHeight,
          rowId: rowId);
      _rubric.values[key] = path;
    } catch (e) {
      if (mounted) _showError(e);
    }
    if (mounted) setState(() => _processingPhotos.remove(key));
  }

  /// Clic droit sur une photo (édition) : Changer / Retirer.
  Future<void> _showPhotoMenu(RubricField field, ShapeInfo shape, Offset position,
      {String? rowId}) async {
    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      items: const [
        PopupMenuItem(value: 'change', child: Text('Changer la photo')),
        PopupMenuItem(value: 'remove', child: Text('Retirer la photo')),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'change':
        await _pickPhoto(field, shape, rowId: rowId);
      case 'remove':
        try {
          await _service.removePhoto(_rubric.id, field.id, rowId: rowId);
          if (mounted) setState(() => _rubric.values.remove(_key(field, rowId)));
        } catch (e) {
          if (mounted) _showError(e);
        }
    }
  }

  /// Champ menu déroulant :
  /// - lecture : le choix (image au-dessus du texte) ;
  /// - édition : une liste déroulante ; chaque ligne montre l'image et le
  ///   texte du choix ; la première, « — », vide le champ. Enregistré dès
  ///   qu'on choisit.
  /// [rowId] : la ligne, pour une case de tableau.
  Widget _buildChoice(RubricField field, {String? rowId}) {
    final RubricChoice? current = field.choiceById(_rubric.values[_key(field, rowId)]);
    if (!_editMode) {
      return current == null ? const SizedBox.shrink() : _choiceContent(current);
    }
    return DropdownButton<String>(
      // '' = vide (une liste déroulante ne sait pas bien afficher null)
      value: current?.id ?? '',
      underline: const SizedBox.shrink(),
      itemHeight: null, // chaque ligne prend la hauteur de son choix
      items: [
        const DropdownMenuItem(value: '', child: Text('—')),
        for (final RubricChoice choice in field.choices)
          DropdownMenuItem(value: choice.id, child: _choiceContent(choice)),
      ],
      onChanged: (id) => _setChoice(field, id == null || id.isEmpty ? null : id, rowId: rowId),
    );
  }

  /// Un choix : son image (carrée, 48 px) au-dessus de son texte.
  Widget _choiceContent(RubricChoice choice) {
    final String? image = choice.imagePath;
    final String? label = choice.label;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (image != null)
            SizedBox(
              width: RubricChoice.imageSize,
              height: RubricChoice.imageSize,
              child: Image.file(File(image), fit: BoxFit.cover, errorBuilder: imageNotFoundBuilder),
            ),
          if (label != null) Text(label, textAlign: TextAlign.center),
        ],
      ),
    );
  }

  /// Choix fait dans la liste déroulante, ou date choisie dans sa fenêtre
  /// ([value] null = vidé) : enregistré tout de suite.
  Future<void> _setChoice(RubricField field, String? value, {String? rowId}) async {
    final String key = _key(field, rowId);
    setState(() {
      if (value == null) {
        _rubric.values.remove(key);
      } else {
        _rubric.values[key] = value;
      }
    });
    await _writeValue(field, value, rowId);
  }

  /// Champ date : « 12 Février, an 312 apr. J.-C. ».
  /// - lecture : un clic ouvre le calendrier sur le mois de la date ;
  /// - édition : une case grise ; un clic ouvre la fenêtre qui choisit la
  ///   date.
  /// [rowId] : la ligne, pour une case de tableau.
  Widget _buildDate(RubricField field, {String? rowId}) {
    final CalendarWithMath? calendar = _calendars[field.calendarId];
    // Calendrier supprimé : il faut en choisir un autre dans la template
    if (calendar == null) {
      return _editMode
          ? const Text('Calendrier à choisir dans la template',
              style: TextStyle(fontSize: 12, color: Colors.grey))
          : const SizedBox.shrink();
    }

    final CalendarMath calendarMath = calendar.calendarMath;
    final CalendarDate? saved = RubricDateService.decode(_rubric.values[_key(field, rowId)]);
    // Numéro du jour (null : pas de date). Si le mois a été raccourci
    // depuis, c'est son dernier jour.
    final int? day = saved == null ? null : calendarMath.dayNumberOfDate(saved);
    if (day == null && !_editMode) return const SizedBox.shrink();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _editMode
            ? () => _pickDate(field, calendar, day, rowId: rowId)
            : () => _openCalendar(calendar, day!),
        child: Container(
          color: _editMode ? Colors.black26 : null,
          padding: _editMode ? const EdgeInsets.all(8) : const EdgeInsets.symmetric(vertical: 8),
          child: day == null
              ? const Text('Choisir une date', style: TextStyle(color: Colors.grey))
              : Text(calendarMath.dateLabel(day)),
        ),
      ),
    );
  }

  /// Édition, clic sur une date : la fenêtre pour la choisir (ou l'effacer).
  /// [day] : le numéro du jour déjà choisi (null : aucun).
  Future<void> _pickDate(RubricField field, CalendarWithMath calendar, int? day,
      {String? rowId}) async {
    final PickedDate? picked = await CalendarDateDialog.show(
      context,
      calendar: calendar,
      initial: day == null ? null : calendar.calendarMath.dateAt(day),
    );
    if (picked == null || !mounted) return; // annulé
    final CalendarDate? date = picked.date;
    await _setChoice(field, date == null ? null : RubricDateService.encode(date), rowId: rowId);
  }

  /// Lecture, clic sur une date : ouvre son calendrier sur le mois du jour
  /// numéro [day] (voir openCalendarOn). Au retour, tout est relu : le
  /// calendrier a pu changer.
  Future<void> _openCalendar(CalendarWithMath calendar, int day) async {
    try {
      await openCalendarOn(context, calendar.calendar, calendar.calendarMath, day);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// x d'une jauge : la valeur enregistrée, ou y si on n'y a jamais
  /// touché.
  int _gaugeValue(RubricField field, [String? rowId]) =>
      int.tryParse(_rubric.values[_key(field, rowId)] ?? '') ?? field.gaugeMaxValue;

  // Taille de la ligne « Libellé : x/y » au-dessus des jauges
  static const double _gaugeFontSize = 18;

  /// Champ jauge, toujours affiché :
  /// - au-dessus, centrés : le libellé en gras, « : », puis « x/y »
  ///   ([showLabel] false, dans un tableau : « x/y » seul, en taille
  ///   normale — le libellé est en haut de la colonne) ;
  /// - dessous : la barre (voir RubricGaugeBar), sans texte.
  /// En édition : − à gauche de la barre, + à droite (±1) ; un clic sur
  /// « x/y » transforme x en case où l'on tape un entier (Entrée, ou clic
  /// ailleurs, valide).
  /// [rowId] : la ligne, pour une case de tableau.
  Widget _buildGauge(RubricField field, {String? rowId, bool showLabel = true}) {
    final int value = _gaugeValue(field, rowId);
    final int max = field.gaugeMaxValue;
    final bool typing = _typingGauge == _key(field, rowId);
    final TextStyle style = TextStyle(fontSize: showLabel ? _gaugeFontSize : 14);

    // « x/y » : en édition, cliquable (ou la case où l'on tape x)
    final Widget numbers;
    if (!_editMode) {
      numbers = Text('$value/$max', style: style);
    } else if (typing) {
      numbers = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            color: Colors.black26,
            child: TextField(
              controller: _gaugeInput,
              focusNode: _gaugeFocus,
              autofocus: true,
              style: style,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(border: InputBorder.none, isDense: true),
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              inputFormatters: [_IntegerInputFormatter()], // entier seulement
              onSubmitted: (_) => _commitGaugeTyping(),
            ),
          ),
          Text('/$max', style: style),
        ],
      );
    } else {
      numbers = MouseRegion(
        cursor: SystemMouseCursors.text,
        child: GestureDetector(
          onTap: () => _startGaugeTyping(field, value, rowId: rowId),
          child: Container(
            color: Colors.black26, // case grise : on voit qu'on peut cliquer
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('$value/$max', style: style),
          ),
        ),
      );
    }

    // Ligne du haut, centrée : « Libellé : » puis x/y (ou x/y seul)
    final Widget header = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (showLabel) ...[
          Flexible(
            child: Text(
              '${field.label} :',
              style: style.copyWith(fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
        ],
        numbers,
      ],
    );

    final Widget bar = RubricGaugeBar(value: value, max: max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 4),
        if (!_editMode)
          bar
        else
          Row(
            children: [
              IconButton(
                tooltip: '−1',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.remove),
                onPressed: () => _setGauge(field, value - 1, rowId: rowId),
              ),
              Expanded(child: bar),
              IconButton(
                tooltip: '+1',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add),
                onPressed: () => _setGauge(field, value + 1, rowId: rowId),
              ),
            ],
          ),
      ],
    );
  }

  /// Clic sur « x/y » : on tape x (case préremplie).
  void _startGaugeTyping(RubricField field, int value, {String? rowId}) {
    _commitGaugeTyping(); // une autre jauge était en cours : validée
    setState(() {
      _typingGauge = _key(field, rowId);
      _gaugeInput.text = '$value';
      _gaugeInput.selection = TextSelection(baseOffset: 0, extentOffset: _gaugeInput.text.length);
    });
  }

  /// Fin de la saisie de x (Entrée, ou clic ailleurs) : enregistrée si
  /// c'est un entier ; sinon (vide, « - » seul) la jauge ne change pas.
  void _commitGaugeTyping() {
    final String? key = _typingGauge;
    if (key == null) return;
    final slot = _slotOf(key);
    final int? value = int.tryParse(_gaugeInput.text.trim());
    setState(() => _typingGauge = null);
    if (slot != null && value != null) _setGauge(slot.$1, value, rowId: slot.$2);
  }

  /// Nouveau x pour une jauge : enregistré tout de suite.
  Future<void> _setGauge(RubricField field, int value, {String? rowId}) async {
    setState(() => _rubric.values[_key(field, rowId)] = '$value');
    await _writeValue(field, '$value', rowId);
  }

  /// Champ texte : un éditeur Quill. En édition, une case grise d'une
  /// ligne de haut au départ, qui grandit avec le texte.
  /// [rowId] : la ligne, pour une case de tableau.
  Widget _buildText(RubricField field, {String? rowId}) {
    final QuillController controller = _quill[_key(field, rowId)]!;
    final FocusNode focus = _focus[_key(field, rowId)]!;

    final Widget editor = FocusOnPointerDown(
      focusNode: focus,
      child: QuillEditor.basic(
        controller: controller,
        focusNode: focus,
        config: QuillEditorConfig(
          scrollable: false, // la page entière défile, pas le champ
          padding: _editMode ? const EdgeInsets.all(8) : const EdgeInsets.only(top: 8),
          showCursor: _editMode,
          // Couleurs texturées (doré, marbres) du texte
          customStyleBuilder: textTextureStyle,
          // Lien cliqué (lecture) : objet de l'appli, ou site web
          onLaunchUrl: (url) => openLink(context, url),
        ),
      ),
    );

    if (!_editMode) return editor;
    return Container(
      // Au moins une ligne de haut ; ensuite la case grandit
      constraints: const BoxConstraints(minHeight: 36),
      color: Colors.black26,
      child: editor,
    );
  }

  /// Champ nombre : le nombre dans une petite boîte encadrée, à la largeur
  /// de ce qui est écrit, suivi de son unité, puis de sa petite valeur
  /// entre parenthèses (s'il en a une).
  /// - lecture : le nombre ;
  /// - édition : une case où l'on tape (chiffres, signe moins au début, un
  ///   point pour les décimales), qui s'élargit avec le nombre.
  /// [rowId] : la ligne, pour une case de tableau.
  Widget _buildNumber(RubricField field, {String? rowId}) {
    final TextEditingController controller = _numbers[_key(field, rowId)]!;
    final String unit = field.unit ?? '';
    final RubricField? small = field.shownSmall;

    final Widget box = Container(
      // Assez large même pour un seul chiffre
      constraints: const BoxConstraints(minWidth: 44),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _editMode ? Colors.black26 : null,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey),
      ),
      child: !_editMode
          ? Text(controller.text, textAlign: TextAlign.center)
          // IntrinsicWidth : la case prend la largeur du nombre écrit
          : IntrinsicWidth(child: _buildInput(field, rowId: rowId)),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        box,
        if (unit.isNotEmpty)
          Padding(padding: const EdgeInsets.only(left: 6), child: Text(unit)),
        // Petite valeur : (14) en lecture (si remplie), petite case en
        // édition
        if (small != null && (_editMode || _isFilled(small, rowId)))
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _editMode
                ? Container(
                    constraints: const BoxConstraints(minWidth: 32),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: IntrinsicWidth(child: _buildInput(small, fontSize: 12, rowId: rowId)),
                  )
                : Text('(${_numbers[_key(small, rowId)]!.text})',
                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ),
      ],
    );
  }

  /// Une tuile (taille fixe) : libellé en petit en haut, valeur en grand
  /// au centre (avec son unité), petite valeur dans un rond à cheval sur
  /// le bord du bas (pas de rond sans petite valeur).
  /// En édition, valeur et petite valeur sont des cases où l'on tape.
  /// Menu déroulant : le choix (ou la liste déroulante) au centre, réduit
  /// pour tenir ; pas de petite valeur.
  /// [rowId] : la ligne, pour une case de tableau.
  Widget _buildTile(RubricField field, {String? rowId}) {
    // (Le dessin des tuiles est dans rubric_look.dart, partagé avec
    // l'éditeur de template)
    if (field.type == RubricFieldType.choice) {
      return RubricChoiceTile(label: field.label, child: _buildChoice(field, rowId: rowId));
    }
    final TextEditingController controller = _numbers[_key(field, rowId)]!;
    final String unit = field.unit ?? '';
    final RubricField? small = field.shownSmall;

    return RubricTile(
      label: field.label,
      // Valeur en grand : en édition, la case où l'on tape (24 px)
      value: _editMode
          ? Container(
              color: Colors.black26,
              child: _buildInput(field, fontSize: 24, rowId: rowId),
            )
          : RubricTile.valueText(unit.isEmpty ? controller.text : '${controller.text} $unit'),
      // Petite valeur (pas de rond s'il n'y en a pas) : en édition, la
      // case où l'on tape, aussi large que son texte
      small: small == null
          ? null
          : _editMode
              ? IntrinsicWidth(child: _buildInput(small, fontSize: RubricTile.smallFontSize, rowId: rowId))
              : RubricTile.smallText(_numbers[_key(small, rowId)]!.text),
    );
  }

  /// La case où l'on tape un nombre ou un texte simple (petite valeur),
  /// centrée, en taille [fontSize]. Un nombre refuse les caractères
  /// interdits. [rowId] : la ligne, pour une case de tableau.
  Widget _buildInput(RubricField field, {double fontSize = 14, String? rowId}) {
    final bool isNumber = field.type == RubricFieldType.number;
    return TextField(
      controller: _numbers[_key(field, rowId)],
      focusNode: _focus[_key(field, rowId)],
      decoration: const InputDecoration(border: InputBorder.none, isDense: true),
      style: TextStyle(fontSize: fontSize),
      keyboardType: isNumber
          ? const TextInputType.numberWithOptions(signed: true, decimal: true)
          : TextInputType.text,
      // Refuse à la frappe tout ce qui n'est pas un nombre en cours
      // d'écriture : « - », « +2 », « 12 », « -1. », « 1.75 »… (seulement
      // 0-9, « - » ou « + » au début et un « . » ; plus de virgule).
      // Caractère refusé : il n'est simplement pas écrit.
      inputFormatters: isNumber ? [_NumberInputFormatter()] : null,
      textAlign: TextAlign.center,
      onChanged: (_) => _scheduleSave(field, rowId),
    );
  }


  //////////////////////////////////////////////////////
  //                    OUTILS                        //
  //////////////////////////////////////////////////////

  /// Affiche une erreur en bas de l'écran.
  void _showError(Object error) => showErrorMessage(context, error);
}


//////////////////////////////////////////////////////
//             SAISIE D'UN CHAMP NOMBRE             //
//////////////////////////////////////////////////////

/// N'accepte que les nombres en cours d'écriture (« - », « 12 »,
/// « -1. », « 1.75 »…). Si une frappe (ou un collage) donnerait autre
/// chose, elle est ignorée : le texte reste tel qu'il était avant.
/// (FilteringTextInputFormatter, lui, effaçait toute la case.)
class _NumberInputFormatter extends TextInputFormatter {
  // [-+]? : un signe « - » ou « + » facultatif, seulement au début.
  static final RegExp _allowed = RegExp(r'^[-+]?\d*(\.\d*)?$');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return _allowed.hasMatch(newValue.text) ? newValue : oldValue;
  }
}

/// Comme _NumberInputFormatter, mais pour un ENTIER (x d'une jauge) :
/// « - » au début et des chiffres, rien d'autre. Un caractère refusé
/// n'est simplement pas écrit.
class _IntegerInputFormatter extends TextInputFormatter {
  static final RegExp _allowed = RegExp(r'^-?\d*$');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return _allowed.hasMatch(newValue.text) ? newValue : oldValue;
  }
}
