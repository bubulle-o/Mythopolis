import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/screens/calendar_settings_screen.dart';
import 'package:mythopolis/screens/widgets/calendar_day_dialog.dart';
import 'package:mythopolis/screens/widgets/event_band.dart';
import 'package:mythopolis/screens/widgets/event_edit_dialog.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/event_read_dialog.dart';
import 'package:mythopolis/screens/widgets/event_scope_dialog.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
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
/// En haut à droite : passer d'une vue à l'autre, et les réglages.
/// Un clic sur un jour ouvre sa carte (voir CalendarDayDialog) ; un clic
/// sur un évènement (icône ou bande) ouvre l'évènement.
///
/// Le calendrier se rouvre sur le dernier mois consulté.
class CalendarScreen extends StatefulWidget {
  final Calendar calendar;

  const CalendarScreen({super.key, required this.calendar});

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

  /// Ceux du mois affiché, dans l'ordre d'affichage (un évènement répété y
  /// est une fois par date). Un ValueNotifier : la carte du jour, ouverte
  /// par-dessus, est prévenue aussi.
  final ValueNotifier<List<EventSpan>> _events = ValueNotifier(const []);

  /// Le mois affiché : son année et sa place parmi les vrais mois (voir
  /// CalendarMath).
  int _year = 1;
  int _month = 0;

