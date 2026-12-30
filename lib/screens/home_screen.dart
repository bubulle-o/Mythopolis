import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/providers/page_provider.dart';
import 'package:mythopolis/screens/folder_screen.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/screens/map_screen.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/screens/rubric_screen.dart';
import 'package:mythopolis/services/rubric_service.dart';
import 'package:mythopolis/screens/modify_template_screen.dart';
import 'package:mythopolis/screens/note_read_screen.dart';
import 'package:mythopolis/screens/sheet_screen.dart';
import 'package:mythopolis/screens/widgets/create_template_dialog.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/screens/widgets/favorite_star.dart';
import 'package:mythopolis/screens/widgets/framed_page.dart';
import 'package:mythopolis/screens/widgets/tab_icon.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/screens/widgets/object_actions.dart';
import 'package:mythopolis/screens/widgets/object_info_menu.dart';
import 'package:mythopolis/screens/widgets/object_selection.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/settings_button.dart';
import 'package:mythopolis/services/folder_service.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/sheet_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:provider/provider.dart';
import '../providers/folder_provider.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/providers/sheet_template_provider.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/screens/modify_rubric_template_screen.dart';
import 'package:mythopolis/screens/widgets/rubric_template_dialogs.dart';
import 'package:mythopolis/services/rubric_template_service.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/dictionary_screen.dart';
import 'package:mythopolis/screens/widgets/word_popup.dart';
import 'package:mythopolis/services/dictionary_service.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/calendar_screen.dart';
import 'package:mythopolis/screens/widgets/create_calendar_dialog.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/timeline_screen.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/screens/scene_screen.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/search_results_grid.dart';
import 'package:mythopolis/services/calendar_event_service.dart';
import 'package:mythopolis/services/text_search_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/internal_links.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Écran d'accueil — affiche les dossiers à la racine (parentFolder = null).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, RouteAware {

  late TabController _tabController;

  /// Les dossiers sélectionnés par Ctrl + clic, dans l'onglet « Dossiers »
  /// (voir ObjectSelection).
  final ObjectSelection _selection = ObjectSelection();

  /// Numéros des onglets, de haut en bas (même ordre que dans build).
  static const int _foldersTab = 0;
  static const int _dictionariesTab = 1;
  static const int _chronologyTab = 2;
  static const int _templatesTab = 3;

  /// Après une création (bouton +) : passe à l'onglet de l'objet créé,
  /// pour qu'on le voie au retour.
  void _showTab(int tab) {
    if (mounted) _tabController.animateTo(tab);
  }

  /// Les dictionnaires, de A à Z (onglet « Dictionnaires »). Pas de
  /// provider : relus ici après chaque changement (voir _loadDictionaries).
  List<Dictionary> _dictionaries = [];

  /// Les calendriers et les frises, de A à Z. Comme les dictionnaires : pas
  /// de provider, relus après chaque changement (voir _loadChronology).
  List<Calendar> _calendars = [];
  List<Timeline> _timelines = [];

  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    Future.microtask(() {
      if (!mounted) return; // écran fermé entre-temps
      context.read<FolderProvider>().loadFolders(null);
      context.read<SheetTemplateProvider>().loadTemplates();
      context.read<RubricTemplateProvider>().loadTemplates();
    });
    _loadDictionaries();
    _loadChronology();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    subscribeToRouteObserver(this, context); // pour didPopNext
  }

  /// L'accueil redevient visible (retour d'un dossier, d'une note…) : une
  /// frise a pu être créée avec une scène → l'onglet Chronologie est relu. La
  /// sélection est annulée : ses dossiers ont pu être supprimés.
  @override
  void didPopNext() {
    _selection.clear();
    _loadChronology();
  }

  /// (Re)lit la liste des dictionnaires.
  Future<void> _loadDictionaries() async {
    final List<Dictionary> dictionaries = await DictionaryService().getAllDictionaries();
    if (mounted) setState(() => _dictionaries = dictionaries);
  }

  /// (Re)lit les calendriers et les frises (supprimer un calendrier change
  /// aussi ses frises : on relit toujours les deux).
  Future<void> _loadChronology() async {
    final List<Calendar> calendars = await CalendarService().getAllCalendars();
    final List<Timeline> timelines = await TimelineService().getAllTimelines();
    if (!mounted) return;
    setState(() {
      _calendars = calendars;
      _timelines = timelines;
    });
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final templateProvider = context.watch<SheetTemplateProvider>();
    // Dossiers de la racine, triés selon le réglage (par catégorie et
    // alphabétique : de A à Z ; dernière modification : récent d'abord)
    final SortMode sortMode = context.watch<SettingsProvider>().sortMode;
    // Tutoriel masqué (Paramètres) : ses objets ne sont montrés nulle part
    // sur l'accueil (voir _isShown)
    _showTutorial = context.watch<SettingsProvider>().showTutorial;
    final List<Folder> rootFolders = sortItems(
      context.watch<FolderProvider>().getFolders(null).where((f) => _isShown(f.id)).toList(),
      sortMode,
    );

    // Le contenu des autres onglets : templates (de fiche, puis de
    // rubrique), dictionnaires, calendriers et frises
    final List<SheetTemplate> templates =
        templateProvider.getTemplates().where((t) => _isShown(t.id)).toList();
    final List<RubricTemplate> rubricTemplates = context
        .watch<RubricTemplateProvider>()
        .getTemplates()
        .where((t) => _isShown(t.id))
        .toList();
    final List<Dictionary> dictionaries =
        _dictionaries.where((d) => _isShown(d.id)).toList();
    final List<Calendar> calendars = _calendars.where((c) => _isShown(c.id)).toList();
    final List<Timeline> timelines = _timelines.where((t) => _isShown(t.id)).toList();

    // Recherche en cours : TOUS les onglets montrent les mêmes résultats,
    // ceux de toute l'appli (dossiers, notes, mots, templates…)
    final bool searching = _query.trim().isNotEmpty;
    _excerpts = TextSearchService.find(_everything?.texts ?? const [], _query);
    final List<Object> results =
        searching ? _searchResults(sortMode, [...rubricTemplates, ...templates]) : const [];

    // Même design que les dossiers (voir FramedPage)
    return FramedPage(
      title: 'Mythopolis',
      tabs: const [
        (icon: TabIcon.folder(), label: 'Dossiers'),
        // « Dd », dans la police des grands titres, un peu réduit
        (icon: TabIcon.text('Dd', scale: 0.9), label: 'Dictionnaires'),
        (
          // (un peu plus petit que la place : le sablier est très plein)
          icon: TabIcon.image('onglet_chronologie.png',
              scale: 0.9),
          label: 'Chronologie',
        ),
        (icon: TabIcon.image('onglet_template.png'), label: 'Templates'),
      ],
      tabController: _tabController,
      tabViews: searching
          // Une vue par onglet, toutes pareilles
          ? [for (int tab = 0; tab < _tabController.length; tab++) _buildResults(results)]
          : [
              // Onglet Dossiers : « Favoris » toujours en premier, quel que
              // soit le tri (d'où le + 1 et le - 1)
              ItemGrid(
                itemCount: rootFolders.length + 1,
                itemBuilder: (context, index) => index == 0
                    ? _buildFavoritesTile()
                    : _buildFolderTile(context, rootFolders[index - 1]),
              ),
              // Onglet Dictionnaires
              ItemGrid(
                itemCount: dictionaries.length,
                itemBuilder: (context, index) => _buildDictionaryTile(dictionaries[index]),
              ),
              // Onglet Chronologie : « Calendriers » puis « Frises »
              _buildChronologyTab(calendars, timelines),
              // Onglet Templates : « Rubriques » puis « Fiches »
              _buildTemplatesTab(templates, rubricTemplates),
            ],
      onBack: null, // accueil : pas de retour
      // + : la même fenêtre « Ajouter » dans tous les onglets
      onAdd: (_) => _showCreateMenu(context),
      onSearchChanged: _onSearchChanged,
      searchHint: 'Rechercher partout',
      selection: _selection,
    );
  }


  //////////////////////////////////////////////////////
  //               RECHERCHE GLOBALE                  //
  //////////////////////////////////////////////////////

  /// Texte de la recherche en cours ('' = pas de recherche).
  String _query = '';

  /// Tout le contenu de l'appli, chargé au début d'une recherche (null =
  /// pas encore chargé). Sert aussi à afficher le chemin des résultats.
  ({
    List<Folder> folders,
    List<Note> notes,
    List<Sheet> sheets,
    List<Rubric> rubrics,
    List<MapModel> maps,
    List<Scene> scenes,
    List<Dictionary> dictionaries,
    List<DictionaryWord> words, // mots de tous les dictionnaires
    List<Calendar> calendars,
    List<CalendarEvent> events, // évènements de tous les calendriers
    List<Timeline> timelines,
    // Étiquettes de chaque objet : ID → ses étiquettes (voir TagService)
    Map<String, List<Tag>> tags,
    List<SearchableText> texts, // l'intérieur de tous les textes
  })? _everything;

  /// Les objets dont un TEXTE contient la recherche : ID → l'extrait
  /// (recalculé à chaque build, voir TextSearchService).
  Map<String, SearchExcerpt> _excerpts = const {};

  /// Nouvelle frappe dans la barre de recherche. Au début d'une
  /// recherche, on (re)charge tout le contenu de l'appli.
  Future<void> _onSearchChanged(String query) async {
    final bool starting = _query.trim().isEmpty && query.trim().isNotEmpty;
    setState(() => _query = query);
    if (starting) await _loadEverything();
  }

  /// (Re)charge tout le contenu de l'appli pour la recherche.
  Future<void> _loadEverything() async {
    final folders = await FolderService().getAllFolders();
    final notes = await NoteService().getAllNotes();
    final sheets = await SheetService().getAllSheets();
    final rubrics = await RubricService().getAllRubrics();
    final maps = await MapService().getAllMaps();
    final scenes = await SceneService().getAllScenes();
    final dictionaries = await DictionaryService().getAllDictionaries();
    final words = await DictionaryService().getAllWords();
    final calendars = await CalendarService().getAllCalendars();
    final events = [
      for (final Calendar calendar in calendars)
        ...await CalendarEventService().getEvents(calendar.id),
    ];
    final timelines = await TimelineService().getAllTimelines();
    final tags = await TagService().tagsByObject();
    final texts = await TextSearchService().loadTexts();
    if (!mounted) return;
    setState(() => _everything = (
          folders: folders,
          notes: notes,
          sheets: sheets,
          rubrics: rubrics,
          maps: maps,
          scenes: scenes,
          dictionaries: dictionaries,
          words: words,
          calendars: calendars,
          events: events,
          timelines: timelines,
          tags: tags,
          texts: texts,
        ));
  }

  /// Vrai si l'objet [id] nommé [name] correspond à la recherche : par
  /// son nom, par une de ses étiquettes, OU par un de ses textes.
  bool _matches(String id, String name) =>
      matchesSearch(name, _query) ||
      matchingTags(_everything?.tags[id], _query).isNotEmpty ||
      _excerpts.containsKey(id);

  /// L'extrait à montrer sous [item] : seulement s'il n'est trouvé QUE par
  /// un de ses textes (sinon, le nom ou l'étiquette suffit).
  SearchExcerpt? _excerptOf(Object item) =>
      matchesSearch(nameOf(item), _query) || _foundTagsOf(item).isNotEmpty
          ? null
          : _excerpts[idOf(item)];

  /// Les résultats de la recherche : par nom, puis par étiquette, puis dans
  /// les textes (voir SearchResultsGrid).
  Widget _buildResults(List<Object> results) {
    return SearchResultsGrid(
      results: results,
      query: _query,
      tags: _everything?.tags ?? const {},
      // Plus hautes : le chemin et les étiquettes trouvées s'affichent
      // dessous
      cellHeight: FramedDesign.gridCellHeight + 32,
      tileBuilder: _buildResultTile,
    );
  }

  /// Éléments de toute l'appli qui correspondent (nom, étiquette ou texte),
  /// triés selon le réglage du tri. [templates] : toutes les templates (déjà
  /// lues par leurs providers, donc pas dans _everything).
  List<Object> _searchResults(SortMode sortMode, List<Object> templates) {
    final data = _everything;
    if (data == null) return const []; // pas encore chargé
    return sortItems<Object>([
      ...data.folders.where((f) => _matches(f.id, f.name)),
      ...data.notes.where((n) => _matches(n.id, n.name)),
      ...data.sheets.where((s) => _matches(s.id, s.name)),
      ...data.rubrics.where((r) => _matches(r.id, r.name)),
      ...data.maps.where((m) => _matches(m.id, m.name)),
      ...data.scenes.where((s) => _matches(s.id, s.name)),
      // Mots (et leur définition), évènements (et leurs textes)
      ...data.words.where((w) => _matches(w.id, w.name)),
      ...data.events.where((e) => _matches(e.id, e.name)),
      // Dictionnaires, calendriers, frises et templates : par leur nom
      // seulement (ni étiquettes, ni textes)
      ...data.dictionaries.where((d) => matchesSearch(d.name, _query)),
      ...data.calendars.where((c) => matchesSearch(c.name, _query)),
      ...data.timelines.where((t) => matchesSearch(t.name, _query)),
      ...templates.where((t) => matchesSearch(nameOf(t), _query)),
    ].where(_isResultShown).toList(), sortMode);
  }

  /// Le tutoriel est-il montré ? (Réglage, relu à chaque build.)
  bool _showTutorial = true;

  /// Faux si l'objet [id] fait partie du tutoriel et qu'il est masqué.
  bool _isShown(String? id) => _showTutorial || !isTutorialId(id);

  /// Pareil pour un résultat de la recherche, qui peut aussi être RANGÉ
  /// dans le tutoriel (dans un de ses dossiers, ou de ses dictionnaires).
  bool _isResultShown(Object item) {
    if (_showTutorial) return true;
    if (item is DictionaryWord) return _isShown(item.parentDictionary);
    if (item is CalendarEvent) return _isShown(item.parentCalendar);
    if (!_isShown(idOf(item))) return false;
    final String? parent = switch (item) {
      final Folder f => f.parentFolder,
      final Note n => n.parentFolder,
      final Sheet s => s.parentFolder,
      final Rubric r => r.parentFolder,
      final MapModel m => m.parentFolder,
      final Scene s => s.parentFolder,
      _ => null, // dictionnaire, calendrier, frise, template : pas de dossier
    };
    // On remonte de dossier en dossier jusqu'à la racine
    final Map<String, Folder> byId = {for (final f in _everything!.folders) f.id: f};
    for (String? id = parent; id != null; id = byId[id]?.parentFolder) {
      if (!_isShown(id)) return false;
    }
    return true;
  }

  /// Les étiquettes de [item] trouvées par la recherche, affichées en
  /// pastilles sous son nom.
  List<Tag> _foundTagsOf(Object item) =>
      matchingTags(_everything?.tags[idOf(item)], _query);

  /// Chemin d'un élément : ses dossiers parents, du plus haut au plus bas
  /// (ex. « Monde › Personnages »). Vide à la racine.
  String _pathOf(String? parentId) {
    final List<Folder> folders = _everything?.folders ?? const [];
    final Map<String, Folder> byId = {for (final f in folders) f.id: f};
    final List<String> names = [];
    while (parentId != null) {
      final Folder? parent = byId[parentId];
      if (parent == null) break;
      names.insert(0, parent.name);
      parentId = parent.parentFolder;
    }
    return names.join(' › ');
  }

  /// Un résultat de la recherche globale : icône selon le type, nom,
  /// chemin dessous, puis l'extrait ou les étiquettes trouvées.
  /// Double clic : l'ouvre (notes, fiches et cartes en lecture).
  /// Clic gauche : menu étiquettes + « Cité par » (dictionnaires,
  /// calendriers et frises, qui n'en ont pas : le menu du clic droit) ; clic
  /// droit : le même menu que dans les dossiers. Après chaque changement,
  /// les résultats sont rechargés.
  Widget _buildResultTile(Object item) {
    // Mot du dictionnaire : tuile à part (pas un écran, une fenêtre)
    if (item is DictionaryWord) return _buildWordResultTile(item);
    // Évènement : pareil, il s'ouvre dans son calendrier
    if (item is CalendarEvent) return _buildEventResultTile(item);
    // Templates : les mêmes tuiles que dans leur onglet
    if (item is SheetTemplate) return _buildTemplateTile(context, item);
    if (item is RubricTemplate) return _buildRubricTemplateTile(context, item);

    final (String name, String? parent, Widget screen) = switch (item) {
      final Folder f => (f.name, f.parentFolder, FolderScreen(folder: f)),
      final Note n => (n.name, n.parentFolder, NoteReadScreen(note: n)),
      final Sheet s => (s.name, s.parentFolder, SheetScreen(sheet: s)),
      final Rubric r => (r.name, r.parentFolder, RubricScreen(rubric: r)),
      final MapModel m => (m.name, m.parentFolder, MapScreen(map: m)),
      final Scene s => (s.name, s.parentFolder, SceneScreen(scene: s)),
      // Dictionnaire : pas de dossier parent, donc pas de chemin
      final Dictionary d => (d.name, null, DictionaryScreen(dictionary: d)),
      final Calendar c => (c.name, null, CalendarScreen(calendar: c)),
      final Timeline t => (t.name, null, TimelineScreen(timeline: t)),
      _ => ('', null, const SizedBox.shrink()),
    };
    final String path = _pathOf(parent);
    final bool hasTags = item is! Dictionary && item is! Calendar && item is! Timeline;

    return GridItem(
      // Chaque objet (notes comprises) : son icône coloriée
      image: objectIconOf(item, size: FramedDesign.gridIconSize),
      name: name,
      subtitle: path.isEmpty ? null : path,
      tags: _foundTagsOf(item),
      excerpt: _excerptOf(item),
      onInfo: !hasTags
          ? null
          : (iconRect) => showObjectInfoMenu(
                context,
                item,
                iconRect,
                onChanged: _refreshAfterChange,
              ),
      onContextMenu: (iconRect) => showItemMenu(
        context,
        item,
        iconRect,
        onChanged: _refreshAfterChange,
      ),
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => screen),
      ).then((_) {
        // Au retour : des objets ont pu être supprimés, renommés ou
        // déplacés depuis l'écran ouvert → résultats ET dossiers relus
        _refreshAfterChange();
      }),
    );
  }

  /// Un mot du dictionnaire trouvé par la recherche : icône de son
  /// dictionnaire, le mot, et le nom du dictionnaire dessous. Un clic : la
  /// petite fenêtre de sa définition. (Pas de menu : on le modifie dans son
  /// dictionnaire.)
  Widget _buildWordResultTile(DictionaryWord word) {
    // Son dictionnaire (pour l'icône et le nom), s'il est bien chargé
    final Dictionary? dictionary = _everything?.dictionaries
        .where((d) => d.id == word.parentDictionary)
        .firstOrNull;
    return GridItem(
      image: dictionary == null
          ? const Icon(Icons.auto_stories, size: FramedDesign.gridIconSize)
          : objectIconOf(dictionary, size: FramedDesign.gridIconSize),
      name: word.displayName, // « elfe₂ » s'il a plusieurs définitions
      subtitle: dictionary?.name,
      excerpt: _excerptOf(word),
      onOpen: () => showWordDefinition(context, word.id),
    );
  }

  /// Un évènement trouvé par la recherche : son icône (sinon celle de son
  /// calendrier), son nom, et le nom du calendrier dessous. Un clic : ouvre
  /// le calendrier, sur le mois de l'évènement.
  Widget _buildEventResultTile(CalendarEvent event) {
    final Calendar? calendar = _everything?.calendars
        .where((c) => c.id == event.parentCalendar)
        .firstOrNull;
    final String? icon = event.icon;
    return GridItem(
      image: icon != null
          ? EventIcon(design: icon, color: event.color, size: FramedDesign.gridIconSize)
          : calendar == null
              ? const Icon(Icons.event, size: FramedDesign.gridIconSize)
              : objectIconOf(calendar, size: FramedDesign.gridIconSize),
      name: event.name,
      subtitle: calendar?.name,
      excerpt: _excerptOf(event),
      onOpen: () => openObject(context, event.id).then((_) => _refreshAfterChange()),
    );
  }

  /// Après une action sur un résultat : recharge les résultats, les
  /// dossiers, les dictionnaires, les calendriers et les frises de l'accueil.
  void _refreshAfterChange() {
    if (!mounted) return;
    _loadEverything();
    _loadDictionaries();
    _loadChronology();
    context.read<FolderProvider>().loadFolders(null);
  }


  //////////////////////////////////////////////////////
  //               TUILES DE LA GRILLE                //
  //////////////////////////////////////////////////////

  // Clic droit sur une tuile : menu commun (voir showItemMenu, dans
  // object_actions.dart) à côté de l'icône.

  /// Tuile du faux dossier « Favoris » (l'étoile ronde des jauges). Double
  /// clic : l'ouvre, comme un dossier. Il ne se modifie pas : pas de menu, et
  /// il ne se sélectionne pas.
  Widget _buildFavoritesTile() {
    return GridItem(
      // Plus petite que les icônes des dossiers, au milieu de la case
      image: const Center(child: FavoriteStar(size: FramedDesign.gridIconSize * 0.65)),
      name: 'Favoris',
      // Un simple clic ne fait rien (sans onInfo, il ouvrirait)
      onInfo: (_) async => false,
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => FolderScreen.favorites()),
      ).then((_) {
        // Au retour : un dossier de l'accueil a pu changer
        if (mounted) context.read<FolderProvider>().loadFolders(null);
      }),
    );
  }

  /// Tuile d'un dossier. Double clic : l'ouvre ; clic : menu étiquettes +
  /// « Cité par » (voir showObjectInfoMenu) ; Ctrl + clic : le sélectionne.
  Widget _buildFolderTile(BuildContext context, Folder folder) {
    return GridItem(
      image: objectIconOf(folder, size: FramedDesign.gridIconSize),
      name: folder.name,
      onInfo: (iconRect) => showObjectInfoMenu(context, folder, iconRect),
      onContextMenu: (iconRect) => showItemMenu(context, folder, iconRect),
      selection: _selection,
      item: folder,
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => FolderScreen(folder: folder)),
      ).then((_) {
        // Au retour : la liste a pu changer
        if (context.mounted) context.read<FolderProvider>().loadFolders(null);
      }),
    );
  }

  /// Tuile d'un dictionnaire (icône encrier + plume coloriée). Double
  /// clic : l'ouvre ; clic ou clic droit : Renommer, couleur de la plume,
  /// Supprimer, Exporter. Au retour ou après une action : liste relue.
  Widget _buildDictionaryTile(Dictionary dictionary) {
    return GridItem(
      image: objectIconOf(dictionary, size: FramedDesign.gridIconSize),
      name: dictionary.name,
      onContextMenu: (iconRect) => showItemMenu(
        context,
        dictionary,
        iconRect,
        onChanged: _loadDictionaries,
      ),
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => DictionaryScreen(dictionary: dictionary)),
      ).then((_) => _loadDictionaries()),
    );
  }

  /// Tuile d'un calendrier (icône Flutter coloriée). Mêmes gestes que les
  /// dictionnaires.
  Widget _buildCalendarTile(Calendar calendar) {
    return GridItem(
      image: objectIconOf(calendar, size: FramedDesign.gridIconSize),
      name: calendar.name,
      onContextMenu: (iconRect) => showItemMenu(
        context,
        calendar,
        iconRect,
        onChanged: _loadChronology,
      ),
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => CalendarScreen(calendar: calendar)),
      ).then((_) => _loadChronology()),
    );
  }

  /// Tuile d'une frise (icône Flutter coloriée). Mêmes gestes que les
  /// calendriers.
  Widget _buildTimelineTile(Timeline timeline) {
    return GridItem(
      image: objectIconOf(timeline, size: FramedDesign.gridIconSize),
      name: timeline.name,
      onContextMenu: (iconRect) => showItemMenu(
        context,
        timeline,
        iconRect,
        onChanged: _loadChronology,
      ),
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => TimelineScreen(timeline: timeline)),
      ).then((_) => _loadChronology()),
    );
  }

  /// Tuile d'une template. Double clic : ouvre l'éditeur ; clic ou clic
  /// droit : le menu des actions (pas d'étiquettes ni de « Cité par » pour
  /// les templates).
  Widget _buildTemplateTile(BuildContext context, SheetTemplate template) {
    return GridItem(
      image: objectIconOf(template, size: FramedDesign.gridIconSize),
      name: template.name,
      // Taille des pages, en petit sous le nom
      subtitle: '${template.canvasWidth} × ${template.canvasHeight} px',
      onContextMenu: (iconRect) => showItemMenu(context, template, iconRect),
      onOpen: () {
        if (_isLockedTemplate(context, template.id)) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => ModifyTemplateScreen(template: template)),
        ).then((_) {
          if (context.mounted) {
            context.read<PageProvider>().loadPagesFromTemplate(template.id);
          }
        });
      },
    );
  }

  /// Une template du tutoriel ne s'ouvre pas (son écran ne sert qu'à
  /// modifier) : affiche un message qui l'explique, et retourne true.
  bool _isLockedTemplate(BuildContext context, String id) {
    if (!isTutorialId(id)) return false;
    showErrorMessage(
      context,
      Exception("La template du tutoriel ne se modifie pas. Pour l'essayer, "
          'duplique-la avec un clic droit.'),
    );
    return true;
  }


  /// Tuile d'une template de RUBRIQUE (timbre et son icône, pas de
  /// sous-titre). Mêmes gestes que les templates de fiche.
  Widget _buildRubricTemplateTile(BuildContext context, RubricTemplate template) {
    return GridItem(
      image: objectIconOf(template, size: FramedDesign.gridIconSize),
      name: template.name,
      onContextMenu: (iconRect) => showItemMenu(context, template, iconRect),
      onOpen: () => _openRubricTemplate(context, template),
    );
  }

  /// Ouvre l'éditeur d'une template de rubrique ; au retour, relit la
  /// liste des templates.
  Future<void> _openRubricTemplate(BuildContext context, RubricTemplate template) async {
    if (_isLockedTemplate(context, template.id)) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ModifyRubricTemplateScreen(template: template)),
    );
    if (context.mounted) context.read<RubricTemplateProvider>().loadTemplates();
  }


  //////////////////////////////////////////////////////
  //                ONGLET CHRONOLOGIE                //
  //////////////////////////////////////////////////////

  /// L'onglet Chronologie : les calendriers, puis les frises, chacun sous
  /// son titre (comme l'onglet Templates).
  Widget _buildChronologyTab(List<Calendar> calendars, List<Timeline> timelines) {
    return SectionedItemGrid(sections: [
      (
        title: 'Calendriers',
        itemCount: calendars.length,
        cellHeight: FramedDesign.gridCellHeight,
        itemBuilder: (context, index) => _buildCalendarTile(calendars[index]),
      ),
      (
        title: 'Frises',
        itemCount: timelines.length,
        cellHeight: FramedDesign.gridCellHeight,
        itemBuilder: (context, index) => _buildTimelineTile(timelines[index]),
      ),
    ]);
  }


  //////////////////////////////////////////////////////
  //                 ONGLET TEMPLATES                 //
  //////////////////////////////////////////////////////

  /// L'onglet Templates : un titre et une grille par sorte de template,
  /// dans une seule zone qui défile (voir SectionedItemGrid).
  Widget _buildTemplatesTab(List<SheetTemplate> sheetTemplates, List<RubricTemplate> rubricTemplates) {
    return SectionedItemGrid(sections: [
      // Rubriques puis fiches : même ordre que dans les dossiers
      (
        title: 'Rubriques',
        itemCount: rubricTemplates.length,
        cellHeight: FramedDesign.gridCellHeight,
        itemBuilder: (context, index) => _buildRubricTemplateTile(context, rubricTemplates[index]),
      ),
      (
        title: 'Fiches',
        itemCount: sheetTemplates.length,
        // Un peu plus hautes : la taille des pages s'affiche dessous
        cellHeight: FramedDesign.gridCellHeight + 16,
        itemBuilder: (context, index) => _buildTemplateTile(context, sheetTemplates[index]),
      ),
    ]);
  }


  //////////////////////////////////////////////////////
  //                    CRÉATION                      //
  //////////////////////////////////////////////////////

  /// Bouton + (le même dans tous les onglets) : fenêtre (au milieu de
  /// l'écran, même cadre que dans les dossiers) importer, nouveau dossier,
  /// dictionnaire, calendrier, template de fiche ou de rubrique.
  Future<void> _showCreateMenu(BuildContext context) async {
    final String? choice = await showAddDialog<String>(
      context,
      // 2 lignes de 3 : Importer, Dossier, Dictionnaire / Calendrier,
      // Template de fiche, Template de rubrique. (Une frise se crée en même
      // temps qu'une scène, dans un dossier : voir CreateSceneDialog.)
      rowLengths: const [3, 3],
      [
        (
          value: 'import',
          icon: const Icon(Icons.file_download, color: Colors.white, size: addIconSize),
          label: 'Importer',
        ),
        // Dossier par défaut comme dans la grille, template jaune et
        // blanche (voir whiteObjectIcon)
        (
          value: 'folder',
          icon: whiteObjectIcon(ObjectKind.folder, size: addIconSize),
          label: 'Dossier',
        ),
        (
          value: 'dictionary',
          icon: whiteObjectIcon(ObjectKind.dictionary, size: addIconSize),
          label: 'Dictionnaire',
        ),
        (
          value: 'calendar',
          icon: whiteObjectIcon(ObjectKind.calendar, size: addIconSize),
          label: 'Calendrier',
        ),
        (
          value: 'template',
          icon: whiteObjectIcon(ObjectKind.sheetTemplate, size: addIconSize),
          label: 'Template de fiche',
        ),
        // Le timbre vide, blanc
        (
          value: 'rubricTemplate',
          icon: whiteObjectIcon(ObjectKind.rubricTemplate, size: addIconSize),
          label: 'Template de rubrique',
        ),
      ],
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'import':
        // Fichier .mytho à l'accueil (une note, fiche, carte ou scène seule va
        // dans le dossier « Import », voir ImportService), puis rechargement
        if (await importFromFile(context, null) && context.mounted) {
          context.read<FolderProvider>().loadFolders(null);
          context.read<SheetTemplateProvider>().loadTemplates();
          context.read<RubricTemplateProvider>().loadTemplates();
          _loadDictionaries(); // un dictionnaire a pu arriver
          _loadChronology(); // pareil : un calendrier, une frise
        }
      case 'folder': _showCreateFolderDialog(context);
      case 'dictionary': _showCreateDictionaryDialog(context);
      case 'calendar': _createCalendar(context);
      case 'template': _showCreateTemplateDialog(context);
      case 'rubricTemplate': _showCreateRubricTemplateDialog(context);
    }
  }

  /// « Template de rubrique » : demande le nom, crée la template (avec sa
  /// catégorie « Général »), puis ouvre directement son éditeur.
  void _showCreateRubricTemplateDialog(BuildContext context) {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    // Navigateur de l'appli, gardé pour ouvrir l'éditeur après la fenêtre
    final NavigatorState navigator = Navigator.of(context);
    String? createdId; // rempli si la création a réussi

    showRubricNameDialog(
      context,
      title: 'Nouvelle template de rubrique',
      hint: 'Nom de la template',
      confirm: 'Créer',
      onSubmit: (name) async => createdId = await provider.createTemplate(name),
    ).then((_) async {
      final String? id = createdId;
      if (id == null) return; // annulé
      _showTab(_templatesTab);
      final RubricTemplate template = await RubricTemplateService().loadTemplate(id);
      if (!navigator.mounted) return;
      await navigator.push(MaterialPageRoute(
        builder: (context) => ModifyRubricTemplateScreen(template: template),
      ));
      provider.loadTemplates(); // au retour
    });
  }

  // Fenêtres à un seul champ : la touche Entrée fait la même chose que le
  // bouton de validation (submit), si le champ est rempli.

  /// Demande le nom du template, puis ouvre le dialog de choix du format.
  void _showCreateTemplateDialog(BuildContext context) {
    final TextEditingController controller = TextEditingController();
    // [context] vient souvent du menu « + » (feuille du bas), qui se ferme
    // aussitôt : on garde le NAVIGATEUR de l'appli, qui existe toujours,
    // pour ouvrir ensuite la fenêtre de format.
    final NavigatorState navigator = Navigator.of(context);

    showDialog(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (dialogContext) {
        void submit() {
          if (controller.text.isEmpty) return;
          Navigator.pop(dialogContext); // ferme la popup du nom
          showDialog<bool>(
            context: navigator.context, // toujours valide
            barrierDismissible: false,
            builder: (_) => CreateTemplateDialog(name: controller.text),
          ).then((created) {
            if (created == true) _showTab(_templatesTab);
          });
        }

        return FramedDialog(
          title: Text('Nouvelle template'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(hintText: 'Nom de la template'),
            onSubmitted: (_) => submit(), // touche Entrée
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Annuler'),
            ),
            TextButton(onPressed: submit, child: Text('Suivant')),
          ],
        );
      },
    );
  }

  /// « Dictionnaire » : demande le nom, crée le dictionnaire, puis l'ouvre
  /// directement (pour y ajouter des entrées).
  void _showCreateDictionaryDialog(BuildContext context) {
    final TextEditingController controller = TextEditingController();
    final NavigatorState navigator = Navigator.of(context);
    // Anti double-clic : « Créer » bloqué 0,5 s après un clic
    final ClickCooldown cooldown = ClickCooldown();

    showDialog(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (dialogContext) {
        Future<void> submit() async {
          if (controller.text.trim().isEmpty) return;
          try {
            final Dictionary dictionary =
                await DictionaryService().createDictionary(controller.text);
            if (!dialogContext.mounted) return;
            Navigator.pop(dialogContext);
            _showTab(_dictionariesTab);
            await _loadDictionaries();
            // Ouvre le nouveau dictionnaire ; au retour, liste relue
            await navigator.push(MaterialPageRoute(
              builder: (context) => DictionaryScreen(dictionary: dictionary),
            ));
            await _loadDictionaries();
          } catch (e) {
            if (!dialogContext.mounted) return;
            showErrorMessage(dialogContext, e);
          }
        }

        return FramedDialog(
          title: const Text('Nouveau dictionnaire'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Nom du dictionnaire'),
            onSubmitted: (_) => cooldown.run(submit), // touche Entrée
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            // Grisé pendant le blocage anti double-clic
            ListenableBuilder(
              listenable: cooldown,
              builder: (context, _) => TextButton(
                onPressed: cooldown.isBlocked ? null : () => cooldown.run(submit),
                child: const Text('Créer'),
              ),
            ),
          ],
        );
      },
    );
  }

  /// « Calendrier » : fenêtre du nom et des options de base (voir
  /// CreateCalendarDialog), puis ouvre le calendrier créé.
  Future<void> _createCalendar(BuildContext context) async {
    final NavigatorState navigator = Navigator.of(context);
    final Calendar? calendar = await CreateCalendarDialog.show(context);
    if (calendar == null) return; // annulé
    _showTab(_chronologyTab);
    await _loadChronology();
    if (!navigator.mounted) return;
    await navigator.push(MaterialPageRoute(
      builder: (context) => CalendarScreen(calendar: calendar),
    ));
    await _loadChronology(); // au retour
  }

  void _showCreateFolderDialog(BuildContext context) {
    final TextEditingController controller = TextEditingController();
    // Anti double-clic : « Créer » bloqué 0,5 s après un clic (voir ClickCooldown)
    final ClickCooldown cooldown = ClickCooldown();

    showDialog(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) {
        Future<void> submit() async {
          if (controller.text.isEmpty) return;
          try {
            await context.read<FolderProvider>().createFolder(
              controller.text,
              null,
              null,
            );
            if (!context.mounted) return;
            Navigator.pop(context);
            _showTab(_foldersTab);
          } catch (e) {
            if (!context.mounted) return;
            showErrorMessage(context, e);
          }
        }

        return FramedDialog(
          title: Text('Nouveau dossier'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(hintText: 'Nom du dossier'),
            onSubmitted: (_) => cooldown.run(submit), // touche Entrée
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Annuler'),
            ),
            // Grisé pendant le blocage anti double-clic
            ListenableBuilder(
              listenable: cooldown,
              builder: (context, _) => TextButton(
                onPressed: cooldown.isBlocked ? null : () => cooldown.run(submit),
                child: Text('Créer'),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _tabController.dispose();
    _selection.dispose();
    super.dispose();
  }
}
