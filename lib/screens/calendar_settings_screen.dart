import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/screens/widgets/auto_save_field.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
import 'package:mythopolis/screens/widgets/link_calendar_dialog.dart';
import 'package:mythopolis/screens/widgets/word_picker_dialog.dart';
import 'package:mythopolis/services/calendar_event_service.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/month_look.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/pick_image.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/rubric_date_service.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Les réglages d'un calendrier, sur une seule page :
/// - visibles : le jour, la semaine, les mois (et jours hors mois), les
///   saisons, les calendriers associés ;
/// - repliées, dans « Options avancées » : semaine qui recommence, noms des
///   semaines, années bissextiles, ères.
///
/// Pas de bouton « Valider » : chaque changement est enregistré tout de
/// suite (voir [_CalendarSettingsScreenState._change]).
class CalendarSettingsScreen extends StatefulWidget {
  final Calendar calendar;

  const CalendarSettingsScreen({super.key, required this.calendar});

  @override
  State<CalendarSettingsScreen> createState() => _CalendarSettingsScreenState();
}

class _CalendarSettingsScreenState extends State<CalendarSettingsScreen> {
  /// Les réglages, modifiés directement (null : pas encore lus).
  CalendarSettings? _settings;

  /// Les calendriers reliés à celui-ci, et ceux qu'on peut lui associer.
  CalendarNetwork _network = (related: const [], available: const []);

  /// Ceux qu'on propose d'associer (pas celui du tutoriel s'il est masqué).
  List<CalendarWithMath> get _available =>
      _network.available.where((other) => isOffered(other.calendar.id)).toList();

  /// Posée juste sous la liste des mois : sert à défiler jusqu'au mois
  /// qu'on vient d'ajouter.
  final GlobalKey _endOfMonths = GlobalKey();

  /// Toujours en thème sombre, comme les notes et les dictionnaires.
  static const AppTheme _readTheme = AppTheme.dark;

  /// Hauteur d'une ligne de la liste des mois.
  static const double _monthRowHeight = 52;


