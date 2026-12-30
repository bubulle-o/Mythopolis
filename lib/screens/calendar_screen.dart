import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/providers/scene_provider.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
import 'package:mythopolis/screens/widgets/event_dots.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/scene_read_dialog.dart';
import 'package:mythopolis/services/calendar_scene_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/screens/calendar_settings_screen.dart';
import 'package:mythopolis/screens/timeline_screen.dart';
import 'package:mythopolis/screens/widgets/calendar_day_dialog.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/event_band.dart';
import 'package:mythopolis/screens/widgets/event_edit_dialog.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/event_read_dialog.dart';
import 'package:mythopolis/screens/widgets/event_scope_dialog.dart';
import 'package:mythopolis/screens/widgets/month_card_frame.dart';
import 'package:mythopolis/screens/widgets/month_look.dart';
import 'package:mythopolis/screens/widgets/month_summary_dialog.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/calendar_year_view.dart';
import 'package:mythopolis/screens/widgets/go_to_month_dialog.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/services/calendar_event_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:mythopolis/utils/week_events_layout.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// L'intérieur d'un calendrier, avec deux vues :
/// - le MOIS (à l'ouverture) : une grille, une colonne par jour de la
///   semaine ; les jours hors mois sont des bandes sous le mois qui les
///   précède ;
/// - l'ANNÉE : tous les mois en petit (voir CalendarYearView) ; un clic sur
///   un mois l'ouvre en grand.
///
/// En haut : « (?) < Février >        An 312 apr. J.-C. ». Le (?) résume le
/// mois ; les flèches changent de mois (ou d'année) ; un clic sur le nom ou
/// sur l'année ouvre la fenêtre « Aller à ».
/// En haut à droite : passer d'une vue à l'autre, ses frises, et les
/// réglages.
/// Un clic sur un jour ouvre sa carte (voir CalendarDayDialog) ; un clic
/// sur un évènement (icône, rond ou bande) ouvre l'évènement, et un clic
/// droit change son icône ou sa couleur.
///
/// Le calendrier se rouvre sur le dernier mois consulté.
///
/// [pickBirth] : ouvert pour choisir la naissance d'un participant d'une
/// scène. Il ne montre que les naissances (et leurs anniversaires), celles
/// des calendriers associés comprises. Un clic sur un jour vide choisit cette
/// date, sans rien ajouter au calendrier. Un jour avec des naissances ouvre
/// sa carte : on en choisit une, ou « + Nouvelle » choisit la date. L'écran
/// se ferme et retourne un ParticipantBirth. Le mois où l'on va ici n'est
/// pas retenu.
///
/// [pickDay] : ouvert pour choisir le jour d'une date (voir PickDayButton).
/// Un clic sur un jour, même sur ses évènements, le choisit : l'écran se
/// ferme et retourne sa date. [openAt] : l'année et le mois où s'ouvrir
/// (null : le dernier mois consulté). Là non plus, le mois n'est pas retenu.
/// [pickOutsideDays] : false = un jour hors mois ne se clique pas.
class CalendarScreen extends StatefulWidget {
  final Calendar calendar;
  final bool pickBirth;
  final bool pickDay;
  final bool pickOutsideDays;
  final ({int year, int? monthId})? openAt;

  const CalendarScreen({
    super.key,
    required this.calendar,
    this.pickBirth = false,
    this.pickDay = false,
    this.pickOutsideDays = true,
    this.openAt,
  });

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  /// Les calculs du calendrier, avec ses réglages (null : pas encore lus).
  CalendarMath? _math;

  /// Les calendriers reliés à celui-ci.
  List<RelatedCalendar> _related = const [];

  /// Les calendriers dont on montre les évènements (choisis dans le résumé
  /// du mois) : leurs IDs.
  Set<String> _shown = {};

  /// Tous les évènements de ces calendriers, par ID de calendrier.
  Map<String, List<CalendarEvent>> _allEvents = {};

  /// Les frises des calendriers affichés, et toutes leurs scènes qui ont une
  /// date (celles qu'on voit : voir CalendarSceneService).
  List<Timeline> _timelines = const [];
  List<CalendarScene> _scenes = const [];

  /// Les évènements et les scènes du mois affiché, dans l'ordre d'affichage
  /// (un évènement répété y est une fois par date). Un ValueNotifier : la
  /// carte du jour, ouverte par-dessus, est prévenue aussi.
  final ValueNotifier<List<EventSpan>> _events = ValueNotifier(const []);

  /// Le mois affiché : son année et sa place parmi les vrais mois (voir
  /// CalendarMath).
  int _year = 1;
  int _month = 0;

  /// true : vue année ; false : vue mois.
  bool _yearView = false;

  /// Ouvert pour choisir quelque chose (une naissance ou un jour), et pas
  /// pour consulter le calendrier.
  bool get _isPicking => widget.pickBirth || widget.pickDay;

  /// Calendrier du tutoriel : lecture seule (ni réglages, ni « + Évènement »).
  bool get _isLocked => isTutorialId(widget.calendar.id);

  /// Toujours en thème sombre, comme les notes et les dictionnaires.
  static const AppTheme _readTheme = AppTheme.dark;