  /// true : vue année ; false : vue mois.
  bool _yearView = false;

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
      _related = network.related;
      final CalendarMath calendarMath = CalendarMath(settings);
      _math = calendarMath;
      _year = last.year;
      // Des mois ont pu être supprimés : on reste dans la liste
      _month = math.min(last.month, calendarMath.months.length - 1);
    });
    await _loadEvents();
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
    CalendarService().saveLastViewed(widget.calendar.id, year, month);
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
  void _showDay(CalendarMonth entry, int day) {
    final CalendarMath calendarMath = _math!;
    final int number = calendarMath.dayNumberOf(entry, _year, day);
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
        onAdd: () => _addEvent(number),
        onOpen: _openEvent,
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
        calendars: [widget.calendar, for (final other in _related) other.calendar],
        isShown: _shown.contains,
        onShownChanged: _setShown,
      ),
    );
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

  /// (Re)lit les évènements ; la vue mois et la carte du jour se
  /// redessinent.
  Future<void> _loadEvents() async {
    final Map<String, List<CalendarEvent>> events = {
      for (final String id in _shown.toList()) id: await CalendarEventService().getEvents(id),
    };
    if (!mounted) return;
    _allEvents = events;
    _updateEvents();
  }

  /// Cherche les évènements du mois affiché.
  void _updateEvents() {
    final CalendarMath calendarMath = _math!;
    final days = calendarMath.shownDays(_year, _month);
    _events.value = [
      for (final CalendarEvent event in _allEvents[widget.calendar.id] ?? const [])
        ...calendarMath.occurrencesOf(event, days.first, days.last),
      // Ceux des calendriers associés, convertis à nos dates
      for (final RelatedCalendar other in _related)
        ...other.occurrencesDuring(
            _allEvents[other.calendar.id] ?? const [], days.first, days.last, calendarMath),
    ]..sort(EventSpan.compare);
  }

  /// « + Évènement » : fenêtre vide, au jour numéro [day].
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
  Future<void> _openEvent(EventSpan span) async {
    final EventAction? action = await EventReadDialog.show(
      context,
      span: span,
      calendarMath: _math!,
      origin: _related
          .where((other) => other.calendar.id == span.event.parentCalendar)
          .firstOrNull,
    );
    if (action == null || !mounted) return;
    if (span.event.repeat != null) return _changeRepeated(span, action);
    switch (action) {
      case EventAction.edit:
        final bool? saved =
            await EventEditDialog.show(context, calendarMath: _math!, initial: span.event);
        if (saved != true) return;
      case EventAction.delete:
        final bool? confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => FramedDialog(
            title: Text('Supprimer « ${span.event.name} » ?'),
            content: const Text('Cette action est irréversible.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Supprimer'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await CalendarEventService().delete(span.event.id);
    }
    await _loadEvents();
  }

  /// Modifie ou supprime un évènement répété, à partir de la fois [span] :
  /// demande d'abord lesquels changer (voir EventScope).
  Future<void> _changeRepeated(EventSpan span, EventAction action) async {
    final CalendarMath calendarMath = _math!;
    final CalendarEvent event = span.event;
    final bool isEdit = action == EventAction.edit;
    final EventScope? scope = await showEventScopeDialog(
      context,
      title: '${isEdit ? 'Modifier' : 'Supprimer'} « ${event.name} » ?',
      message: isEdit ? null : 'Cet évènement se répète. La suppression est irréversible.',
      isFirst: span.firstDay == calendarMath.dayNumberOfDate(event.start),
    );
    if (scope == null || !mounted) return;

    if (scope == EventScope.all) {
      if (isEdit) {
        final bool? saved =
            await EventEditDialog.show(context, calendarMath: calendarMath, initial: event);
        if (saved != true) return;
      } else {
        await CalendarEventService().delete(event.id);
      }
    } else {
      final bool withNext = scope == EventScope.next;
      // Modifier : cette fois (avec ou sans les suivantes) devient un
      // évènement à part
      if (isEdit) {
        final bool? saved = await EventEditDialog.show(
          context,
          calendarMath: calendarMath,
          initial: calendarMath.detached(span, withNext: withNext),
          canRepeat: withNext,
        );
        if (saved != true) return;
      }
      // Dans les deux cas, elle quitte l'ancien ; s'il ne lui reste plus
      // aucune date, il disparaît
      final CalendarEvent rest = calendarMath.without(span, withNext: withNext);
      if (calendarMath.hasOccurrence(rest)) {
        await CalendarEventService().save(rest);
      } else {
        await CalendarEventService().delete(event.id);
      }
    }
    await _loadEvents();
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
          title: OrnateTitle(widget.calendar.name),
          flexibleSpace: const BandBackground(), // haut de l'image des bandes
          actions: [
            // Passe d'une vue à l'autre (l'icône montre la vue où l'on va)
            IconButton(
              icon: Icon(_yearView ? Icons.calendar_view_month : Icons.grid_view),
              tooltip: _yearView ? 'Voir le mois' : "Voir l'année",
              onPressed: () => setState(() => _yearView = !_yearView),
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'Réglages du calendrier',
              onPressed: _openSettings,
            ),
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
          child: CalendarYearView(
            calendarMath: calendarMath,
            year: _year,
            onMonthTap: _openMonth,
            gold: AppColors.accent(_readTheme),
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
                  ..._buildWeekEvents(
                    // Numéro du jour de la 1re case (voir CalendarMath)
                    start: _math!.dayNumberOf(month, _year, 1) + firstDay - 1,
                    // Les cases qui ont un jour
                    firstColumn: math.max(0, 1 - firstDay),
                    lastColumn: math.min(columns - 1, length - firstDay),
                    cell: Size(constraints.maxWidth / columns, height),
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

  /// Un évènement : son icône (un seul jour, et une icône choisie) ou sa
  /// bande. Un clic l'ouvre ; l'icône montre son nom au survol.
  Widget _buildEvent(EventSpan span) {
    if (!span.showsIcon) return EventBand(event: span.event, onTap: () => _openEvent(span));
    return Tooltip(
      message: span.event.name,
      child: InkWell(
        onTap: () => _openEvent(span),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: EventIcon(
            design: span.event.icon!,
            color: span.event.color,
            size: _iconSize - 4,
          ),
        ),
      ),
    );
  }

  /// Les évènements d'une semaine, posés sur ses cases (de taille [cell]) :
  /// une ligne d'icônes, puis les bandes. Une bande couvre d'un seul tenant
  /// tous ses jours de la semaine. S'il n'y a pas la place pour toutes, la
  /// dernière ligne dit combien il en manque chaque jour : « + 2 autres »
  /// (un clic ouvre la carte du jour).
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
    // Combien d'évènements par colonne, et combien ne sont pas montrés
    final List<int> total = List.filled(lastColumn + 1, 0);
    final List<int> hidden = List.filled(lastColumn + 1, 0);
    final List<Widget> result = [];

    // ── Les icônes : celles qui tiennent dans la case ──
    final int iconsPerDay = math.max(1, (cell.width - 4) ~/ _iconSize);
    double top = _dayNumberHeight;
    for (final EventSpan span in events.where((span) => span.showsIcon)) {
      final int column = span.firstDay - start;
      final int place = total[column]++;
      if (place >= iconsPerDay) {
        hidden[column]++;
        continue;
      }
      result.add(Positioned(
        left: column * cell.width + 2 + place * _iconSize,
        top: _dayNumberHeight,
        child: _buildEvent(span),
      ));
      top = _dayNumberHeight + _iconSize; // les bandes passent dessous
    }

    // ── Les bandes : chacune sur la première ligne libre ──
    final List<int> lineEnds = []; // dernière colonne occupée de chaque ligne
    final List<({EventSpan span, int from, int to, int line})> bands = [];
    for (final EventSpan span in events.where((span) => !span.showsIcon)) {
      final int from = math.max(firstColumn, span.firstDay - start);
      final int to = math.min(lastColumn, span.lastDay - start);
      int line = lineEnds.indexWhere((end) => end < from);
      if (line < 0) {
        line = lineEnds.length;
        lineEnds.add(to);
      } else {
        lineEnds[line] = to;
      }
      bands.add((span: span, from: from, to: to, line: line));
    }

    // S'il en manque, la dernière ligne sert à « + 2 autres »
    final int lines = math.max(1, (cell.height - top) ~/ EventBand.height);
    final bool allFit = lineEnds.length <= lines && !hidden.any((count) => count > 0);
    final int shownLines = allFit ? lines : lines - 1;
    for (final band in bands) {
      final bool isShown = band.line < shownLines;
      for (int column = band.from; column <= band.to; column++) {
        total[column]++;
        if (!isShown) hidden[column]++;
      }
      if (!isShown) continue;
      result.add(Positioned(
        left: band.from * cell.width,
        top: top + band.line * EventBand.height,
        width: (band.to - band.from + 1) * cell.width,
        child: EventBand(
          event: band.span.event,
          onTap: () => _openEvent(band.span),
          isStart: band.span.firstDay >= start + band.from,
          isEnd: band.span.lastDay <= start + band.to,
        ),
      ));
    }

    // ── « + 2 autres » ──
    for (int column = firstColumn; column <= lastColumn; column++) {
      final int count = hidden[column];
      if (count == 0) continue;
      final String plural = count > 1 ? 's' : '';
      result.add(Positioned(
        left: column * cell.width + 6,
        top: top + shownLines * EventBand.height,
        width: math.max(0, cell.width - 8),
        // Le clic traverse : il ouvre la carte du jour
        child: IgnorePointer(
          child: Text(
            count == total[column] ? '$count évènement$plural' : '+ $count autre$plural',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, height: 1.2),
          ),
        ),
      ));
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
        onTap: () => _showDay(day, 1),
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
                    child: _buildEvent(span),
                  ),
                ),
              if (events.length > 3)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text('+ ${events.length - 3}'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
