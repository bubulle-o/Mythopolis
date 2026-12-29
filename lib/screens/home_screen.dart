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
import 'package:mythopolis/screens/widgets/framed_page.dart';
import 'package:mythopolis/screens/widgets/tab_icon.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/screens/widgets/object_actions.dart';
import 'package:mythopolis/screens/widgets/object_info_menu.dart';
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
  /// frise a pu être créée avec une scène → l'onglet Chronologie est relu.
  @override
  void didPopNext() => _loadChronology();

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

    // Templates (de fiche, puis de rubrique), filtrées par la recherche si
    // elle est ouverte
    final List<SheetTemplate> templates = templateProvider
        .getTemplates()
        .where((t) => _isShown(t.id) && matchesSearch(t.name, _query))
        .toList();
    final List<RubricTemplate> rubricTemplates = context
        .watch<RubricTemplateProvider>()
        .getTemplates()
        .where((t) => _isShown(t.id) && matchesSearch(t.name, _query))
        .toList();

    // Dictionnaires, filtrés par la recherche si elle est ouverte
    final List<Dictionary> dictionaries = _dictionaries
        .where((d) => _isShown(d.id) && matchesSearch(d.name, _query))
        .toList();

    // Calendriers et frises, filtrés de la même façon
    final List<Calendar> calendars =
        _calendars.where((c) => _isShown(c.id) && matchesSearch(c.name, _query)).toList();
    final List<Timeline> timelines =
        _timelines.where((t) => _isShown(t.id) && matchesSearch(t.name, _query)).toList();

    // Recherche en cours : l'onglet Dossiers montre les résultats de
    // TOUTE l'appli (dossiers, notes, cartes, scènes…), avec leur chemin
    final bool searching = _query.trim().isNotEmpty;
    final List<Object> results = searching ? _searchResults(sortMode) : const [];

    // Même design que les dossiers (voir FramedPage)
    return FramedPage(
      title: 'Mythopolis',
      tabs: const [
        // Tous les dossiers (et la recherche globale)
        (icon: TabIcon.folder(), label: 'Dossiers'),
        // Icône PROVISOIRE (livre ouvert de Flutter), en attendant son dessin
        (icon: TabIcon.flutter(Icons.auto_stories), label: 'Dictionnaires'),
        (
          // (un peu plus étroit et plus haut que le dessin)
          icon: TabIcon.image('onglet_chronologie.png',
              scale: 0.8, stretchX: 0.9, stretchY: 1.12),
          label: 'Chronologie',
        ),
        (icon: TabIcon.image('onglet_template.png'), label: 'Templates'),
      ],
      tabController: _tabController,
      tabViews: [
        // Onglet Dossiers (ou résultats de la recherche globale)
        searching
            ? ItemGrid(
                itemCount: results.length,
                // Plus hautes : le chemin et les étiquettes trouvées
                // s'affichent dessous
                cellHeight: FramedDesign.gridCellHeight + 32,
                itemBuilder: (context, index) => _buildResultTile(results[index]),
              )
            : ItemGrid(
                itemCount: rootFolders.length,
                itemBuilder: (context, index) => _buildFolderTile(context, rootFolders[index]),
              ),
        // Onglet Dictionnaires : les dictionnaires (filtrés par la
        // recherche si elle est ouverte)
        ItemGrid(
          itemCount: dictionaries.length,
          itemBuilder: (context, index) => _buildDictionaryTile(dictionaries[index]),
        ),
        // Onglet Chronologie : deux sections, « Calendriers » puis « Frises »
        _buildChronologyTab(calendars, timelines),
        // Onglet Templates : deux sections, « Fiches » puis « Rubriques »
        _buildTemplatesTab(templates, rubricTemplates),
      ],
      onBack: null, // accueil : pas de retour
      // + : la même fenêtre « Ajouter » dans tous les onglets
      onAdd: (_) => _showCreateMenu(context),
      onSearchChanged: _onSearchChanged,
      searchHint: 'Rechercher partout',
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
    List<Timeline> timelines,
    // Étiquettes de chaque objet : ID → ses étiquettes (voir TagService)
    Map<String, List<Tag>> tags,
  })? _everything;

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
    final timelines = await TimelineService().getAllTimelines();
    final tags = await TagService().tagsByObject();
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
          timelines: timelines,
          tags: tags,
        ));
  }

  /// Vrai si l'objet [id] nommé [name] correspond à la recherche : par
  /// son nom, OU par une de ses étiquettes.
  bool _matches(String id, String name) =>
      matchesSearch(name, _query) ||
      matchingTags(_everything?.tags[id], _query).isNotEmpty;

  /// Éléments de toute l'appli qui correspondent (nom ou étiquette), triés
  /// selon le réglage du tri.
  List<Object> _searchResults(SortMode sortMode) {
    final data = _everything;
    if (data == null) return const []; // pas encore chargé
    return sortItems<Object>([
      ...data.folders.where((f) => _matches(f.id, f.name)),
      ...data.notes.where((n) => _matches(n.id, n.name)),
      ...data.sheets.where((s) => _matches(s.id, s.name)),
      ...data.rubrics.where((r) => _matches(r.id, r.name)),
      ...data.maps.where((m) => _matches(m.id, m.name)),
      ...data.scenes.where((s) => _matches(s.id, s.name)),
      // Dictionnaires et mots : par leur nom seulement (pas d'étiquettes)
      ...data.dictionaries.where((d) => matchesSearch(d.name, _query)),
      ...data.words.where((w) => matchesSearch(w.name, _query)),
      // Calendriers et frises : pareil, par leur nom seulement
      ...data.calendars.where((c) => matchesSearch(c.name, _query)),
      ...data.timelines.where((t) => matchesSearch(t.name, _query)),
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
    if (!_isShown(idOf(item))) return false;
    final String? parent = switch (item) {
      final Folder f => f.parentFolder,
      final Note n => n.parentFolder,
      final Sheet s => s.parentFolder,
      final Rubric r => r.parentFolder,
      final MapModel m => m.parentFolder,
      final Scene s => s.parentFolder,
      _ => null, // dictionnaire, calendrier, frise : pas de dossier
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
  /// chemin dessous, puis les étiquettes trouvées (en or).
  /// Double clic : l'ouvre (notes, fiches et cartes en lecture).
  /// Clic gauche : menu étiquettes + « Cité par » ; clic droit : le même
  /// menu que dans les dossiers. Après chaque changement, les résultats
  /// sont rechargés.
  Widget _buildResultTile(Object item) {
    // Mot du dictionnaire : tuile à part (pas un écran, une fenêtre)
    if (item is DictionaryWord) return _buildWordResultTile(item);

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

    return GridItem(
      // Chaque objet (notes comprises) : son icône coloriée
      image: objectIconOf(item, size: FramedDesign.gridIconSize),
      name: name,
      subtitle: path.isEmpty ? null : path,
      tags: _foundTagsOf(item),
      onInfo: (iconRect) => showObjectInfoMenu(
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
  /// dictionnaire, le mot, et le nom du dictionnaire dessous. Double clic :
  /// la petite fenêtre de sa définition. (Pas de menu : on le modifie dans
  /// son dictionnaire.)
  Widget _buildWordResultTile(DictionaryWord word) {
    // Son dictionnaire (pour l'icône et le nom), s'il est bien chargé
    final Dictionary? dictionary = _everything?.dictionaries
        .where((d) => d.id == word.parentDictionary)
        .firstOrNull;
    return GridItem(
      image: dictionary == null
          ? const Icon(Icons.auto_stories, size: FramedDesign.gridIconSize)
          : objectIconOf(dictionary, size: FramedDesign.gridIconSize),
      name: word.name,
      subtitle: dictionary?.name,
      onOpen: () => showWordDefinition(context, word.id),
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

  /// Tuile d'un dossier. Double clic : l'ouvre ; clic : menu étiquettes +
  /// « Cité par » (voir showObjectInfoMenu).
  Widget _buildFolderTile(BuildContext context, Folder folder) {
    return GridItem(
      image: objectIconOf(folder, size: FramedDesign.gridIconSize),
      name: folder.name,
      onInfo: (iconRect) => showObjectInfoMenu(context, folder, iconRect),
      onContextMenu: (iconRect) => showItemMenu(context, folder, iconRect),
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
  /// clic : l'ouvre ; clic droit : Renommer, couleur de la plume,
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

  /// Tuile d'une template. Simple clic : ouvre l'éditeur (pas d'étiquettes
  /// ni de « Cité par » pour les templates).
  Widget _buildTemplateTile(BuildContext context, SheetTemplate template) {
    return GridItem(
      image: objectIconOf(template, size: FramedDesign.gridIconSize),
      name: template.name,
      // Taille des pages, en petit sous le nom
      subtitle: '${template.canvasWidth} × ${template.canvasHeight} px',
      onContextMenu: (iconRect) => showItemMenu(context, template, iconRect),
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => ModifyTemplateScreen(template: template)),
      ).then((_) {
        if (context.mounted) {
          context.read<PageProvider>().loadPagesFromTemplate(template.id);
        }
      }),
    );
  }


  /// Tuile d'une template de RUBRIQUE (timbre et son icône, pas de
  /// sous-titre). Simple clic : ouvre son éditeur.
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
  /// l'écran, fond add_menu_home.png) importer, nouveau dossier,
  /// dictionnaire, calendrier, template de fiche ou de rubrique.
  Future<void> _showCreateMenu(BuildContext context) async {
    final String? choice = await showAddDialog<String>(
      context,
      // L'image du thème sert de fenêtre (cadre doré déjà dessiné)
      background: 'add_menu_home.png',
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
      builder: (dialogContext) {
        void submit() {
          if (controller.text.isEmpty) return;
          Navigator.pop(dialogContext); // ferme la popup du nom
          showDialog<bool>(
            context: navigator.context, // toujours valide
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
            ScaffoldMessenger.of(dialogContext).showSnackBar(
              SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
            );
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
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(e.toString())),
            );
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
    super.dispose();
  }
}