  /// Hauteur minimale d'une semaine (sinon, la grille remplit l'écran) : le
  /// numéro, une ligne d'icônes et deux de bandes. Et hauteur de la bande
  /// d'un jour hors mois.
  static const double _minWeekHeight = 100;
  static const double _outsideDayHeight = 44;


  //////////////////////////////////////////////////////
  //              LECTURE ET NAVIGATION               //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// (Re)lit les réglages, les calendriers associés et le dernier mois
  /// consulté.
  Future<void> _load() async {
    final CalendarSettings settings = await CalendarService().loadSettings(widget.calendar.id);
    final last = await CalendarService().loadLastViewed(widget.calendar.id);
    final CalendarNetwork network = await CalendarLinkService().loadNetwork(widget.calendar.id);
    final Set<String> shown = await CalendarLinkService().loadShown(widget.calendar.id);
    if (!mounted) return;
    setState(() {
      // Sans calendrier associé, il n'y a plus de case à cocher : on
      // montre toujours celui-ci
      _shown = network.related.isEmpty ? {widget.calendar.id} : shown;
      // Choisir une naissance : on les montre toutes
      if (widget.pickBirth) {
        _shown = {widget.calendar.id, for (final other in network.related) other.calendar.id};
      }
      _related = network.related;
      final CalendarMath calendarMath = CalendarMath(settings);
      _math = calendarMath;
      _year = last.year;
      // Des mois ont pu être supprimés : on reste dans la liste
      _month = math.min(last.month, calendarMath.months.length - 1);
      // Choisir un jour : on part de la date déjà écrite
      if (widget.openAt case final from?) {
        _year = from.year;
        _month = _monthShowing(calendarMath, from.monthId);
      }
    });
    await _loadEvents();
  }

  /// La place du mois qui montre [monthId] : lui-même, ou celui à côté
  /// duquel ce jour hors mois est affiché. (Aucun : le premier mois.)
  int _monthShowing(CalendarMath calendarMath, int? monthId) {
    for (int i = 0; i < calendarMath.months.length; i++) {
      final outside = calendarMath.outsideDaysAround(i);
      final shown = [calendarMath.months[i], ...outside.before, ...outside.after];
      if (shown.any((entry) => entry.id == monthId)) return i;
    }
    return 0;
  }

  @override
  void dispose() {
    _events.dispose();
    super.dispose();
  }

  /// Affiche un autre mois, et le retient pour la prochaine ouverture.
  void _show(int year, int month) {
    setState(() {
      _year = year;
      _month = month;
      _updateEvents();
    });
    if (!_isPicking) CalendarService().saveLastViewed(widget.calendar.id, year, month);
  }

  /// Flèches : précédent ([step] = -1) ou suivant (1). Vue année : change
  /// d'année ; vue mois : change de mois, et d'année au bout.
  void _move(int step) {
    if (_yearView) return _show(_year + step, _month);
    final int count = _math!.months.length;
    final int month = _month + step;
    if (month < 0) {
      _show(_year - 1, count - 1);
    } else if (month >= count) {
      _show(_year + 1, 0);
    } else {
      _show(_year, month);
    }
  }

  /// Vue année, clic sur un mois : l'ouvre en grand.
  void _openMonth(int month) {
    _yearView = false; // (redessiné par _show)
    _show(_year, month);
  }

  /// Clic sur le nom du mois (ou de l'année) : fenêtre « Aller à ».
  Future<void> _goTo() async {
    final target = await GoToMonthDialog.show(
      context,
      math: _math!,
      year: _year,
      month: _month,
      yearOnly: _yearView, // vue année : pas de mois à choisir
    );
    if (target != null && mounted) _show(target.year, target.month);
  }

  /// Clic sur un jour (le [day]-ième de [entry], mois ou jour hors mois) :
  /// sa carte (voir CalendarDayDialog).
  /// (Choisir un jour, ou une naissance s'il n'y en a pas ce jour-là : le
  /// choisit, et ferme l'écran.)
  void _showDay(CalendarMonth entry, int day) {
    final CalendarDate date = (year: _year, monthId: entry.id, day: day);
    if (widget.pickDay) return Navigator.pop(context, date);
    final CalendarMath calendarMath = _math!;
    final int number = calendarMath.dayNumberOf(entry, _year, day);

    // Choisir une naissance : ce jour devient celle du participant
    void pickThisDay() =>
        Navigator.pop(context, ParticipantBirth.day(widget.calendar.id, date));
    if (widget.pickBirth && !_events.value.any((span) => span.isOn(number))) {
      return pickThisDay();
    }

    showDialog(
      context: context,
      builder: (dialogContext) => CalendarDayDialog(
        // « 30 Cancer, an 3 » ; ou, si les semaines ont un nom (et sauf jour
        // hors mois), « 5e jour, semaine Fer, an 3 »
        title: calendarMath.showWeekNames && entry.isMonth
            ? calendarMath.weekDateLabel(day, _year)
            : calendarMath.dateLabel(number),
        day: number,
        related: _related,
        hoursPerDay: calendarMath.settings.hoursPerDay,
        events: _events,
        // Choisir une naissance : la carte se ferme d'abord, puis l'écran
        addLabel: widget.pickBirth ? 'Nouvelle' : 'Évènement',
        // Calendrier du tutoriel : on ne lui ajoute pas d'évènement
        onAdd: _isLocked && !widget.pickBirth
            ? null
            : () {
                if (widget.pickBirth) {
                  Navigator.pop(dialogContext);
                  pickThisDay();
                } else {
                  _addEvent(number);
                }
              },
        onOpen: (span) {
          if (widget.pickBirth) Navigator.pop(dialogContext);
          _openEvent(span);
        },
        onMenu: widget.pickBirth ? null : _showLookMenu,
      ),
    );
  }