  //////////////////////////////////////////////////////
  //              LECTURE, ENREGISTREMENT             //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final CalendarSettings settings = await CalendarService().loadSettings(widget.calendar.id);
    final CalendarNetwork network = await CalendarLinkService().loadNetwork(widget.calendar.id);
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _network = network;
    });
  }

  /// Relit seulement les associations (après un ajout ou une suppression).
  Future<void> _loadNetwork() async {
    final CalendarNetwork network = await CalendarLinkService().loadNetwork(widget.calendar.id);
    if (mounted) setState(() => _network = network);
  }

  /// Tous les changements passent par ici : applique [edit] aux réglages,
  /// redessine la page, puis enregistre. Retourne false si c'est refusé (des
  /// scènes datées se contrediraient) : la page reprend alors les réglages
  /// d'avant. [removedMonth] : voir CalendarService.saveSettings.
  Future<bool> _change(void Function(CalendarSettings settings) edit,
      {MonthMove? removedMonth}) async {
    final CalendarSettings settings = _settings!;
    setState(() => edit(settings));
    try {
      await CalendarService()
          .saveSettings(widget.calendar.id, settings, removedMonth: removedMonth);
      return true;
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
      await _load();
      return false;
    }
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final CalendarSettings? settings = _settings;
    return Theme(
      data: kDarkThemeData,
      child: Scaffold(
        appBar: AppBar(
          leading: const QuietBackButton(), // retour sans infobulle
          title: OrnateTitle('Réglages : ${widget.calendar.name}'),
          flexibleSpace: const BandBackground(), // haut de l'image des bandes
        ),
        body: Container(
          // Même fond que les notes et les dictionnaires
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(themedAsset('scroll_background.jpg', _readTheme)),
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              repeat: ImageRepeat.repeatY,
            ),
          ),
          // Material transparent AU-DESSUS du fond : les effets de survol et
          // de clic sont peints sur lui, donc visibles
          child: Theme(
            data: MenuLook.theme(context), // boutons et champs dorés
            child: Material(
              type: MaterialType.transparency,
              child: settings == null
                  ? const Center(child: CircularProgressIndicator())
                  : _buildPage(settings),
            ),
          ),
        ),
      ),
    );
  }

  /// La page : une seule zone qui défile (la liste des mois en fait partie,
  /// pour que la page suive quand on glisse un mois vers le bas).
  Widget _buildPage(CalendarSettings settings) {
    // Marges réduites sur un petit écran
    final double side = MediaQuery.sizeOf(context).width < 600 ? 16 : 64;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 24, side, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDaySection(settings),
                const SizedBox(height: 32),
                _buildWeekSection(settings),
                const SizedBox(height: 32),
                _buildMonthsTitle(settings),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: side),
          sliver: _buildMonthList(settings),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 0, side, 48),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(key: _endOfMonths, height: 32),
                _buildSeasonsSection(settings),
                const SizedBox(height: 32),
                _buildLinksSection(settings),
                const SizedBox(height: 32),
                _buildAdvanced(settings),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Le titre d'une partie, en or, avec ses boutons « + » à côté.
  Widget _buildTitle(String title, [List<Widget> buttons = const []]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            title,
            style: TextStyle(
              color: AppColors.accent(_readTheme),
              fontSize: 24,
              fontFamily: kTitleFont,
            ),
          ),
          ...buttons,
        ],
      ),
    );
  }

  /// Un bouton « + … » ([onPressed] null : grisé, maximum atteint).
  Widget _buildAddButton(String label, VoidCallback? onPressed) => TextButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.add, size: 18),
        label: Text(label),
      );

  /// La corbeille d'une ligne ([onPressed] null : grisée).
  Widget _buildDeleteButton(VoidCallback? onPressed) => IconButton(
        onPressed: onPressed,
        icon: const Icon(Icons.delete_outline, size: 20),
        tooltip: 'Supprimer',
      );

  /// Une phrase avec des champs au milieu, qui passe à la ligne si elle
  /// est trop longue.
  Widget _buildSentence(List<Widget> children) => Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );


  //////////////////////////////////////////////////////
  //                      JOUR                        //
  //////////////////////////////////////////////////////

  Widget _buildDaySection(CalendarSettings settings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Jour'),
        _buildSentence([
          AutoSaveField.number(
            value: settings.hoursPerDay,
            max: CalendarLimits.hoursPerDay,
            onChanged: (hours) => _change((s) => s.hoursPerDay = hours!),
          ),
          const Text('heures de'),
          AutoSaveField.number(
            value: settings.minutesPerHour,
            max: CalendarLimits.minutesPerHour,
            onChanged: (minutes) => _change((s) => s.minutesPerHour = minutes!),
          ),
          const Text('minutes'),
        ]),
      ],
    );
  }


  //////////////////////////////////////////////////////
  //                     SEMAINE                      //
  //////////////////////////////////////////////////////

  Widget _buildWeekSection(CalendarSettings settings) {
    final int count = settings.weekdays.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Semaine ($count jour${count > 1 ? 's' : ''})', [
          _buildAddButton(
            'Jour',
            count >= CalendarLimits.weekdays
                ? null
                : () => _change((s) => s.weekdays.add(CalendarWeekday('Jour ${count + 1}'))),
          ),
        ]),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            for (final CalendarWeekday day in settings.weekdays) _buildWeekday(settings, day),
          ],
        ),
      ],
    );
  }

  /// Un jour de la semaine : poignée ≡, nom, corbeille. On peut lâcher un
  /// autre jour dessus : il prend alors sa place.
  Widget _buildWeekday(CalendarSettings settings, CalendarWeekday day) {
    return DragTarget<CalendarWeekday>(
      key: ObjectKey(day),
      onWillAcceptWithDetails: (details) => details.data != day,
      onAcceptWithDetails: (details) => _change((s) {
        final int to = s.weekdays.indexOf(day);
        s.weekdays.remove(details.data);
        s.weekdays.insert(to, details.data);
      }),
      builder: (context, candidates, _) => Container(
        // Encadré quand un autre jour est au-dessus
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: candidates.isEmpty ? Colors.transparent : AppColors.accent(_readTheme),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Draggable<CalendarWeekday>(
              data: day,
              // Ce qui suit la souris : le nom du jour
              feedback: Material(
                color: AppColors.toolbarFill,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(day.name, style: const TextStyle(color: Colors.white)),
                ),
              ),
              child: _dragHandle,
            ),
            AutoSaveField.text(
              value: day.name,
              width: 110,
              onChanged: (name) => _change((_) => day.name = name),
            ),
            // Il faut garder au moins un jour
            _buildDeleteButton(settings.weekdays.length > 1
                ? () => _change((s) => s.weekdays.remove(day))
                : null),
          ],
        ),
      ),
    );
  }

  /// La poignée ≡ (à entourer de ce qui permet de glisser).
  static const Widget _dragHandle = MouseRegion(
    cursor: SystemMouseCursors.move,
    child: Padding(
      padding: EdgeInsets.all(6),
      child: Icon(Icons.drag_handle, size: 18),
    ),
  );


  //////////////////////////////////////////////////////
  //              MOIS ET JOURS HORS MOIS             //
  //////////////////////////////////////////////////////

  Widget _buildMonthsTitle(CalendarSettings settings) {
    final int days = settings.daysPerYear;
    // Encore de la place pour une ligne, et pour au moins un jour ?
    final bool canAdd =
        settings.months.length < CalendarLimits.months && days < CalendarLimits.daysPerYear;
    return _buildTitle('Mois ($days jour${days > 1 ? 's' : ''} par an)', [
      _buildAddButton(
        'Mois',
        canAdd
            ? () => _addMonth(CalendarMonth(
                  name: 'Mois ${settings.monthCount + 1}',
                  // 30 jours, ou ce qu'il reste avant le maximum
                  days: math.min(30, CalendarLimits.daysPerYear - days),
                ))
            : null,
      ),
      _buildAddButton(
        'Jour hors mois',
        canAdd
            ? () => _addMonth(CalendarMonth(
                  name: 'Jour hors mois',
                  days: 1,
                  isMonth: false,
                  hasWeekday: false,
                ))
            : null,
      ),
    ]);
  }

  /// Ajoute [month] à la fin de la liste, puis défile jusqu'à lui (on le
  /// glisse ensuite où on veut).
  void _addMonth(CalendarMonth month) {
    _change((s) => s.months.add(month));
    // Après le dessin : la nouvelle ligne existe
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final BuildContext? end = _endOfMonths.currentContext;
      if (end == null) return;
      Scrollable.ensureVisible(
        end,
        duration: const Duration(milliseconds: 250),
        // Défile seulement si la fin de la liste est plus bas que l'écran
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  /// Supprime [month]. S'il recevait le jour des années bissextiles, c'est
  /// le premier mois restant qui le reçoit. Les saisons qui y commençaient
  /// passent au 1er jour du mois suivant.
  /// Refusé si la date commune avec un autre calendrier est dans ce mois.
  /// S'il contient des évènements, des dates de rubriques ou de scènes :
  /// confirmation, puis eux aussi passent au 1er jour du mois suivant.
  Future<void> _removeMonth(CalendarMonth month) async {
    for (final RelatedCalendar other in _network.related) {
      if (other.link?.dateIn(widget.calendar.id).monthId == month.id) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('« ${month.name} » contient la date commune avec '
              '« ${other.calendar.name} » : supprime d\'abord cette association.'),
        ));
        return;
      }
    }
    // Le vrai mois suivant (après le dernier : le premier de l'année d'après)
    final List<CalendarMonth> months = _settings!.months;
    final CalendarMonth firstMonth = months.firstWhere((m) => m.isMonth && m != month);
    final CalendarMonth? later =
        months.skip(months.indexOf(month) + 1).where((m) => m.isMonth).firstOrNull;
    final CalendarMonth next = later ?? firstMonth;

    final String calendarId = widget.calendar.id;
    final int count = await CalendarEventService().countInMonth(calendarId, month.id);
    final int dates = await RubricDateService().countDates(calendarId, monthId: month.id);
    final int scenes = await SceneTimeService().countInMonth(calendarId, month.id);
    // Dans l'encadré des scènes : les lignes Date et les naissances
    final int fields = await SceneFieldService().countDates(calendarId, monthId: month.id) +
        await SceneParticipantService().countBirthDays(calendarId, monthId: month.id);
    if (!mounted) return;
    if (count > 0 || dates > 0 || scenes > 0 || fields > 0) {
      if (!await _confirmRemoveMonth(month, next, count, dates, scenes, fields)) return;
      if (!mounted) return;
    }

    final int yearShift = later == null ? 1 : 0;
    final bool saved = await _change((s) {
      s.months.remove(month);
      if (month.hasLeapDay) firstMonth.hasLeapDay = true;
      for (final CalendarSeason season in s.seasons) {
        if (season.monthId == month.id) {
          season.monthId = next.id;
          season.day = 1;
        }
      }
    }, removedMonth: (monthId: month.id, nextId: next.id, yearShift: yearShift));
    if (!saved) return; // refusé : le mois est encore là, rien ne bouge

    await CalendarEventService().moveOutOfMonth(calendarId, month.id,
        nextId: next.id, yearShift: yearShift);
    await RubricDateService().moveOutOfMonth(calendarId, month.id,
        nextId: next.id, yearShift: yearShift);
    await SceneFieldService().moveOutOfMonth(calendarId, month.id,
        nextId: next.id, yearShift: yearShift);
    await SceneParticipantService().moveOutOfMonth(calendarId, month.id,
        nextId: next.id, yearShift: yearShift);
  }

  /// Demande s'il faut vraiment supprimer [month], qui contient [count]
  /// évènements, [dates] dates de rubriques, la date de [scenes] scènes et
  /// [fields] dates de leurs lignes personnalisées ; tout ira dans [next].
  Future<bool> _confirmRemoveMonth(CalendarMonth month, CalendarMonth next, int count,
      int dates, int scenes, int fields) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text('Supprimer « ${month.name} » ?'),
        // Une phrase pour les évènements, une pour les dates de rubriques
        content: Text([
          if (count == 1)
            'Son évènement passera au 1er jour de « ${next.name} ».'
          else if (count > 1)
            'Ses $count évènements passeront au 1er jour de « ${next.name} ».',
          if (dates == 1)
            '1 date de rubrique passera au 1er jour de « ${next.name} ».'
          else if (dates > 1)
            '$dates dates de rubriques passeront au 1er jour de « ${next.name} ».',
          if (scenes == 1)
            'La date d\'1 scène passera dans « ${next.name} ».'
          else if (scenes > 1)
            'Les dates de $scenes scènes passeront dans « ${next.name} ».',
          if (fields == 1)
            "1 date dans l'encadré d'une scène passera au 1er jour de « ${next.name} »."
          else if (fields > 1)
            "$fields dates dans l'encadré de scènes passeront au 1er jour de « ${next.name} ».",
        ].join('\n')),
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
    return confirmed == true;
  }

  /// La liste des mois, dans l'ordre de l'année ; on la réordonne avec ≡.
  Widget _buildMonthList(CalendarSettings settings) {
    return SliverReorderableList(
      itemExtent: _monthRowHeight,
      itemCount: settings.months.length,
      // [to] : la place finale (Flutter tient déjà compte du retrait)
      onReorderItem: (from, to) {
        if (from != to) _change((s) => s.months.insert(to, s.months.removeAt(from)));
      },
      // La ligne glissée garde le thème de la page
      proxyDecorator: (child, _, _) => Theme(
        data: Theme.of(context),
        child: Material(color: AppColors.toolbarFill, child: child),
      ),
      itemBuilder: (context, index) => _buildMonthRow(settings, index),
    );
  }

  /// Une ligne : poignée ≡, nom, couleur, image, durée (ou « jour hors
  /// mois »), corbeille.
  Widget _buildMonthRow(CalendarSettings settings, int index) {
    final CalendarMonth month = settings.months[index];
    // Petit écran : pas de mot « jours », pour laisser de la place au nom
    final bool isSmall = MediaQuery.sizeOf(context).width < 600;
    return Row(
      key: ObjectKey(month),
      children: [
        ReorderableDragStartListener(index: index, child: _dragHandle),
        Flexible(
          child: AutoSaveField.text(
            value: month.name,
            onChanged: (name) => _change((_) => month.name = name),
          ),
        ),
        SizedBox(width: isSmall ? 0 : 16),
        if (month.isMonth) ...[
          IconButton(
            onPressed: () => _pickMonthColor(month),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.circle, color: MonthLook(month).color),
            tooltip: 'Couleur du mois',
          ),
          _buildMonthImageButton(month),
          SizedBox(width: isSmall ? 0 : 8),
          AutoSaveField.number(
            value: month.days,
            // Sans dépasser la plus longue année possible
            max: CalendarLimits.daysPerYear - settings.daysPerYear + month.days,
            onChanged: (days) => _change((_) => month.days = days!),
          ),
          if (!isSmall) ...[
            const SizedBox(width: 8),
            Text(month.days > 1 ? 'jours' : 'jour'),
          ],
        ] else
          Flexible(child: _buildOutsideDayOptions(month)),
        const SizedBox(width: 8),
        // Il faut garder au moins un vrai mois
        _buildDeleteButton(
            month.isMonth && settings.monthCount <= 1 ? null : () => _removeMonth(month)),
      ],
    );
  }

  /// Le rond : choisit la couleur du mois (« Par défaut » : doré).
  Future<void> _pickMonthColor(CalendarMonth month) async {
    final Color? color = await ColorChoiceDialog.show(
      context,
      title: 'Couleur du mois',
      initial: MonthLook(month).color,
      allowReset: true,
    );
    if (color == null || !mounted) return;
    await _change((_) => month.color = color == kNoColor ? null : color.toARGB32());
  }

  /// Le bouton de l'image du mois. Sans image : un clic en choisit une.
  /// Avec une image (icône dorée) : un petit menu, la changer ou la retirer.
  Widget _buildMonthImageButton(CalendarMonth month) {
    if (month.imagePath == null) {
      return IconButton(
        onPressed: () => _pickMonthImage(month),
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        tooltip: 'Ajouter une image',
      );
    }
    return PopupMenuButton<VoidCallback>(
      onSelected: (action) => action(),
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      icon: Icon(Icons.image, color: AppColors.accent(_readTheme)),
      tooltip: 'Image du mois',
      itemBuilder: (context) => [
        PopupMenuItem(
          value: () => _pickMonthImage(month),
          child: const Text("Changer l'image"),
        ),
        PopupMenuItem(
          value: () => _change((_) => month.imagePath = null),
          child: const Text("Retirer l'image"),
        ),
      ],
    );
  }

  /// Choisit et recadre l'image du mois.
  Future<void> _pickMonthImage(CalendarMonth month) async {
    final String? path = await pickAndCropImage(context);
    if (path != null && mounted) await _change((_) => month.imagePath = path);
  }

  /// Jour hors mois : « jour hors mois », et la case « compte dans la
  /// semaine » (cochée : il est aussi un lundi, un mardi…).
  Widget _buildOutsideDayOptions(CalendarMonth month) {
    return FittedBox(
      fit: BoxFit.scaleDown, // rétréci sur un petit écran
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const Icon(Icons.star_outline, size: 18),
          const SizedBox(width: 4),
          const Text('jour hors mois'),
          const SizedBox(width: 12),
          Checkbox(
            value: month.hasWeekday,
            onChanged: (checked) => _change((_) => month.hasWeekday = checked!),
          ),
          const Text('compte dans la semaine'),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                     SAISONS                      //
  //////////////////////////////////////////////////////

  Widget _buildSeasonsSection(CalendarSettings settings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Saisons', [
          _buildAddButton(
            'Saison',
            settings.seasons.length >= CalendarLimits.seasons ? null : _addSeason,
          ),
        ]),
        if (settings.seasons.isEmpty)
          const Text('Aucune pour l\'instant.')
        else
          const Text('Chaque saison dure jusqu\'au début de la suivante.'),
        for (final CalendarSeason season in settings.seasons) _buildSeason(settings, season),
      ],
    );
  }

  /// Une ligne : couleur, nom, « commence le [20] [Mars] », entrée de
  /// dictionnaire, corbeille.
  Widget _buildSeason(CalendarSettings settings, CalendarSeason season) {
    final CalendarMonth month =
        settings.months.firstWhere((month) => month.id == season.monthId);
    // Le plus grand jour possible (29 pour un février bissextile)
    final int lastDay = month.days + (month.hasLeapDay && settings.leapRule != null ? 1 : 0);
    return Padding(
      key: ObjectKey(season),
      padding: const EdgeInsets.only(top: 8),
      child: _buildSentence([
        IconButton(
          onPressed: () => _pickSeasonColor(season),
          icon: Icon(Icons.circle, color: Color(season.color)),
          tooltip: 'Couleur de la saison',
        ),
        AutoSaveField.text(
          value: season.name,
          width: 180,
          onChanged: (name) => _change((_) => season.name = name),
        ),
        const Text('commence le'),
        AutoSaveField.number(
          // Mois raccourci depuis : on montre son dernier jour
          value: math.min(season.day, lastDay),
          max: lastDay,
          onChanged: (day) => _change((_) => season.day = day!),
        ),
        DropdownButton<int>(
          value: season.monthId,
          items: [
            for (final CalendarMonth month in settings.months)
              if (month.isMonth) DropdownMenuItem(value: month.id, child: Text(month.name)),
          ],
          onChanged: (monthId) => _change((_) => season.monthId = monthId!),
        ),
        // Livre doré : reliée à une entrée ; blanc : pas encore
        IconButton(
          onPressed: () => _pickSeasonWord(season),
          icon: Icon(
            season.wordId == null ? Icons.menu_book_outlined : Icons.menu_book,
            size: 20,
            color: season.wordId == null ? null : AppColors.accent(_readTheme),
          ),
          tooltip: season.wordId == null
              ? 'Relier à une entrée de dictionnaire'
              : 'Reliée à une entrée de dictionnaire',
        ),
        _buildDeleteButton(() => _change((s) => s.seasons.remove(season))),
      ]),
    );
  }

  /// « + Saison » : commence le 1er jour du premier mois où aucune saison
  /// ne commence encore.
  void _addSeason() => _change((s) {
        final Set<int> taken = {for (final season in s.seasons) season.monthId};
        final List<CalendarMonth> months = s.months.where((month) => month.isMonth).toList();
        const List<int> colors = CalendarSeason.defaultColors;
        s.seasons.add(CalendarSeason(
          name: 'Saison ${s.seasons.length + 1}',
          color: colors[s.seasons.length % colors.length],
          monthId: months
              .firstWhere((month) => !taken.contains(month.id), orElse: () => months.first)
              .id,
        ));
      });

  Future<void> _pickSeasonColor(CalendarSeason season) async {
    final Color? color = await ColorChoiceDialog.show(
      context,
      title: 'Couleur de la saison',
      initial: Color(season.color),
    );
    if (color != null && mounted) await _change((_) => season.color = color.toARGB32());
  }

  /// Le livre : choisit l'entrée de dictionnaire, ou retire le lien.
  Future<void> _pickSeasonWord(CalendarSeason season) async {
    final chosen = await showWordPicker(
      context,
      confirmLabel: 'Relier',
      currentWordId: season.wordId,
    );
    if (chosen != null && mounted) await _change((_) => season.wordId = chosen.word?.id);
  }


  //////////////////////////////////////////////////////
  //              CALENDRIERS ASSOCIÉS                //
  //////////////////////////////////////////////////////

  Widget _buildLinksSection(CalendarSettings settings) {
    final CalendarMath here = CalendarMath(settings);
    final bool alone = _network.related.isEmpty && _available.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Calendriers associés', [
          // Grisé s'il n'y a plus aucun calendrier à associer
          _buildAddButton('Associer', _available.isEmpty ? null : () => _addLink(here)),
        ]),
        if (alone)
          const Text('Crée un autre calendrier pour pouvoir les associer.')
        else if (_network.related.isEmpty)
          const Text('Aucun pour l\'instant.'),
        for (final RelatedCalendar other in _network.related) _buildLink(here, other),
      ],
    );
  }

  /// Une ligne : « **Elfes**  1 Janvier, an 300 = 1 Floraison, an 1 », avec
  /// une corbeille ; ou « **Nains**  par l'intermédiaire de : Elfes ».
  Widget _buildLink(CalendarMath here, RelatedCalendar other) {
    final CalendarLink? link = other.link;
    String text;
    if (link == null) {
      text = "par l'intermédiaire de : ${other.path.join(', ')}";
    } else {
      final CalendarMath there = other.calendarMath;
      final int dayHere = here.dayNumberOfDate(link.dateIn(widget.calendar.id));
      final int dayThere = there.dayNumberOfDate(link.dateIn(other.calendar.id));
      text = '${here.dateLabel(dayHere)}  =  ${there.dateLabel(dayThere)}';
    }
    return Row(
      children: [
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text.rich(TextSpan(children: [
              TextSpan(
                text: '${other.calendar.name}   ',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              TextSpan(text: text),
            ])),
          ),
        ),
        if (link != null) _buildDeleteButton(() => _removeLink(link)),
      ],
    );
  }

  /// « + Associer » : fenêtre de la date commune, puis relecture.
  Future<void> _addLink(CalendarMath here) async {
    final bool? created = await LinkCalendarDialog.show(
      context,
      current: (calendar: widget.calendar, calendarMath: here),
      available: _available,
    );
    if (created == true) await _loadNetwork();
  }

  Future<void> _removeLink(CalendarLink link) async {
    try {
      await CalendarLinkService().deleteLink(link);
    } catch (e) {
      // Refusé : des frises de ces calendriers partagent une scène
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
      return;
    }
    await _loadNetwork();
  }


  //////////////////////////////////////////////////////
  //               OPTIONS AVANCÉES                   //
  //////////////////////////////////////////////////////

  /// Les réglages dont on a rarement besoin, repliés au départ.
  Widget _buildAdvanced(CalendarSettings settings) {
    return ExpansionTile(
      title: const Text('Options avancées'),
      shape: const Border(), // pas de traits au-dessus et en dessous
      controlAffinity: ListTileControlAffinity.leading,
      expandedAlignment: Alignment.centerLeft, // (sinon centré)
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        _buildTitle("D'un mois à l'autre"),
        DropdownButton<bool>(
          value: settings.weekRestarts,
          items: const [
            DropdownMenuItem(value: false, child: Text('La semaine continue')),
            DropdownMenuItem(value: true, child: Text('La semaine recommence à chaque mois')),
          ],
          onChanged: (restarts) => _change((s) => s.weekRestarts = restarts!),
        ),
        const SizedBox(height: 8),
        _buildWeekNames(settings),
        const SizedBox(height: 24),
        _buildLeapSection(settings),
        const SizedBox(height: 24),
        _buildErasSection(settings),
      ],
    );
  }


  // ── Noms des semaines ──

  /// La case « Donner un nom aux semaines », et un champ par semaine du
  /// mois le plus long. Case grisée si la semaine continue d'un mois à
  /// l'autre (les noms déjà choisis sont gardés).
  Widget _buildWeekNames(CalendarSettings settings) {
    final CalendarMath calendarMath = CalendarMath(settings);
    final int count = math.min(calendarMath.maxWeeksPerMonth, CalendarLimits.weekNames);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: calendarMath.showWeekNames,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Donner un nom aux semaines'),
          subtitle: Text(settings.weekRestarts
              ? 'Les mêmes noms servent pour tous les mois.'
              : 'Possible seulement si la semaine recommence à chaque mois.'),
          onChanged: settings.weekRestarts
              ? (checked) => _change((s) => s.hasWeekNames = checked!)
              : null,
        ),
        if (calendarMath.showWeekNames)
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              for (int i = 0; i < count; i++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${i + 1}'),
                    const SizedBox(width: 8),
                    AutoSaveField.text(
                      value: calendarMath.weekName(i),
                      width: 130,
                      onChanged: (name) => _renameWeek(calendarMath, i, name),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  /// Nomme la semaine [index]. Les semaines d'avant qui n'ont pas encore de
  /// nom reçoivent le leur (« Semaine 1 »…), pour que la liste soit sans trou.
  void _renameWeek(CalendarMath calendarMath, int index, String name) => _change((s) {
        while (s.weekNames.length <= index) {
          s.weekNames.add(calendarMath.weekName(s.weekNames.length));
        }
        s.weekNames[index] = name;
      });


  // ── Années bissextiles ──

  Widget _buildLeapSection(CalendarSettings settings) {
    final LeapRule? rule = settings.leapRule;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Années bissextiles', [
          Switch(value: rule != null, onChanged: _setLeapYears),
        ]),
        if (rule == null)
          const Text("Toutes les années ont le même nombre de jours.")
        else ...[
          _buildSentence([
            const Text('Un jour de plus en'),
            _buildLeapMonthMenu(settings),
            const Text('tous les'),
            _buildLeapNumber(
              rule.every,
              (every) => (every: every!, except: rule.except, unless: rule.unless),
            ),
            const Text('ans,'),
          ]),
          const SizedBox(height: 8),
          _buildSentence([
            const Text('sauf tous les'),
            _buildLeapNumber(
              rule.except,
              // Plus d'exception : plus besoin de la dernière règle non plus
              (except) => (
                every: rule.every,
                except: except,
                unless: except == null ? null : rule.unless,
              ),
              canBeEmpty: true,
            ),
            const Text('ans (facultatif)'),
          ]),
          // Seulement s'il y a une exception
          if (rule.except != null) ...[
            const SizedBox(height: 8),
            _buildSentence([
              const Text('mais quand même tous les'),
              _buildLeapNumber(
                rule.unless,
                (unless) => (every: rule.every, except: rule.except, unless: unless),
                canBeEmpty: true,
              ),
              const Text('ans (facultatif)'),
            ]),
          ],
        ],
      ],
    );
  }

  /// Un nombre d'années de la règle ; [newRule] fabrique la règle avec le
  /// nouveau nombre (null = champ vidé).
  Widget _buildLeapNumber(
    int? value,
    LeapRule Function(int? value) newRule, {
    bool canBeEmpty = false,
  }) {
    return AutoSaveField.number(
      value: value,
      max: CalendarLimits.year,
      canBeEmpty: canBeEmpty,
      onChanged: (number) => _change((s) => s.leapRule = newRule(number)),
    );
  }

  /// Le menu du mois qui reçoit le jour en plus.
  Widget _buildLeapMonthMenu(CalendarSettings settings) {
    return DropdownButton<CalendarMonth>(
      value: settings.months.where((month) => month.hasLeapDay).firstOrNull,
      items: [
        for (final CalendarMonth month in settings.months)
          if (month.isMonth) DropdownMenuItem(value: month, child: Text(month.name)),
      ],
      onChanged: (chosen) => _change((s) {
        for (final CalendarMonth month in s.months) {
          month.hasLeapDay = month == chosen;
        }
      }),
    );
  }

  /// Interrupteur : active (tous les 4 ans) ou retire les années
  /// bissextiles. À l'activation, le jour va au 1er mois si aucun n'est
  /// encore choisi.
  void _setLeapYears(bool active) => _change((s) {
        s.leapRule = active ? (every: 4, except: null, unless: null) : null;
        if (active && !s.months.any((month) => month.hasLeapDay)) {
          s.months.firstWhere((month) => month.isMonth).hasLeapDay = true;
        }
      });


  // ── Ères ──

  Widget _buildErasSection(CalendarSettings settings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Ères', [_buildAddButton('Ère', _addEra)]),
        // Les années avant l'an 1
        _buildSentence([
          const Text("Nom des années avant l'an 1 :"),
          AutoSaveField.text(
            value: settings.nameBeforeYearOne,
            hint: 'ex. av. J.-C.',
            canBeEmpty: true,
            onChanged: (name) => _change((s) => s.nameBeforeYearOne = name),
          ),
        ]),
        for (final CalendarEra era in settings.eras)
          Padding(
            key: ObjectKey(era),
            padding: const EdgeInsets.only(top: 8),
            child: _buildSentence([
              AutoSaveField.text(
                value: era.name,
                onChanged: (name) => _change((_) => era.name = name),
              ),
              const Text("à partir de l'an"),
              AutoSaveField(
                value: '${era.startYear}',
                width: 72,
                digitsOnly: true,
                // Un nombre, et pas l'année d'une autre ère
                isValid: (text) {
                  final int year = int.tryParse(text) ?? 0;
                  return year >= 1 &&
                      !settings.eras.any((other) => other != era && other.startYear == year);
                },
                onChanged: (text) => _change((_) => era.startYear = int.parse(text)),
              ),
              _buildDeleteButton(() => _change((s) => s.eras.remove(era))),
            ]),
          ),
      ],
    );
  }

  /// « + Ère » : commence à l'an 1 s'il n'y en a pas encore, sinon 100 ans
  /// après la dernière (ou la première année libre avant le maximum).
  void _addEra() => _change((s) {
        final Set<int> taken = {for (final era in s.eras) era.startYear};
        int year = taken.isEmpty
            ? 1
            : math.min(taken.reduce(math.max) + 100, CalendarLimits.year);
        while (taken.contains(year)) {
          year--;
        }
        s.eras.add(CalendarEra(name: 'Nouvelle ère', startYear: year));
      });
}
