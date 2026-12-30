import 'dart:async'; // Timer, StreamSubscription (sauvegarde automatique)
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse; // réponse à la fermeture de l'appli

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_field.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/note_edit_screen.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/banner_menu.dart';
import 'package:mythopolis/screens/widgets/calendar_date_dialog.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/note_image_embed.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/participant_edit_dialog.dart';
import 'package:mythopolis/screens/widgets/participant_read_dialog.dart';
import 'package:mythopolis/screens/widgets/pick_image.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/screens/widgets/save_before_leaving.dart';
import 'package:mythopolis/screens/widgets/scene_box.dart';
import 'package:mythopolis/screens/widgets/scene_field_dialog.dart';
import 'package:mythopolis/screens/widgets/scene_time_dialog.dart';
import 'package:mythopolis/screens/widgets/scene_timeline_tab.dart';
import 'package:mythopolis/screens/widgets/scene_timelines_dialog.dart';
import 'package:mythopolis/screens/widgets/text_around_box.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/rubric_date_service.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// La page d'une scène, avec deux onglets :
/// - « Scène » : bannière, résumé, puis son texte OU celui de sa note liée,
///   autour d'un encadré (temps, statut, positions, lieu, participants, et
///   lignes personnalisées : voir scene_box.dart) ;
/// - « Frise » : le dessin de sa frise (voir scene_timeline_tab.dart).
/// Lecture et édition sont le même écran (comme les rubriques) ; tout
/// s'enregistre tout seul (comme les notes).
class SceneScreen extends StatefulWidget {
  final Scene scene;

  /// true : s'ouvre en édition (scène tout juste créée).
  final bool startInEditMode;

  const SceneScreen({super.key, required this.scene, this.startInEditMode = false});

  @override
  State<SceneScreen> createState() => _SceneScreenState();
}

// RouteAware : prévenu quand la page redevient visible (voir didPopNext)
class _SceneScreenState extends State<SceneScreen> with RouteAware {
  final SceneService _service = SceneService();

  late bool _editMode = widget.startInEditMode;

  /// Scène du tutoriel : lecture seule, sans crayon.
  bool get _isLocked => isTutorialId(widget.scene.id);

  /// La scène complète et sa note liée, relues en base (null : pas encore
  /// lue / pas de note).
  Scene? _scene;
  Note? _note;
  bool _loadFailed = false;

  /// Son temps, ses frises et ses positions.
  ScenePlacement _placement = (label: null, timelines: const [], positions: const []);

  List<SceneParticipant> _participants = const [];

  /// Le nom de participant en train d'être écrit.
  final TextEditingController _participantName = TextEditingController();

  /// Les lignes personnalisées de l'encadré.
  List<SceneField> _fields = const [];

  /// L'enregistrement en cours de leurs valeurs (attendu par _save).
  Future<void> _fieldSave = Future.value();

  /// Les valeurs de lignes que la base a refusées (ID de la ligne → valeur) :
  /// _save les réessaie.
  final Map<int, String?> _failedFields = {};

  /// Le texte à lire (de la scène ou de la note), null s'il est vide. Relu
  /// à chaque chargement, puis gardé tel quel (voir TextAroundBox).
  Delta? _readText;

  /// Les objets de l'appli, pour retrouver celui du lieu.
  List<ObjectNode> _tree = [];

  /// L'objet relié au lieu (null = aucun).
  ObjectNode? get _placeNode =>
      _tree.where((node) => node.id == _scene?.placeTarget).firstOrNull;

  /// « Écrire un texte » a été cliqué : l'éditeur reste affiché, même vide.
  bool _writing = false;

  /// Le texte à modifier : celui de la scène (pas utilisé s'il y a une note
  /// liée).
  QuillController? _text;
  final TextEditingController _summary = TextEditingController();
  final TextEditingController _place = TextEditingController();
  final FocusNode _textFocus = FocusNode();
  final ScrollController _scroll = ScrollController();