  /// Clic sur (?) : résumé du mois affiché.
  void _showSummary() {
    showDialog(
      context: context,
      builder: (dialogContext) => MonthSummaryDialog(
        calendarMath: _math!,
        year: _year,
        month: _month,
        events: _events,
        // (Choisir une naissance ou un jour : pas de cases à cocher)
        calendars: [
          if (!_isPicking) ...[
            widget.calendar,
            for (final other in _related) other.calendar,
          ],
        ],
        isShown: _shown.contains,
        onShownChanged: _setShown,
        timelines: () => _isPicking ? const [] : _timelines,
        onTimelineShown: _setTimelineShown,
        vagueScenes: () => _isPicking ? const [] : _vagueScenes(),
        onOpenScene: _openEvent,
      ),
    );
  }

  /// Les scènes du mois affiché dont on ne connaît pas le jour.
  List<CalendarScene> _vagueScenes() {
    final days = _math!.shownDays(_year, _month);
    return [
      for (final CalendarScene scene in _scenes)
        if (scene.precision != ScenePrecision.day &&
            scene.span.firstDay <= days.last &&
            scene.span.lastDay >= days.first)
          scene,
    ];
  }

  /// Coche ou décoche une frise : le même réglage que dans la légende des
  /// frises (bouton « Frises »).
  Future<void> _setTimelineShown(Timeline timeline, bool isShown) async {
    await TimelineService().setShown(timeline.id, isShown: isShown);
    await _loadEvents();
  }

  /// Montre ou cache les évènements du calendrier [id], et le retient.
  Future<void> _setShown(String id, bool isShown) async {
    isShown ? _shown.add(id) : _shown.remove(id);
    await CalendarLinkService().setShown(widget.calendar.id, id, isShown);
    await _loadEvents();
  }


  //////////////////////////////////////////////////////
  //                   ÉVÈNEMENTS                     //
  //////////////////////////////////////////////////////

  /// (Re)lit les évènements et les scènes ; la vue mois et la carte du jour
  /// se redessinent.
  Future<void> _loadEvents() async {
    final Map<String, List<CalendarEvent>> events = {
      for (final String id in _shown.toList())
        id: [
          for (final CalendarEvent event in await CalendarEventService().getEvents(id))
            if (event.isBirth || !widget.pickBirth) event,
        ],
    };
    final chronology = await CalendarSceneService().load(
      widget.calendar.id,
      calendarMath: _math!,
      related: _related,
      shown: _shown,
    );
    if (!mounted) return;
    _allEvents = events;
    _timelines = chronology.timelines;
    // (Choisir une naissance : pas de scènes)
    _scenes = widget.pickBirth ? const [] : chronology.scenes;
    _updateEvents();
  }

  /// Cherche les évènements et les scènes du mois affiché.
  void _updateEvents() {
    final CalendarMath calendarMath = _math!;
    _events.value = _spansDuring(calendarMath, calendarMath.shownDays(_year, _month));
  }

  /// Les évènements et les scènes entre deux jours, dans l'ordre d'affichage.
  List<EventSpan> _spansDuring(CalendarMath calendarMath, ({int first, int last}) days) {
    return [
      for (final CalendarEvent event in _allEvents[widget.calendar.id] ?? const [])
        ...calendarMath.occurrencesOf(event, days.first, days.last),
      // Ceux des calendriers associés, convertis à nos dates
      for (final RelatedCalendar other in _related)
        ...other.occurrencesDuring(
            _allEvents[other.calendar.id] ?? const [], days.first, days.last, calendarMath),
      // Les scènes dont on connaît le jour (déjà converties)
      for (final CalendarScene scene in _scenes)
        if (scene.precision == ScenePrecision.day &&
            scene.span.firstDay <= days.last &&
            scene.span.lastDay >= days.first)
          scene.span,
    ]..sort(EventSpan.compare);
  }