  // ── Sauvegarde automatique (même principe que NoteEditScreen) ──
  StreamSubscription<DocChange>? _textChanges;
  Timer? _saveTimer;
  bool _hasUnsavedChanges = false;
  Future<bool>? _saving; // l'enregistrement en cours (null = aucun)
  late final AppLifecycleListener _exitListener;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    LastModified.touch('scenes', widget.scene.id); // pour le tri par date
    // Fermeture de l'appli : enregistrer d'abord (en cas d'échec, « Rester »
    // la laisse ouverte)
    _exitListener = AppLifecycleListener(
      onExitRequested: () async => await saveBeforeLeaving(context, _save)
          ? AppExitResponse.exit
          : AppExitResponse.cancel,
    );
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    subscribeToRouteObserver(this, context); // pour didPopNext
  }

  /// La page redevient visible : la note liée a pu être modifiée ou
  /// supprimée → tout est relu. (Sauf si on écrit le texte de la scène : on
  /// ne touche pas à l'éditeur.)
  @override
  void didPopNext() {
    if (_editMode && _note == null) return;
    _reload();
  }

  /// Lit la scène et sa note, puis prépare le texte à afficher.
  Future<void> _load() async {
    try {
      final Scene scene = await _service.loadScene(widget.scene.id);
      final String? noteId = scene.noteId;
      final Note? note = noteId == null ? null : await NoteService().loadNote(noteId);
      final ScenePlacement placement = await SceneTimeService().loadPlacement(scene);
      final participants = await SceneParticipantService().getParticipants(scene.id);
      final List<SceneField> fields = await SceneFieldService().getFields(scene.id);
      if (!mounted) return;
      final List<ObjectNode> tree = await loadObjectTree(context);
      if (!mounted) return;

      final String? content = note == null ? scene.content : note.content;
      final Document document = content == null || content.isEmpty
          ? Document()
          : Document.fromJson(jsonDecode(content));
      final QuillController text = QuillController(
        document: document,
        selection: const TextSelection.collapsed(offset: 0),
        config: appQuillControllerConfig, // copier-coller sous Windows
      );
      _textChanges?.cancel();
      _textChanges = text.document.changes.listen((_) => _onTyped());

      // L'ancien contrôleur est libéré une fois l'éditeur redessiné
      final QuillController? oldText = _text;
      if (oldText != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => oldText.dispose());
      }
      setState(() {
        _scene = scene;
        _note = note;
        _placement = placement;
        _participants = participants;
        _fields = fields;
        _tree = tree;
        _text = text;
        _readText = document.toPlainText().trim().isEmpty ? null : document.toDelta();
        _summary.text = scene.summary ?? '';
        _place.text = scene.place ?? '';
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  /// Enregistre ce qui ne l'est pas encore, puis relit tout. (Échec : on ne
  /// relit rien, sinon l'ancien texte remplacerait celui qu'on a écrit.)
  Future<void> _reload() async {
    if (!await _save()) return;
    if (mounted) await _load();
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _exitListener.dispose();
    _saveTimer?.cancel();
    _textChanges?.cancel();
    _text?.dispose();
    _summary.dispose();
    _place.dispose();
    _participantName.dispose();
    _textFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                   SAUVEGARDE                     //
  //////////////////////////////////////////////////////

  /// Le résumé, le texte ou le lieu a changé : enregistré 1 seconde après
  /// la dernière frappe.
  void _onTyped() {
    _hasUnsavedChanges = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _save);
  }

  /// Enregistre le résumé, le texte et le lieu (rien si rien n'a changé).
  /// Retourne true si tout est enregistré, false en cas d'erreur.
  Future<bool> _save() async {
    _saveTimer?.cancel();
    // Un enregistrement est déjà en cours : on attend de savoir s'il réussit
    while (_saving != null) {
      await _saving;
    }
    final Future<bool> current = _write();
    _saving = current;
    try {
      return await current;
    } finally {
      _saving = null;
    }
  }

  /// L'écriture elle-même (voir _save).
  Future<bool> _write() async {
    // Les lignes de l'encadré : fin de l'écriture en cours, puis nouvel
    // essai pour celles qui ont échoué
    await _fieldSave;
    for (final MapEntry<int, String?> field in _failedFields.entries.toList()) {
      try {
        await SceneFieldService().setValue(field.key, field.value);
        _failedFields.remove(field.key);
      } catch (e) {
        if (mounted) _showError(e);
        return false;
      }
    }

    final QuillController? text = _text;
    if (!_hasUnsavedChanges || text == null) return true;
    _hasUnsavedChanges = false;

    final String summary = _summary.text.trim();
    final String place = _place.text.trim();
    // Note liée, ou éditeur vide : la scène n'a pas de texte à elle. (Une
    // image compte comme un caractère : un texte avec une image n'est pas
    // vide.)
    final bool noText = _note != null || text.document.toPlainText().trim().isEmpty;
    try {
      await _service.saveTexts(
        widget.scene.id,
        summary: summary.isEmpty ? null : summary,
        content: noText ? null : jsonEncode(text.document.toDelta().toJson()),
        place: place.isEmpty ? null : place,
      );
      return true;
    } catch (e) {
      _hasUnsavedChanges = true; // nouvel essai à la prochaine occasion
      if (mounted) _showError("La scène n'a pas pu être enregistrée. ${errorMessage(e)}");
      return false;
    }
  }

  /// Affiche une erreur, ou un simple message, en bas de l'écran.
  void _showError(Object error) => showErrorMessage(context, error);


  //////////////////////////////////////////////////////
  //                     ACTIONS                      //
  //////////////////////////////////////////////////////

  /// Passe de la lecture à l'édition, ou l'inverse.
  Future<void> _toggleMode() async {
    await _addParticipant(); // un nom écrit mais pas encore ajouté
    if (!mounted) return;
    if (!await saveBeforeLeaving(context, _save) || !mounted) return; // « Rester »
    // (« Quitter sans enregistrer » : ce qui a échoué est abandonné)
    _hasUnsavedChanges = false;
    _failedFields.clear();
    _editMode = !_editMode;
    _writing = false;
    await _load();
  }

  /// « Lier une note » : la choisit, puis efface le texte et la bannière de
  /// la scène, après avoir prévenu s'il y en a.
  Future<void> _linkNote() async {
    if (!await _save()) return; // (le message d'erreur est déjà affiché)
    if (!mounted) return;
    final List<ObjectNode> tree = await loadObjectTree(context);
    if (!mounted) return;
    final ObjectNode? chosen = await showObjectPicker(
      context,
      title: 'Lier une note',
      // Seulement les notes, donc sans décalage
      tree: [
        for (final ObjectNode node in tree)
          if (node.item is Note)
            (id: node.id, name: node.name, depth: 0, path: node.path, item: node.item),
      ],
    );
    if (chosen == null || !mounted) return; // annulé

    final Scene scene = await _service.loadScene(widget.scene.id);
    if (!mounted) return;
    if (scene.content != null || scene.bannerPath != null) {
      if (!await _confirmLink(chosen.name) || !mounted) return;
    }
    await _service.linkNote(widget.scene.id, chosen.id);
    _writing = false;
    if (mounted) await _load();
  }

  /// Prévient que lier une note efface le texte de la scène.
  Future<bool> _confirmLink(String noteName) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: const Text('Remplacer le texte ?'),
        content: Text('Le texte et la bannière de la scène seront effacés, et '
            'remplacés par ceux de la note « $noteName ». Cette action est irréversible.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remplacer'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// « Retirer la note » : la scène ne garde rien d'elle ; la note, elle,
  /// n'est pas touchée.
  Future<void> _unlinkNote() async {
    if (!await _save()) return; // (le message d'erreur est déjà affiché)
    await _service.unlinkNote(widget.scene.id);
    if (mounted) await _load();
  }

  /// « Modifier la note » : ouvre l'éditeur des notes. Au retour, tout est
  /// relu (voir didPopNext).
  Future<void> _editNote(Note note) async {
    await _save();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => NoteEditScreen(note: note)),
    );
  }

  /// Un clic sur une autre scène, dans l'onglet « Frise » : ouvre sa page
  /// par-dessus. Au retour, tout est relu, même l'éditeur : depuis l'autre
  /// page, on a pu revenir sur cette scène et changer son texte.
  Future<void> _openOtherScene(Scene other) async {
    await _save();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SceneScreen(scene: other)),
    );
    if (mounted) await _reload();
  }

  /// Enregistre [change] (bannière, statut, apparence…), puis relit la
  /// scène pour l'afficher. (Ce qu'on est en train d'écrire n'est pas
  /// touché.)
  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
      final Scene scene = await _service.loadScene(widget.scene.id);
      final ScenePlacement placement = await SceneTimeService().loadPlacement(scene);
      final participants = await SceneParticipantService().getParticipants(scene.id);
      final List<SceneField> fields = await SceneFieldService().getFields(scene.id);
      if (!mounted) return;
      setState(() {
        _scene = scene;
        _placement = placement;
        _participants = participants;
        _fields = fields;
      });
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Le crayon du temps : ouvre sa fenêtre.
  Future<void> _editTime(Scene scene) async {
    final List<CalendarWithMath> calendars =
        await SceneTimeService().loadCalendars(scene, _placement.timelines);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (_) => SceneTimeDialog(
        initial: scene.time,
        calendars: calendars,
        onSave: (time) => SceneTimeService().setTime(scene.id, time),
      ),
    );
    await _change(() async {}); // relit la scène
  }

  /// Le « + » des positions : la frise (s'il y en a plusieurs), puis avant /
  /// après / pendant / en parallèle, puis l'autre scène. [anchor] : la place
  /// du bouton.
  Future<void> _addPosition(Scene scene, Rect anchor) async {
    final List<Timeline> timelines = _placement.timelines;
    if (timelines.isEmpty) {
      return _showError("Mets d'abord cette scène sur une frise : clic droit sur elle dans "
          'son dossier, puis « Changer de frises ».');
    }
    final String? timelineId = timelines.length == 1
        ? timelines.first.id
        : await showFramedMenu<String>(context, anchor: anchor, items: [
            for (final Timeline timeline in timelines)
              (value: timeline.id, icon: timelineIcon, label: timeline.name),
          ]);
    if (timelineId == null || !mounted) return; // annulé

    final PositionKind? kind = await showFramedMenu<PositionKind>(context, anchor: anchor, items: [
      for (final PositionKind kind in PositionKind.choices)
        (value: kind, icon: null, label: kind.label),
    ]);
    if (kind == null) return;

    final List<Scene> scenes = await _service.getScenesOfTimeline(timelineId);
    if (!mounted) return;
    // Où chaque scène est rangée (montré pendant une recherche)
    final Map<String, String> paths = {
      for (final ObjectNode node in await loadObjectTree(context, withScenes: true))
        node.id: node.path,
    };
    if (!mounted) return;
    final ObjectNode? other = await showObjectPicker(
      context,
      title: '${kind.label}…',
      tree: [
        for (final Scene other in scenes)
          if (other.id != scene.id)
            (id: other.id, name: other.name, depth: 0, path: paths[other.id] ?? '', item: other),
      ],
    );
    if (other == null) return;
    await _change(() => SceneTimeService().addPosition(timelineId, scene.id, kind, other.id));
  }

  /// Pareil, pour la bannière : l'éditeur reste affiché, même s'il n'y a
  /// plus ni bannière ni texte.
  Future<void> _changeBanner(Future<void> Function() change) {
    _writing = true;
    return _change(change);
  }

  /// « Relier » le lieu : choisit un objet (jamais une scène). Lieu encore
  /// vide : il prend le nom de l'objet, comme dans un évènement.
  Future<void> _pickPlace() async {
    final List<ObjectNode> tree = await loadObjectTree(context);
    if (!mounted) return;
    final ObjectNode? node =
        await showObjectPicker(context, title: 'Relier le lieu', tree: tree);
    if (node == null || !mounted) return; // annulé
    _tree = tree;
    if (_place.text.trim().isEmpty) {
      _place.text = node.name;
      _onTyped();
    }
    await _change(() => _service.setPlaceTarget(widget.scene.id, node.id));
  }

  /// Ajoute le participant dont on vient d'écrire le nom (rien si le champ
  /// est vide).
  Future<void> _addParticipant() async {
    final String name = _participantName.text.trim();
    if (name.isEmpty) return;
    _participantName.clear();
    await _change(
        () => SceneParticipantService().save(widget.scene.id, SceneParticipant(name: name)));
  }

  /// « Reprendre d'une autre scène » : choisit un participant d'une scène
  /// des mêmes frises.
  Future<void> _reuseParticipant(Scene scene) async {
    final choices = await SceneParticipantService().getReusable(scene.id);
    if (!mounted) return;
    final SceneParticipant? chosen = await showReuseParticipantDialog(context, choices);
    if (chosen == null) return; // annulé
    await _change(() => SceneParticipantService().save(scene.id, chosen));
  }

  /// Le calendrier de la date de la scène, sinon celui d'une de ses frises
  /// (null : elles n'en ont pas).
  Future<CalendarWithMath?> _loadMainCalendar(Scene scene) async {
    final List<CalendarWithMath> calendars =
        await SceneTimeService().loadCalendars(scene, _placement.timelines);
    return calendars
            .where((choice) => choice.calendar.id == scene.time?.calendarId)
            .firstOrNull ??
        calendars.firstOrNull;
  }

  /// Édition, clic sur un participant : la fenêtre pour le modifier.
  Future<void> _editParticipant(Scene scene, SceneParticipant participant) async {
    // Sa naissance s'y choisit (les calendriers associés y sont montrés)
    final CalendarWithMath? calendar = await _loadMainCalendar(scene);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (_) => ParticipantEditDialog(
        scene: scene,
        initial: participant,
        calendar: calendar?.calendar,
      ),
    );
    await _change(() async {}); // relit la scène
  }

  /// « Ajouter une ligne », ou le crayon d'une ligne ([field]) : sa fenêtre
  /// (nom, type, réglage).
  Future<void> _editField(Scene scene, [SceneField? field]) async {
    final List<CalendarWithMath> calendars =
        await SceneTimeService().loadCalendars(scene, _placement.timelines);
    if (!mounted) return;
    final SceneField? saved = await showDialog<SceneField>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (_) => SceneFieldDialog(initial: field, calendars: calendars),
    );
    if (saved == null) return; // annulé
    await _change(() => field == null
        ? SceneFieldService().addAll(scene.id, [saved])
        : SceneFieldService().update(saved));
  }

  /// « Reprendre les lignes d'une autre scène » : leur nom et leur type,
  /// sans leur valeur.
  Future<void> _reuseFields(Scene scene) async {
    final choices = await SceneFieldService().getReusable(scene.id);
    if (!mounted) return;
    final List<SceneField>? chosen = await showReuseFieldsDialog(context, choices);
    if (chosen == null) return; // annulé
    await _change(() => SceneFieldService().addAll(scene.id, chosen));
  }

  /// Une ligne écrite dans l'encadré : enregistrée à chaque frappe. (Rien
  /// n'est relu : la case montre déjà ce qu'on écrit.)
  void _setFieldValue(SceneField field, String? value) {
    final int id = field.id!;
    _fieldSave = SceneFieldService().setValue(id, value).then<void>((_) {
      _failedFields.remove(id);
    }).catchError((Object e) {
      _failedFields[id] = value; // réessayée par _save
      if (mounted) _showError(e);
    });
    // Une photo enlevée : à redessiner
    if (field.type == RubricFieldType.photo) _change(() => _fieldSave);
  }

  /// Un clic sur une ligne Photo ou Date : la choisir.
  Future<void> _pickField(Scene scene, SceneField field) async {
    if (field.type == RubricFieldType.photo) {
      final String? path = await pickAndCropImage(context);
      if (path == null) return; // annulé
      return _change(() => SceneFieldService().setValue(field.id!, path));
    }

    // Une date s'écrit dans le calendrier de sa ligne ; s'il a été supprimé,
    // dans celui de la scène
    final String? calendarId =
        field.calendarId ?? (await _loadMainCalendar(scene))?.calendar.id;
    if (!mounted) return;
    if (calendarId == null) {
      return _showError("Aucune frise de cette scène n'a de calendrier : "
          "impossible d'écrire une date.");
    }
    final Calendar calendar = (await CalendarService().getAllCalendars())
        .firstWhere((calendar) => calendar.id == calendarId);
    final CalendarMath calendarMath =
        CalendarMath(await CalendarService().loadSettings(calendarId));
    if (!mounted) return;
    final CalendarDate? saved = RubricDateService.decode(field.value);
    final PickedDate? picked = await CalendarDateDialog.show(
      context,
      calendar: (calendar: calendar, calendarMath: calendarMath),
      // (Si le mois a été raccourci depuis : son dernier jour)
      initial: saved == null
          ? null
          : calendarMath.dateAt(calendarMath.dayNumberOfDate(saved)),
    );
    if (picked == null) return; // annulé
    final CalendarDate? date = picked.date;
    await _change(() => SceneFieldService().setValue(
        field.id!, date == null ? null : RubricDateService.encode(date),
        calendarId: calendarId));
  }

  /// Choisit l'image de la scène (icône et frise).
  Future<void> _pickImage() async {
    final picked = await pickSceneImage(context);
    if (picked == null) return; // annulé
    await _change(() => _service.setTimelineImage(widget.scene.id, picked.path, picked.crop));
  }

  /// Choisit l'icône de la scène (calendriers et frise).
  Future<void> _pickIcon(Scene scene) async {
    final picked = await showSceneIconPicker(context, scene);
    if (picked == null) return; // annulé
    await _change(() => _service.setIcon(scene.id, picked.icon));
  }

  /// Choisit la couleur de la scène (dossiers, frise et calendriers).
  Future<void> _pickColor(Scene scene) async {
    final int? color = await pickIconColor(
      context,
      title: 'Couleur de la scène',
      current: scene.color ?? Colors.amber.toARGB32(),
    );
    if (color == null) return; // annulé
    await _change(() => _service.setColor(scene.id, color));
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      // Retour : on enregistre d'abord, puis on ferme
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _addParticipant(); // un nom écrit mais pas encore ajouté
        if (!context.mounted) return;
        final bool canLeave = await saveBeforeLeaving(context, _save);
        if (canLeave && context.mounted) Navigator.pop(context);
      },
      // Toujours en thème sombre, comme les notes et les frises
      child: Theme(
        data: kDarkThemeData,
        child: DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              leading: const QuietBackButton(), // retour sans infobulle
              title: OrnateTitle(widget.scene.name),
              flexibleSpace: const BandBackground(), // haut de l'image des bandes
              actions: [
                if (!_isLocked)
                  IconButton(
                    tooltip: _editMode ? 'Mode lecture (Ctrl+E)' : 'Éditer (Ctrl+E)',
                    icon: Icon(_editMode ? Icons.remove_red_eye_rounded : Icons.edit),
                    onPressed: _scene == null ? null : _toggleMode,
                  ),
              ],
              // Mêmes couleurs que les onglets des rubriques
              bottom: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                labelColor: Colors.amber,
                unselectedLabelColor: Colors.white,
                indicatorColor: Colors.amber,
                dividerColor: Colors.transparent,
                tabs: [Tab(text: 'Scène'), Tab(text: 'Frise')],
              ),
            ),
            body: AppShortcuts(
              onToggleEdit: _scene == null || _isLocked ? null : _toggleMode, // Ctrl+E
              child: TabBarView(
                // Pas de glissement : il gênerait la sélection du texte
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildSceneTab(),
                  _buildTimelineTab(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Le fond des notes : l'image à la largeur de la fenêtre, répétée vers
  /// le bas.
  static final BoxDecoration _background = BoxDecoration(
    image: DecorationImage(
      image: AssetImage(themedAsset('scroll_background.jpg', AppTheme.dark)),
      fit: BoxFit.fitWidth,
      alignment: Alignment.topCenter,
      repeat: ImageRepeat.repeatY,
    ),
  );

  /// L'onglet « Frise », sur le même fond (voir SceneTimelineTab).
  Widget _buildTimelineTab() {
    final Scene? scene = _scene;
    if (_loadFailed) return const Center(child: Text("Cette scène n'existe plus."));
    return Container(
      constraints: const BoxConstraints.expand(),
      decoration: _background,
      child: scene == null
          ? null
          : SceneTimelineTab(
              scene: scene,
              timelines: _placement.timelines,
              onSave: _save,
              onOpen: _openOtherScene,
              onChangeTimelines: _isLocked
                  ? null
                  : () => _change(() => showSceneTimelines(context, scene)),
            ),
    );
  }

  /// L'onglet « Scène » : la barre d'outils (si on écrit le texte de la
  /// scène), puis la page qui défile : bannière, et le reste sur le fond.
  Widget _buildSceneTab() {
    final Scene? scene = _scene;
    final QuillController? text = _text;
    if (_loadFailed) return const Center(child: Text("Cette scène n'existe plus."));
    if (scene == null || text == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final Note? note = _note;
    final String? banner = note == null ? scene.bannerPath : note.bannerPath;
    // Écrit-on le texte de la scène ? (Il en a déjà un, ou une bannière, ou
    // « Écrire un texte » a été cliqué.)
    final bool writesText = _editMode &&
        note == null &&
        (_writing || scene.content != null || scene.bannerPath != null);

    return Column(
      children: [
        if (writesText) _buildToolbar(scene, text),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double bannerHeight =
                  banner == null ? 0 : BannerImage.heightFor(constraints.maxWidth);
              // Le fond couvre au moins le reste de l'écran
              final double height = math.max(0, constraints.maxHeight - bannerHeight);
              return SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  children: [
                    if (banner != null)
                      BannerImage(path: banner, width: constraints.maxWidth),
                    Container(
                      width: double.infinity,
                      constraints: BoxConstraints(minHeight: height),
                      decoration: _background,
                      padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 24),
                      child: _editMode
                          ? _buildEditContent(scene, note, text, writesText, height)
                          : _buildReadContent(scene),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// La barre d'outils des notes. Autour du dessin, son image est
  /// transparente : derrière, la bande du haut est prolongée jusqu'au trait
  /// jaune, puis vient le fond de la page.
  Widget _buildToolbar(Scene scene, QuillController text) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(child: Container(decoration: _background)),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Trait jaune : à 36 px du haut de l'image, large de 3840 px
            height: constraints.maxWidth * 36 / 3840,
            child: const BandBackground(),
          ),
          QuillToolbar(
            controller: text,
            kind: TextToolbarKind.note,
            onBannerMenu: (buttonContext) => showBannerMenu(
              context,
              buttonContext: buttonContext,
              source: SceneService.bannerSourceOf(scene),
              onAdd: (path, crop) =>
                  _changeBanner(() => _service.setBanner(scene.id, path, crop)),
              onRemove: () => _changeBanner(() => _service.removeBanner(scene.id)),
              onRecrop: (crop) => _changeBanner(() => _service.recropBanner(scene.id, crop)),
            ),
          ),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  static const TextStyle _summaryStyle = TextStyle(fontSize: 18, fontStyle: FontStyle.italic);

  /// Le trait doré entre le résumé et le texte.
  static const Widget _line = Divider(color: Colors.amber, height: 32);

  /// Le résumé, un trait, le texte, autour de l'encadré. Ce qui est vide
  /// n'est pas montré.
  Widget _buildReadContent(Scene scene) {
    final String? summary = scene.summary;
    final bool hasText = _readText != null;
    return TextAroundBox(
      text: _readText,
      box: SceneBox(
        scene: scene,
        placement: _placement,
        placeNode: _placeNode,
        participants: _participants,
        onOpenParticipant: (participant) =>
            ParticipantReadDialog.show(context, scene, participant),
        fields: _fields,
      ),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary != null) SelectableText(summary, style: _summaryStyle),
          if (summary != null && hasText) _line,
          if (summary == null && !hasText)
            const Text(
              "Cette scène n'a pas encore de texte. Passe en édition pour la remplir.",
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                     ÉDITION                      //
  //////////////////////////////////////////////////////

  /// Deux colonnes : le résumé et le texte, puis « Apparence » et l'encadré.
  /// Page étroite : ces deux cadres passent au-dessus.
  Widget _buildEditContent(Scene scene, Note? note, QuillController text, bool writesText,
      double pageHeight) {
    final Widget texts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _buildEditTexts(note, text, writesText, pageHeight),
    );
    final Widget boxes = _buildEditBoxes(scene);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < TextAroundBox.minWidth) {
          return Column(children: [boxes, const SizedBox(height: 20), texts]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: texts),
            const SizedBox(width: TextAroundBox.gap),
            SizedBox(width: TextAroundBox.boxWidth, child: boxes),
          ],
        );
      },
    );
  }

  /// « Apparence », puis l'encadré à remplir. Tout s'enregistre au clic,
  /// sauf le texte du lieu (comme le résumé : voir _onTyped).
  Widget _buildEditBoxes(Scene scene) {
    return Column(
      children: [
        SceneAppearanceEditor(
          scene: scene,
          onPickImage: _pickImage,
          onRemoveImage: () => _change(() => _service.removeTimelineImage(scene.id)),
          onPickIcon: () => _pickIcon(scene),
          onRemoveIcon: () => _change(() => _service.setIcon(scene.id, null)),
          onPickColor: () => _pickColor(scene),
          onRemoveColor: () => _change(() => _service.setColor(scene.id, null)),
        ),
        const SizedBox(height: 16),
        SceneBoxEditor(
          scene: scene,
          placement: _placement,
          place: _place,
          placeNode: _placeNode,
          onEditTime: () => _editTime(scene),
          onAddPosition: (anchor) => _addPosition(scene, anchor),
          onRemovePosition: (position) =>
              _change(() => SceneTimeService().removePosition(scene.id, position)),
          onStatus: (status) => _change(() => _service.setStatus(scene.id, status)),
          onPlaceTyped: _onTyped,
          onPickPlace: _pickPlace,
          onRemovePlace: () => _change(() => _service.setPlaceTarget(scene.id, null)),
          participants: _participants,
          participantName: _participantName,
          onAddParticipant: _addParticipant,
          onReuseParticipant:
              _placement.timelines.isEmpty ? null : () => _reuseParticipant(scene),
          onEditParticipant: (participant) => _editParticipant(scene, participant),
          onRemoveParticipant: (participant) =>
              _change(() => SceneParticipantService().delete(participant)),
          fields: _fields,
          onFieldValue: _setFieldValue,
          onPickField: (field) => _pickField(scene, field),
          onEditField: (field) => _editField(scene, field),
          onRemoveField: (field) => _change(() => SceneFieldService().delete(field.id!)),
          onMoveField: (order) => _change(() => SceneFieldService().saveOrder(order)),
          onAddField: () => _editField(scene),
          onReuseFields: _placement.timelines.isEmpty ? null : () => _reuseFields(scene),
        ),
      ],
    );
  }

  /// Le champ du résumé, puis, selon la scène :
  /// - note liée : ses boutons et son texte (à lire seulement) ;
  /// - texte à elle ([writesText]) : l'éditeur ;
  /// - rien : les deux boutons pour choisir.
  List<Widget> _buildEditTexts(
      Note? note, QuillController text, bool writesText, double pageHeight) {
    final Delta? readText = _readText;
    return [
      TextField(
        controller: _summary,
        style: _summaryStyle,
        maxLines: null, // s'agrandit avec le texte
        decoration: const InputDecoration(labelText: 'Résumé (facultatif)'),
        onChanged: (_) => _onTyped(),
      ),
      const SizedBox(height: 16),
      if (note != null) ...[
        _buildNoteButtons(note),
        _line,
        if (readText != null) ReadOnlyText(key: ObjectKey(readText), text: readText),
      ] else if (writesText) ...[
        Align(alignment: Alignment.centerRight, child: _buildLinkButton()),
        QuillEditor.basic(
          key: ObjectKey(text),
          controller: text,
          scrollController: _scroll, // garde le curseur visible en écrivant
          focusNode: _textFocus,
          config: QuillEditorConfig(
            scrollable: false, // c'est la page qui défile
            // Un clic n'importe où sous le texte place le curseur
            minHeight: math.max(200, pageHeight - 200),
            placeholder: 'Texte de la scène',
            customStyleBuilder: textTextureStyle,
            embedBuilders: [NoteImageEmbedBuilder(focusNode: _textFocus)],
          ),
        ),
      ] else
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 24,
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _writing = true),
              icon: const Icon(Icons.edit_note),
              label: const Text('Écrire un texte'),
            ),
            _buildLinkButton(),
          ],
        ),
    ];
  }

  Widget _buildLinkButton() => TextButton.icon(
        onPressed: _linkNote,
        icon: const Icon(Icons.link),
        label: const Text('Lier une note'),
      );

  /// La note liée (icône et nom), et ses deux boutons. Trop étroit : ils
  /// passent à la ligne.
  Widget _buildNoteButtons(Note note) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        objectIconOf(note),
        Text(note.name),
        if (!isTutorialId(note.id)) // (une note du tutoriel ne se modifie pas)
          TextButton.icon(
            onPressed: () => _editNote(note),
            icon: const Icon(Icons.edit),
            label: const Text('Modifier la note'),
          ),
        TextButton.icon(
          onPressed: _unlinkNote,
          icon: const Icon(Icons.link_off),
          label: const Text('Retirer la note'),
        ),
      ],
    );
  }
}