  /// Clic droit sur un évènement ou une scène : un petit menu pour changer
  /// son icône ou sa couleur (pour toutes ses fois). Une naissance n'a que la
  /// couleur.
  Future<void> _showLookMenu(EventSpan span, Offset position) async {
    final CalendarEvent event = span.event;
    // Évènement ou scène du tutoriel : rien à changer
    if (isTutorialId(event.id)) return;
    // Celui d'un calendrier associé ne se modifie que là-bas
    if (!span.isScene && event.parentCalendar != widget.calendar.id) {
      final RelatedCalendar? other =
          _related.where((other) => other.calendar.id == event.parentCalendar).firstOrNull;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Cet évènement se modifie dans son calendrier : '
            '« ${other?.calendar.name ?? ''} ».'),
      ));
      return;
    }
    final String? choice = await showFramedMenu<String>(
      context,
      anchor: position & Size.zero,
      items: [
        if (!event.isBirth)
          (value: 'icon', icon: Icons.add_location_alt_outlined, label: 'Icône…'),
        (value: 'color', icon: Icons.palette_outlined, label: 'Couleur…'),
      ],
    );
    if (choice == null || !mounted) return; // annulé
    final bool isChanged =
        span.isScene ? await _changeScene(event.id, choice) : await _changeEvent(event, choice);
    if (isChanged && mounted) await _loadEvents();
  }

  /// Choisit l'icône ou la couleur ([choice]) de l'évènement [event].
  /// Retourne false si annulé.
  Future<bool> _changeEvent(CalendarEvent event, String choice) async {
    if (choice == 'icon') {
      final picked =
          await showEventIconPicker(context, current: event.icon, color: event.color);
      if (picked == null) return false;
      await CalendarEventService().setIcon(event.id, picked.icon);
      return true;
    }
    final Color? color = await ColorChoiceDialog.show(
      context,
      title: "Couleur de l'évènement",
      initial: Color(event.color),
    );
    if (color == null) return false;
    await CalendarEventService().setColor(event.id, color.toARGB32());
    return true;
  }

  /// La même chose pour la scène [id]. (Par le provider : son dossier, s'il
  /// est ouvert derrière, se redessine aussi.)
  Future<bool> _changeScene(String id, String choice) async {
    final SceneProvider scenes = context.read<SceneProvider>();
    final Scene scene = await SceneService().loadScene(id);
    if (!mounted) return false;
    if (choice == 'icon') {
      final picked = await showSceneIconPicker(context, scene);
      if (picked == null) return false;
      await scenes.setIcon(scene, picked.icon);
      return true;
    }
    final int? color = await pickIconColor(
      context,
      title: 'Couleur de la scène',
      current: scene.color ?? Colors.amber.toARGB32(),
    );
    if (color == null) return false;
    await scenes.setColor(scene, color);
    return true;
  }

  /// « + Évènement » : fenêtre vide, au jour numéro [day], depuis toujours.
  Future<void> _addEvent(int day) async {
    final CalendarDate date = _math!.dateAt(day);
    final bool? saved = await EventEditDialog.show(
      context,
      calendarMath: _math!,
      initial: CalendarEvent(
        parentCalendar: widget.calendar.id,
        name: '',
        start: date,
        end: date,
        repeat: EventRepeat.everyYear,
      ),
    );
    if (saved != true) return;
    // Ce calendrier était décoché : on le recoche, sinon le nouvel évènement
    // ne se verrait pas
    if (!_shown.contains(widget.calendar.id)) return _setShown(widget.calendar.id, true);
    await _loadEvents();
  }

  /// Clic sur un évènement : l'ouvre en lecture, puis fait ce qu'on y a
  /// choisi (modifier ou supprimer ; seulement s'il est de ce calendrier).
  /// ([CalendarScreen.pickBirth], clic dans la carte du jour : la choisit, et
  /// ferme l'écran.)
  Future<void> _openEvent(EventSpan span) async {
    if (widget.pickBirth) {
      return Navigator.pop(context, ParticipantBirth.event(span.event.id));
    }
    // Une scène : son résumé et son encadré. (De là, on a pu aller sur sa
    // page et la changer : tout est relu.)
    if (span.isScene) {
      await SceneReadDialog.open(context, span.event.id);
      if (mounted) await _loadEvents();
      return;
    }
    final EventAction? action = await EventReadDialog.show(
      context,
      span: span,
      calendarMath: _math!,
      origin: _related
          .where((other) => other.calendar.id == span.event.parentCalendar)
          .firstOrNull,
    );
    if (action == null || !mounted) return;
    action == EventAction.edit ? await _editEvent(span) : await _deleteEvent(span);
  }

  /// Est-ce la première fois de l'évènement ? « Celle-ci et les
  /// suivantes » voudrait alors dire « toutes ». (« Depuis toujours » : il
  /// n'y a pas de première fois.)
  bool _isFirst(EventSpan span) =>
      !span.event.repeat.always && span.firstDay == _math!.dayNumberOfDate(span.event.start);

  /// Modifie un évènement, à partir de la fois [span] : toutes, ou celle-ci
  /// et les suivantes. (Pas celle-ci seule : ce serait un évènement unique.)
  /// Une naissance se modifie toujours en entier.
  Future<void> _editEvent(EventSpan span) async {
    final CalendarMath calendarMath = _math!;
    final EventScope? scope = span.event.isBirth || _isFirst(span)
        ? EventScope.all
        : await showEventScopeDialog(
            context,
            title: 'Modifier « ${span.event.name} » ?',
            message: 'Quelles fois modifier ?',
            choices: const [EventScope.next, EventScope.all],
          );
    if (scope == null || !mounted) return;
    final bool withNext = scope == EventScope.next;
    final bool? saved = await EventEditDialog.show(
      context,
      calendarMath: calendarMath,
      // Celle-ci et les suivantes deviennent un nouvel évènement…
      initial: withNext ? calendarMath.startingAt(span) : span.event,
    );
    if (saved != true) return;
    // … et quittent l'ancien
    if (withNext) await _saveWithout(span, withNext: true);
    await _loadEvents();
  }

  /// Supprime un évènement, à partir de la fois [span] : demande lesquelles.
  /// Une naissance part toujours en entier, avec ses anniversaires.
  Future<void> _deleteEvent(EventSpan span) async {
    final bool isBirth = span.event.isBirth;
    final EventScope? scope = await showEventScopeDialog(
      context,
      title: 'Supprimer « ${span.event.name} » ?',
      message: isBirth
          ? 'Sa naissance, ses anniversaires et sa mort seront supprimés. '
              "C'est irréversible."
          : "Quelles fois supprimer ? C'est irréversible.",
      choices: isBirth
          ? const [EventScope.whole]
          : [EventScope.one, if (!_isFirst(span)) EventScope.next, EventScope.all],
    );
    if (scope == null) return;
    if (scope == EventScope.all || scope == EventScope.whole) {
      await CalendarEventService().delete(span.event.id);
    } else {
      await _saveWithout(span, withNext: scope == EventScope.next);
    }
    await _loadEvents();
  }

  /// Enlève la fois [span] de son évènement ([withNext] : et les suivantes).
  /// S'il ne lui reste plus aucune date, il disparaît.
  Future<void> _saveWithout(EventSpan span, {required bool withNext}) async {
    final CalendarEvent rest = _math!.without(span, withNext: withNext);
    if (_math!.hasOccurrence(rest)) {
      await CalendarEventService().save(rest);
    } else {
      await CalendarEventService().delete(span.event.id);
    }
  }

  /// Bouton « Frises » : les ouvre ensemble ; au retour, les scènes sont
  /// relues (des frises ont pu être cochées ou décochées).
  Future<void> _openTimelines() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TimelineScreen.ofCalendar(calendar: widget.calendar),
      ),
    );
    if (mounted) await _loadEvents();
  }

  /// Roue dentée : ouvre les réglages ; au retour, ils sont relus.
  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CalendarSettingsScreen(calendar: widget.calendar),
      ),
    );
    await _load();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final CalendarMath? calendarMath = _math;
    // Marges réduites sur un petit écran
    final double side = MediaQuery.sizeOf(context).width < 600 ? 8 : 64;

    return Theme(
      data: kDarkThemeData,
      child: Scaffold(
        appBar: AppBar(
          leading: const QuietBackButton(), // retour sans infobulle
          title: OrnateTitle(widget.pickBirth
              ? 'Choisir le jour de naissance'
              : (widget.pickDay ? 'Choisir un jour' : widget.calendar.name)),
          flexibleSpace: const BandBackground(), // haut de l'image des bandes
          actions: [
            // Passe d'une vue à l'autre (l'icône montre la vue où l'on va)
            IconButton(
              icon: Icon(_yearView ? Icons.calendar_view_month : Icons.grid_view),
              tooltip: _yearView ? 'Voir le mois' : "Voir l'année",
              onPressed: () => setState(() => _yearView = !_yearView),
            ),
            if (!_isPicking) ...[
              // Les frises de ce calendrier. Leur dessin est tout en largeur :
              // le bouton est un rectangle, pas un rond
              IconButton(
                style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  fixedSize: const Size(76, 40),
                  padding: EdgeInsets.zero,
                ),
                icon: const SizedBox(
                  width: 60,
                  height: 24,
                  // (L'icône est un carré, vide en haut et en bas : il dépasse)
                  child: OverflowBox(
                    maxHeight: 60,
                    child: SmallIcon(timelineIcon, size: 60),
                  ),
                ),
                tooltip: 'Frises',
                onPressed: _openTimelines,
              ),
              if (!_isLocked)
                IconButton(
                  icon: const Icon(Icons.settings),
                  tooltip: 'Réglages du calendrier',
                  onPressed: _openSettings,
                ),
            ],
          ],
        ),
        body: Container(
          // Même fond que les notes (seuls les jours sont en marbre)
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(themedAsset('scroll_background.jpg', _readTheme)),
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              repeat: ImageRepeat.repeatY,
            ),
          ),
          // Material transparent AU-DESSUS du fond : les effets de survol
          // des boutons restent visibles
          child: Material(
            type: MaterialType.transparency,
            child: calendarMath == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: EdgeInsets.fromLTRB(side, 12, side, 16),
                    child: _yearView
                        ? _buildYearPage(calendarMath)
                        : _buildMonthPage(calendarMath),
                  ),
          ),
        ),
      ),
    );
  }

  /// Vue année : « < An 312 > », puis tous les mois.
  Widget _buildYearPage(CalendarMath calendarMath) {
    return Column(
      children: [
        _buildYearNavigation(calendarMath),
        const SizedBox(height: 12),
        Expanded(
          // Évènements relus : l'année se redessine
          child: ValueListenableBuilder(
            valueListenable: _events,
            builder: (_, _, _) => CalendarYearView(
              calendarMath: calendarMath,
              year: _year,
              events: _spansDuring(calendarMath, calendarMath.yearDays(_year)),
              onMonthTap: _openMonth,
              gold: AppColors.accent(_readTheme),
            ),
          ),
        ),
      ],
    );
  }

  /// Vue mois : l'image du mois à gauche (s'il en a une), sur toute la
  /// hauteur ; à droite, le même cadre que dans la vue année, en grand : le
  /// nom du mois et l'année dans le bandeau, puis la grille.
  Widget _buildMonthPage(CalendarMath calendarMath) {
    final CalendarMonth month = calendarMath.months[_month];
    final MonthLook look = MonthLook(month);
    final String? imagePath = month.imagePath;
    // Petit écran : pas la place pour l'image
    final bool showImage = imagePath != null && MediaQuery.sizeOf(context).width >= 600;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch, // l'image prend toute la hauteur
        children: [
          if (showImage) ...[
            // Sa largeur suit ses proportions, jusqu'à un tiers de la place
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 3),
              child: MonthImage(imagePath),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: MonthCardFrame(
              bandColor: look.color,
              onBandColor: look.textColor,
              bandHeight: 52,
              fillHeight: true,
              title: _buildMonthNavigation(calendarMath, month, look.textColor),
              child: Column(
                children: [
                  _buildWeekdayNames(calendarMath),
                  Expanded(
                    child: ValueListenableBuilder(
                      valueListenable: _events,
                      builder: (_, _, _) => _buildMonth(calendarMath),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //              NOM DU MOIS ET FLÈCHES              //
  //////////////////////////////////////////////////////

  /// « An 312 apr. J.-C. » (avec une majuscule).
  String _yearTitle(CalendarMath calendarMath) =>
      'A${calendarMath.yearLabel(_year).substring(1)}';

  /// Vue année : « < An 312 apr. J.-C. > », en or, au milieu.
  Widget _buildYearNavigation(CalendarMath calendarMath) {
    final Color gold = AppColors.accent(_readTheme);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildArrow(-1, 'Année précédente', gold),
        Flexible(child: _buildTitle(_yearTitle(calendarMath), 'Aller à une autre année', gold)),
        _buildArrow(1, 'Année suivante', gold),
      ],
    );
  }

  /// Vue mois : « (?) < Février > » à gauche, « An 312 apr. J.-C. » à
  /// droite, dans le bandeau ([color] : noir ou blanc).
  Widget _buildMonthNavigation(CalendarMath calendarMath, CalendarMonth month, Color color) {
    return Row(
      children: [
        // Le mois a les deux tiers de la largeur, l'année le reste
        Expanded(
          flex: 2,
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.help_outline, color: color),
                tooltip: 'Résumé du mois',
                onPressed: _showSummary,
              ),
              _buildArrow(-1, 'Mois précédent', color),
              Flexible(child: _buildTitle(month.name, 'Aller à un autre mois', color)),
              _buildArrow(1, 'Mois suivant', color),
            ],
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: _buildTitle(_yearTitle(calendarMath), 'Aller à une autre année', color),
          ),
        ),
      ],
    );
  }

  /// Une flèche : [step] = -1 (précédent) ou 1 (suivant).
  Widget _buildArrow(int step, String tooltip, Color color) => IconButton(
        icon: Icon(step < 0 ? Icons.chevron_left : Icons.chevron_right, color: color, size: 32),
        tooltip: tooltip,
        onPressed: () => _move(step),
      );

  /// Le nom du mois ou de l'année ; un clic ouvre la fenêtre « Aller à ».
  Widget _buildTitle(String title, String tooltip, Color color) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: _goTo,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown, // rétréci si le nom est trop long
            child: Text(
              title,
              style: TextStyle(color: color, fontSize: 28, fontFamily: kTitleFont),
            ),
          ),
        ),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                     GRILLE                       //
  //////////////////////////////////////////////////////

  /// Largeur de la colonne des noms de semaines, à gauche de la grille
  /// (0 : pas de noms, donc pas de colonne).
  double _weekNameWidth(CalendarMath calendarMath) {
    if (!calendarMath.showWeekNames) return 0;
    return MediaQuery.sizeOf(context).width < 600 ? 56 : 110;
  }

  /// La première ligne de la grille : les noms des jours de la semaine (et
  /// une case vide au-dessus des noms de semaines, s'il y en a).
  Widget _buildWeekdayNames(CalendarMath calendarMath) {
    final MonthLook look = MonthLook(calendarMath.months[_month]);
    return SizedBox(
      height: 32,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (calendarMath.showWeekNames)
            SizedBox(
              width: _weekNameWidth(calendarMath),
              // La case du coin : la couleur exacte du mois, comme le bandeau
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: look.color,
                  border: Border(right: MonthLook.line, bottom: MonthLook.line),
                ),
              ),
            ),
          for (final CalendarWeekday day in calendarMath.settings.weekdays)
            Expanded(child: _buildName(day.name, look, maxLines: 1)),
        ],
      ),
    );
  }

  /// La case avec le nom d'un jour ou d'une semaine, mise en valeur : fond
  /// de la couleur du mois en plus clair, texte gras noir ou blanc.
  Widget _buildName(String name, MonthLook look, {required int maxLines}) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: look.headerColor,
        border: Border(right: MonthLook.line, bottom: MonthLook.line),
      ),
      child: Text(
        name,
        textAlign: TextAlign.center,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis, // case étroite : « Mer… »
        style: TextStyle(color: look.headerTextColor, fontWeight: FontWeight.bold),
      ),
    );
  }

  /// Les semaines du mois, et les bandes des jours hors mois.
  Widget _buildMonth(CalendarMath calendarMath) {
    final CalendarMonth month = calendarMath.months[_month];
    final int columns = calendarMath.settings.weekdays.length;
    final int length = calendarMath.lengthOf(month, _year);
    final int first = calendarMath.firstWeekdayOf(month, _year); // cases vides avant le 1
    final int weeks = ((first + length) / columns).ceil();
    final outside = calendarMath.outsideDaysAround(_month);
    final int bands = outside.before.length + outside.after.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Les semaines se partagent la hauteur de l'écran ; s'il n'y a pas
        // assez de place, la grille défile
        final double weekHeight = math.max(
          _minWeekHeight,
          (constraints.maxHeight - bands * _outsideDayHeight) / weeks,
        );
        // Construit au fur et à mesure : un mois peut être très long
        return ListView.builder(
          // Autre mois : on repart du haut
          key: ValueKey((_year, _month)),
          itemCount: outside.before.length + weeks + outside.after.length,
          itemBuilder: (context, index) {
            int i = index;
            if (i < outside.before.length) {
              return _buildOutsideDay(calendarMath, outside.before[i]);
            }
            i -= outside.before.length;
            if (i < weeks) {
              return _buildWeek(
                month: month,
                height: weekHeight,
                columns: columns,
                // Numéro du jour de la 1re case (peut être avant le 1)
                firstDay: i * columns - first + 1,
                length: length,
                name: calendarMath.showWeekNames ? calendarMath.weekName(i) : null,
                nameWidth: _weekNameWidth(calendarMath),
              );
            }
            return _buildOutsideDay(calendarMath, outside.after[i - weeks]);
          },
        );
      },
    );
  }

  /// Une semaine : son nom à gauche si les semaines en ont un ([name]),
  /// puis une case par jour, vide avant le 1 et après la fin. Trois couches :
  /// les cases, les évènements, et les traits de la grille par-dessus.
  Widget _buildWeek({
    required CalendarMonth month,
    required double height,
    required int columns,
    required int firstDay,
    required int length,
    required String? name,
    required double nameWidth,
  }) {
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (name != null)
            SizedBox(
              width: nameWidth,
              child: _buildName(name, MonthLook(month), maxLines: 2),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                children: [
                  _buildColumns(columns, (column) {
                    final int day = firstDay + column;
                    return day >= 1 && day <= length
                        ? _buildDay(month, day)
                        // Pas de jour ici : plus sombre
                        : ColoredBox(color: Colors.black.withValues(alpha: 0.4));
                  }),
                  Positioned.fill(
                    // Choisir un jour ou une naissance : les clics traversent
                    // les évènements, c'est le jour qui les reçoit
                    child: IgnorePointer(
                      ignoring: _isPicking,
                      child: Stack(
                        children: _buildWeekEvents(
                          // Numéro du jour de la 1re case (voir CalendarMath)
                          start: _math!.dayNumberOf(month, _year, 1) + firstDay - 1,
                          // Les cases qui ont un jour
                          firstColumn: math.max(0, 1 - firstDay),
                          lastColumn: math.min(columns - 1, length - firstDay),
                          cell: Size(constraints.maxWidth / columns, height),
                        ),
                      ),
                    ),
                  ),
                  // Les clics traversent les traits
                  IgnorePointer(
                    child: _buildColumns(
                      columns,
                      (column) => DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            right: column < columns - 1 ? MonthLook.line : BorderSide.none,
                            bottom: MonthLook.line,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Une ligne de [columns] cases de même largeur.
  Widget _buildColumns(int columns, Widget Function(int column) cell) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (int i = 0; i < columns; i++) Expanded(child: cell(i))],
      );

  /// La case d'un jour : son numéro en haut à gauche ; un clic ouvre sa
  /// carte.
  Widget _buildDay(CalendarMonth month, int day) {
    return InkWell(
      onTap: () => _showDay(month, day),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
        child: Text('$day', maxLines: 1, style: const TextStyle(height: 1.2)),
      ),
    );
  }

  /// Taille d'une icône d'évènement, marge comprise.
  static const double _iconSize = 26;

  /// Place du numéro, en haut d'une case.
  static const double _dayNumberHeight = 28;

  /// Un évènement en bande. Un clic l'ouvre ; un clic droit change son icône
  /// ou sa couleur. [isStart] et [isEnd] : voir EventBand.
  Widget _buildBand(EventSpan span, {bool isStart = true, bool isEnd = true}) {
    return GestureDetector(
      onSecondaryTapUp: (details) => _showLookMenu(span, details.globalPosition),
      child: EventBand(
        span: span,
        onTap: () => _openEvent(span),
        isStart: isStart,
        isEnd: isEnd,
      ),
    );
  }

  /// Un évènement en petit : son icône, ou un rond avec sa première lettre
  /// s'il n'en a pas. Mêmes clics qu'une bande ; son nom s'affiche au survol.
  Widget _buildSmall(EventSpan span) {
    final String? icon = span.event.icon;
    return Tooltip(
      message: span.title,
      child: GestureDetector(
        onSecondaryTapUp: (details) => _showLookMenu(span, details.globalPosition),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: icon == null
              ? EventCircle(event: span.event, onTap: () => _openEvent(span))
              : InkWell(
                  onTap: () => _openEvent(span),
                  borderRadius: BorderRadius.circular(4),
                  child: EventIcon(design: icon, color: span.event.color, size: _iconSize - 4),
                ),
        ),
      ),
    );
  }

  /// Les évènements d'une semaine, posés sur ses cases (de taille [cell]) :
  /// les petits (icônes et ronds), puis les bandes (voir WeekEventsLayout).
  /// Une bande couvre d'un seul tenant tous ses jours de la semaine. S'il n'y
  /// a pas la place pour tous les petits, un rond blanc dit combien il en
  /// manque (un clic ouvre la carte du jour).
  /// [start] : numéro du jour de la colonne 0 ; seules les colonnes de
  /// [firstColumn] à [lastColumn] ont un jour.
  List<Widget> _buildWeekEvents({
    required int start,
    required int firstColumn,
    required int lastColumn,
    required Size cell,
  }) {
    final List<EventSpan> events = _events.value
        .where((span) =>
            span.firstDay <= start + lastColumn && span.lastDay >= start + firstColumn)
        .toList();
    // Où commencent les bandes : sous le numéro, et sous les petits s'il y
    // en a dans la semaine
    double topOfBands(bool hasSmall) => _dayNumberHeight + (hasSmall ? _iconSize : 0);
    final WeekEventsLayout layout = WeekEventsLayout(
      events: events,
      start: start,
      firstColumn: firstColumn,
      lastColumn: lastColumn,
      linesFor: ({required hasSmall}) =>
          math.max(1, (cell.height - topOfBands(hasSmall)) ~/ EventBand.height),
    );
    final double top = topOfBands(layout.small.any((day) => day.isNotEmpty));
    final List<Widget> result = [];

    // ── Les bandes ──
    for (final WeekBand band in layout.bands) {
      result.add(Positioned(
        left: band.from * cell.width,
        top: top + band.line * EventBand.height,
        width: (band.to - band.from + 1) * cell.width,
        child: _buildBand(
          band.span,
          isStart: band.span.firstDay >= start + band.from,
          isEnd: band.span.lastDay <= start + band.to,
        ),
      ));
    }

    // ── Les petits de chaque jour ──
    final int perRow = math.max(1, (cell.width - 4) ~/ _iconSize);
    for (int column = firstColumn; column <= lastColumn; column++) {
      final List<EventSpan> small = layout.small[column];
      // Une seule ligne ; mais s'il n'y a pas de bande ce jour-là, ils
      // peuvent prendre toute la case
      final bool hasBand =
          layout.bands.any((band) => band.from <= column && band.to >= column);
      final int rows =
          hasBand ? 1 : math.max(1, (cell.height - _dayNumberHeight) ~/ _iconSize);
      final int places = perRow * rows;
      // S'il en manque, la dernière place est pour le rond blanc
      final int shown = small.length <= places ? small.length : places - 1;

      Positioned at(int place, Widget child) => Positioned(
            left: column * cell.width + 2 + place % perRow * _iconSize,
            top: _dayNumberHeight + place ~/ perRow * _iconSize,
            child: child,
          );
      for (int place = 0; place < shown; place++) {
        result.add(at(place, _buildSmall(small[place])));
      }
      if (shown < small.length) {
        // Le clic traverse : il ouvre la carte du jour
        result.add(at(
          shown,
          IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: CountCircle(small.length - shown),
            ),
          ),
        ));
      }
    }
    return result;
  }

  /// La bande d'un jour hors mois, sur toute la largeur : « ☆ Fête du
  /// Feu », suivi de son jour de la semaine s'il en a un.
  Widget _buildOutsideDay(CalendarMath calendarMath, CalendarMonth day) {
    final String weekday = day.hasWeekday
        ? ' (${calendarMath.settings.weekdays[calendarMath.firstWeekdayOf(day, _year)].name})'
        : '';
    final Color gold = AppColors.accent(_readTheme);
    final int number = calendarMath.dayNumberOf(day, _year, 1);
    final List<EventSpan> events = _events.value.where((span) => span.isOn(number)).toList();
    return Container(
      height: _outsideDayHeight,
      decoration: BoxDecoration(
        color: gold.withValues(alpha: 0.12),
        border: Border(bottom: MonthLook.line),
      ),
      child: InkWell(
        onTap: widget.pickOutsideDays ? () => _showDay(day, 1) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(Icons.star_outline, size: 18, color: gold),
              const SizedBox(width: 8),
              Flexible(
                child: Text('${day.name}$weekday', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              // Ses évènements, à la suite (3 au plus)
              for (final EventSpan span in events.take(3))
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: IgnorePointer(
                      ignoring: _isPicking,
                      child: span.showsIcon ? _buildSmall(span) : _buildBand(span),
                    ),
                  ),
                ),
              if (events.length > 3)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: IgnorePointer(child: CountCircle(events.length - 3)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
