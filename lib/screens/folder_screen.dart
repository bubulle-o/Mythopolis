import 'package:image_picker/image_picker.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/providers/map_provider.dart';
import 'package:mythopolis/providers/note_provider.dart';
import 'package:mythopolis/screens/map_screen.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/screens/widgets/object_actions.dart';
import 'package:mythopolis/screens/widgets/object_info_menu.dart';
import 'package:mythopolis/screens/widgets/object_selection.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/screens/widgets/settings_button.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:mythopolis/utils/go_back.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/folder_service.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:mythopolis/screens/widgets/framed_page.dart';
import 'package:mythopolis/screens/widgets/tab_icon.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/providers/sheet_provider.dart';
import 'package:mythopolis/screens/note_edit_screen.dart';
import 'package:mythopolis/screens/sheet_screen.dart';
import 'package:mythopolis/screens/widgets/create_sheet_dialog.dart';
import 'package:mythopolis/services/sheet_service.dart';
import 'package:mythopolis/screens/note_read_screen.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:provider/provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/providers/folder_provider.dart';
import 'package:mythopolis/providers/sheet_template_provider.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/providers/rubric_provider.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/screens/rubric_screen.dart';
import 'package:mythopolis/screens/widgets/create_rubric_dialog.dart';
import 'package:mythopolis/services/rubric_service.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/providers/scene_provider.dart';
import 'package:mythopolis/screens/scene_screen.dart';
import 'package:mythopolis/screens/widgets/create_scene_dialog.dart';
import 'package:mythopolis/screens/widgets/search_results_grid.dart';
import 'package:mythopolis/services/text_search_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/route_observer.dart';


//////////////////////////////////////////////////////
//                   WIDGET PRINCIPAL               //
//////////////////////////////////////////////////////

/// Le contenu d'un dossier.
///
/// Sert aussi au faux dossier « Favoris » de l'accueil ([FolderScreen.favorites]) :
/// mêmes onglets, même recherche, mêmes menus. Seules différences : pas de
/// bouton + (on y ajoute un objet par son étoile), et le contenu est relu en
/// entier après chaque action (voir _reloadFavorites).
class FolderScreen extends StatefulWidget {
  final Folder folder;

  const FolderScreen({super.key, required this.folder});

  FolderScreen.favorites({super.key})
      : folder = Folder(FavoriteService.folderId, 'Favoris', null, null);

  @override
  State<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends State<FolderScreen>
    with SingleTickerProviderStateMixin, RouteAware {

  late TabController _tabController;

  /// Les objets sélectionnés par Ctrl + clic (voir ObjectSelection).
  late final ObjectSelection _selection = ObjectSelection(onActionDone: _reloadFavorites);

  /// Cet écran montre-t-il les favoris ?
  bool get _isFavorites => widget.folder.id == FavoriteService.folderId;

  /// Favoris seulement : relit tout. Après une action, l'appli relit le VRAI
  /// dossier de l'objet ; pour un dossier normal, cela suffit.
  void _reloadFavorites() {
    // (mounted : l'écran a pu être fermé pendant l'action)
    if (mounted && _isFavorites) _reloadContent();
  }

  /// Menu du clic droit de [item].
  void _showMenu(Object item, Rect iconRect) =>
      showItemMenu(context, item, iconRect, onChanged: _reloadFavorites);

  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // (Les rubans suivent eux-mêmes les changements d'onglet : FramedPage)
    _tabController = TabController(length: _tabs.length, vsync: this);
    _openFolders.add(this);
    _loadPath();
    // Charge le contenu du dossier courant : sous-dossiers, notes, fiches,
    // rubriques, cartes, scènes.
    // (Microtask : pas de notifyListeners pendant le build. `mounted` :
    // l'écran a pu être fermé entre-temps.)
    Future.microtask(() {
      if (!mounted) return;
      context.read<FolderProvider>().loadFolders(widget.folder.id);
      context.read<NoteProvider>().loadNotes(widget.folder.id);
      context.read<SheetProvider>().loadSheets(widget.folder.id);
      context.read<RubricProvider>().loadRubrics(widget.folder.id);
      context.read<MapProvider>().loadMaps(widget.folder.id);
      context.read<SceneProvider>().loadScenes(widget.folder.id);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    subscribeToRouteObserver(this, context); // pour didPopNext
  }

  /// Retour d'une note, d'une fiche… : pendant une recherche, on relit les
  /// textes et les étiquettes, qui ont pu changer. La sélection est annulée :
  /// ses objets ont pu être supprimés.
  @override
  void didPopNext() {
    _selection.clear();
    if (_isFavorites) {
      _reloadContent(); // relit aussi les textes et les étiquettes
    } else if (_query.trim().isNotEmpty) {
      _loadSearchData();
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _openFolders.remove(this);
    _tabController.dispose();
    _selection.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // Tri choisi dans les paramètres (le même pour tous les dossiers)
    final SortMode sortMode = context.watch<SettingsProvider>().sortMode;
    // Tutoriel masqué (Paramètres) : ses objets ne sont pas dans les favoris
    _hideTutorial = _isFavorites && !context.watch<SettingsProvider>().showTutorial;

    // Contenu du dossier, chaque liste filtrée par la recherche (si elle
    // est ouverte : par nom, étiquette OU texte) puis triée
    _excerpts = TextSearchService.find(_texts, _query);
    final List<Folder> folders = sortItems(
      context.watch<FolderProvider>().getFolders(widget.folder.id)
          .where((f) => _matches(f.id, f.name)).toList(),
      sortMode,
    );
    final List<Note> notes = sortItems(
      context.watch<NoteProvider>().getNotes(widget.folder.id)
          .where((n) => _matches(n.id, n.name)).toList(),
      sortMode,
    );
    final List<Sheet> sheets = sortItems(
      context.watch<SheetProvider>().getSheets(widget.folder.id)
          .where((s) => _matches(s.id, s.name)).toList(),
      sortMode,
    );
    final List<Rubric> rubrics = sortItems(
      context.watch<RubricProvider>().getRubrics(widget.folder.id)
          .where((r) => _matches(r.id, r.name)).toList(),
      sortMode,
    );
    final List<MapModel> maps = sortItems(
      context.watch<MapProvider>().getMaps(widget.folder.id)
          .where((m) => _matches(m.id, m.name)).toList(),
      sortMode,
    );

    final List<Scene> scenes = sortItems(
      context.watch<SceneProvider>().getScenes(widget.folder.id)
          .where((s) => _matches(s.id, s.name)).toList(),
      sortMode,
    );

    // Onglet « Tout » : tout ensemble, trié (par catégorie : groupes)
    final List<Object> allItems = sortItems<Object>(
      [...folders, ...notes, ...sheets, ...rubrics, ...maps, ...scenes],
      sortMode,
    );

    // Design commun avec l'accueil (voir FramedPage)
    return FramedPage(
      title: widget.folder.name,
      path: [
        (label: 'Accueil', icon: Icons.home, onTap: () => goBackTo(Navigator.of(context))),
        for (final Folder parent in _parents)
          (label: parent.name, icon: null, onTap: () => _goToParent(parent)),
      ],
      tabs: _tabs,
      tabController: _tabController,
      tabViews: _buildTabViews(
          context, sortMode, allItems, folders, notes, sheets, rubrics, maps, scenes),
      onBack: () => Navigator.maybePop(context),
      // (Dossier du tutoriel : on n'y ajoute rien)
      onAdd: _isFavorites || isTutorialId(widget.folder.id) ? null : _showAddMenu,
      // Recherche sur place : chaque onglet ne montre que ce qui correspond
      onSearchChanged: _onSearchChanged,
      searchHint: _isFavorites ? 'Rechercher dans les favoris' : 'Rechercher dans ce dossier',
      selection: _selection,
    );
  }


  //////////////////////////////////////////////////////
  //            CHEMIN (« (maison) › Monde »)         //
  //////////////////////////////////////////////////////

  /// Les dossiers qui contiennent celui-ci, du plus haut au plus proche
  /// (vide s'il est rangé à l'accueil).
  List<Folder> _parents = const [];

  /// Les pages de dossier ouvertes, les unes par-dessus les autres (la
  /// dernière est au-dessus). Commun à toutes (static).
  static final List<_FolderScreenState> _openFolders = [];

  /// (Re)lit les dossiers parents, en remontant jusqu'à l'accueil.
  Future<void> _loadPath() async {
    final Map<String, Folder> byId = {
      for (final Folder folder in await FolderService().getAllFolders()) folder.id: folder,
    };
    final List<Folder> parents = [];
    // (Relu en base : le dossier a pu être déplacé depuis son ouverture)
    Folder? parent = byId[byId[widget.folder.id]?.parentFolder];
    while (parent != null) {
      parents.insert(0, parent);
      parent = byId[parent.parentFolder];
    }
    if (mounted) setState(() => _parents = parents);
  }

  /// Clic sur [parent] dans le chemin :
  /// - on est passé par lui pour venir ici → on revient sur sa page ;
  /// - sinon (dossier ouvert par la recherche ou un lien) → on l'ouvre
  ///   par-dessus, et Retour ramène ici.
  Future<void> _goToParent(Folder parent) async {
    final _FolderScreenState? opened =
        _openFolders.where((screen) => screen.widget.folder.id == parent.id).lastOrNull;
    final Route<dynamic>? page = opened == null ? null : ModalRoute.of(opened.context);
    // (isActive : pas une page en train de se fermer)
    if (page != null && page.isActive) return goBackTo(Navigator.of(context), target: page);
    await openObject(context, parent.id); // attend le retour
    if (!mounted) return;
    _reloadContent();
    _loadPath();
  }


  //////////////////////////////////////////////////////
  //                   RECHERCHE                      //
  //////////////////////////////////////////////////////

  /// Texte de la recherche en cours ('' = pas de recherche).
  String _query = '';

  /// Étiquettes de chaque objet (ID → ses étiquettes), lues au début
  /// d'une recherche (voir TagService.tagsByObject).
  Map<String, List<Tag>> _tagsByObject = const {};

  /// L'intérieur de tous les textes, lu en même temps que les étiquettes.
  List<SearchableText> _texts = const [];

  /// Les objets dont un TEXTE contient la recherche : ID → l'extrait
  /// (recalculé à chaque build, voir TextSearchService).
  Map<String, SearchExcerpt> _excerpts = const {};

  /// Nouvelle frappe dans la barre de recherche. Au début d'une
  /// recherche, on (re)lit les étiquettes et les textes.
  Future<void> _onSearchChanged(String query) async {
    final bool starting = _query.trim().isEmpty && query.trim().isNotEmpty;
    setState(() => _query = query);
    if (starting) await _loadSearchData();
  }

  /// (Re)lit les étiquettes et les textes de tous les objets.
  Future<void> _loadSearchData() async {
    final Map<String, List<Tag>> tags = await TagService().tagsByObject();
    final List<SearchableText> texts = await TextSearchService().loadTexts();
    if (!mounted) return;
    setState(() {
      _tagsByObject = tags;
      _texts = texts;
    });
  }

  /// Vrai si l'objet [id] nommé [name] correspond à la recherche : par
  /// son nom, par une de ses étiquettes, OU par un de ses textes.
  bool _matches(String id, String name) {
    if (_hideTutorial && isTutorialId(id)) return false;
    return matchesSearch(name, _query) ||
        matchingTags(_tagsByObject[id], _query).isNotEmpty ||
        _excerpts.containsKey(id);
  }

  /// Faut-il cacher les objets du tutoriel ? (Recalculé à chaque build.)
  bool _hideTutorial = false;

  /// L'extrait à montrer sous [item] : seulement s'il n'est trouvé QUE par
  /// un de ses textes (sinon, le nom ou l'étiquette suffit).
  SearchExcerpt? _excerptOf(Object item) =>
      matchesSearch(nameOf(item), _query) || _foundTagsOf(idOf(item)).isNotEmpty
          ? null
          : _excerpts[idOf(item)];

  /// Les étiquettes de l'objet [id] trouvées par la recherche, affichées
  /// en pastilles sous son nom.
  List<Tag> _foundTagsOf(String id) => matchingTags(_tagsByObject[id], _query);

  /// Après un changement fait depuis le menu du clic gauche (étiquettes,
  /// objet ouvert depuis « Cité par ») : tout le contenu est relu.
  void _reloadContent() {
    if (!mounted) return;
    context.read<FolderProvider>().loadFolders(widget.folder.id);
    context.read<NoteProvider>().loadNotes(widget.folder.id);
    context.read<SheetProvider>().loadSheets(widget.folder.id);
    context.read<RubricProvider>().loadRubrics(widget.folder.id);
    context.read<MapProvider>().loadMaps(widget.folder.id);
    context.read<SceneProvider>().loadScenes(widget.folder.id);
    // (Hors recherche : inutile, ils seront relus au début de la prochaine)
    if (_query.trim().isNotEmpty) _loadSearchData();
  }

  /// Menu du clic gauche de [item] (étiquettes + « Cité par »). Répond
  /// true si l'objet doit être ouvert (clic sur son icône éclairée).
  Future<bool> _showInfo(Object item, Rect iconRect) =>
      showObjectInfoMenu(context, item, iconRect, onChanged: _reloadContent);

  /// Les 5 onglets du dossier, de haut en bas (même ordre que la
  /// recherche). « Rubriques & Fiches » et « Cartes & Scènes » sont écrits
  /// sur 2 lignes (\n) : leurs rubans sont plus hauts que les autres.
  static const List<RibbonTab> _tabs = [
    (icon: TabIcon.image('tout_onglet.png'), label: 'Tout'),
    (icon: TabIcon.folder(), label: 'Dossiers'),
    (icon: TabIcon.image('onglet_note.png', scale: 0.75), label: 'Notes'),
    (icon: TabIcon.image('onglet_sheet.png'), label: 'Rubriques\n& Fiches'),
    (icon: TabIcon.image('onglet_map.png', scale: 1.3), label: 'Cartes\n& Scènes'),
  ];

  /// Le contenu de chaque onglet (une grille par onglet).
  List<Widget> _buildTabViews(
    BuildContext context,
    SortMode sortMode,
    List<Object> allItems,
    List<Folder> folders,
    List<Note> notes,
    List<Sheet> sheets,
    List<Rubric> rubrics,
    List<MapModel> maps,
    List<Scene> scenes,
  ) {
    // Recherche en cours : dans chaque onglet, ce qui est trouvé par le nom,
    // puis par étiquette, puis dans les textes
    if (_query.trim().isNotEmpty) {
      return [
        _buildResults(allItems),
        _buildResults(folders),
        _buildResults(notes),
        _buildResults(sortItems<Object>([...rubrics, ...sheets], sortMode)),
        _buildResults(sortItems<Object>([...maps, ...scenes], sortMode)),
      ];
    }

    const double cellHeight = FramedDesign.gridCellHeight;
    return [
      // ── Onglet "Tout" : dossiers, notes, fiches, cartes ───
      ItemGrid(
        itemCount: allItems.length,
        cellHeight: cellHeight,
        itemBuilder: (context, index) => _buildTile(allItems[index]),
      ),

      // ── Onglet "Dossiers" ──────────────────────────
      ItemGrid(
        itemCount: folders.length,
        cellHeight: cellHeight,
        itemBuilder: (context, index) => _buildFolderTile(context, folders[index]),
      ),

      // ── Onglet "Notes" ─────────────────────────────
      ItemGrid(
        itemCount: notes.length,
        cellHeight: cellHeight,
        itemBuilder: (context, index) => _buildNoteTile(context, notes[index]),
      ),

      // ── Onglet "Rubriques & Fiches" ────────────────
      _buildSheetsTab(sortMode, sheets, rubrics, cellHeight),

      // ── Onglet "Cartes & Scènes" ───────────────────
      _buildMapsTab(sortMode, maps, scenes, cellHeight),
    ];
  }

  /// Les résultats de la recherche dans un onglet (voir SearchResultsGrid).
  Widget _buildResults(List<Object> items) {
    return SearchResultsGrid(
      results: items,
      query: _query,
      tags: _tagsByObject,
      // Un peu plus hautes : les étiquettes trouvées s'écrivent sous le nom
      cellHeight: FramedDesign.gridCellHeight + 16,
      tileBuilder: _buildTile,
    );
  }

  /// La tuile d'un objet, selon son type.
  Widget _buildTile(Object item) => switch (item) {
        final Folder f => _buildFolderTile(context, f),
        final Note n => _buildNoteTile(context, n),
        final Sheet s => _buildSheetTile(context, s),
        final Rubric r => _buildRubricTile(context, r),
        final MapModel m => _buildMapTile(context, m),
        final Scene s => _buildSceneTile(context, s),
        _ => const SizedBox.shrink(), // widget vide invisible
      };

  /// L'onglet « Cartes & Scènes » : même principe que « Rubriques &
  /// Fiches » (voir _buildSheetsTab), les cartes puis les scènes.
  Widget _buildMapsTab(
    SortMode sortMode,
    List<MapModel> maps,
    List<Scene> scenes,
    double cellHeight,
  ) {
    if (sortMode == SortMode.category) {
      return SectionedItemGrid(sections: [
        if (maps.isNotEmpty)
          (
            title: 'Cartes',
            itemCount: maps.length,
            cellHeight: cellHeight,
            itemBuilder: (context, index) => _buildMapTile(context, maps[index]),
          ),
        if (scenes.isNotEmpty)
          (
            title: 'Scènes',
            itemCount: scenes.length,
            cellHeight: cellHeight,
            itemBuilder: (context, index) => _buildSceneTile(context, scenes[index]),
          ),
      ]);
    }

    final List<Object> items = sortItems<Object>([...maps, ...scenes], sortMode);
    return ItemGrid(
      itemCount: items.length,
      cellHeight: cellHeight,
      itemBuilder: (context, index) {
        final Object item = items[index];
        return item is MapModel
            ? _buildMapTile(context, item)
            : _buildSceneTile(context, item as Scene);
      },
    );
  }

  /// L'onglet « Rubriques & Fiches », selon le tri choisi :
  /// - par catégorie : les rubriques, puis les fiches, chaque groupe sous
  ///   son titre (un groupe vide n'a pas de titre) ;
  /// - sinon (alphabétique, dernière modification) : tout mélangé dans une
  ///   seule grille, sans titre.
  Widget _buildSheetsTab(
    SortMode sortMode,
    List<Sheet> sheets,
    List<Rubric> rubrics,
    double cellHeight,
  ) {
    if (sortMode == SortMode.category) {
      return SectionedItemGrid(sections: [
        if (rubrics.isNotEmpty)
          (
            title: 'Rubriques',
            itemCount: rubrics.length,
            cellHeight: cellHeight,
            itemBuilder: (context, index) => _buildRubricTile(context, rubrics[index]),
          ),
        if (sheets.isNotEmpty)
          (
            title: 'Fiches',
            itemCount: sheets.length,
            cellHeight: cellHeight,
            itemBuilder: (context, index) => _buildSheetTile(context, sheets[index]),
          ),
      ]);
    }

    final List<Object> items = sortItems<Object>([...sheets, ...rubrics], sortMode);
    return ItemGrid(
      itemCount: items.length,
      cellHeight: cellHeight,
      itemBuilder: (context, index) {
        final Object item = items[index];
        return item is Sheet
            ? _buildSheetTile(context, item)
            : _buildRubricTile(context, item as Rubric);
      },
    );
  }

  /// « Importer » : un fichier .mytho dans ce dossier, puis les listes
  /// sont rechargées (voir importFromFile). Une template importée va dans
  /// la liste des templates de l'accueil.
  Future<void> _importHere() async {
    final bool imported = await importFromFile(context, widget.folder.id);
    if (!imported || !mounted) return;
    context.read<FolderProvider>().loadFolders(widget.folder.id);
    context.read<NoteProvider>().loadNotes(widget.folder.id);
    context.read<SheetProvider>().loadSheets(widget.folder.id);
    context.read<RubricProvider>().loadRubrics(widget.folder.id);
    context.read<MapProvider>().loadMaps(widget.folder.id);
    context.read<SceneProvider>().loadScenes(widget.folder.id);
    context.read<SheetTemplateProvider>().loadTemplates();
    context.read<RubricTemplateProvider>().loadTemplates();
  }

  /// Bouton + : fenêtre (au milieu de l'écran) importer, nouveau
  /// dossier, note, fiche, rubrique, carte ou scène.
  Future<void> _showAddMenu(BuildContext anchor) async {
    final String? choice = await showAddDialog<String>(context, rowLengths: [3, 4], [
      // 1re ligne : Importer, Dossier, Note ; 2e ligne : Fiche, Rubrique,
      // Carte, Scène
      (
        value: 'import',
        icon: const Icon(Icons.file_download, color: Colors.white, size: addIconSize),
        label: 'Importer',
      ),
      // Icônes par défaut, comme dans la grille (voir whiteObjectIcon)
      (
        value: 'folder',
        icon: whiteObjectIcon(ObjectKind.folder, size: addIconSize),
        label: 'Dossier',
      ),
      (
        value: 'note',
        icon: whiteObjectIcon(ObjectKind.note, size: addIconSize),
        label: 'Note',
      ),
      (
        value: 'sheet',
        icon: whiteObjectIcon(ObjectKind.sheet, size: addIconSize),
        label: 'Fiche',
      ),
      (
        value: 'rubric',
        icon: whiteObjectIcon(ObjectKind.rubric, size: addIconSize),
        label: 'Rubrique',
      ),
      (
        value: 'map',
        icon: whiteObjectIcon(ObjectKind.map, size: addIconSize),
        label: 'Carte',
      ),
      (
        value: 'scene',
        icon: whiteObjectIcon(ObjectKind.scene, size: addIconSize),
        label: 'Scène',
      ),
    ]);
    if (!mounted) return;
    switch (choice) {
      case 'import': _importHere();
      case 'folder': _showCreateFolderDialog(context);      case 'note': _showCreateNoteDialog(context);
      case 'sheet': _createSheet(context);
      case 'rubric': _createRubric(context);
      case 'map': _showCreateMapDialog(context);
      case 'scene': _createScene(context);
    }
  }


  //////////////////////////////////////////////////////
  //               TUILES DE LA GRILLE                //
  //////////////////////////////////////////////////////

  // Pour toutes les tuiles :
  // - double clic : ouvre l'objet ;
  // - clic gauche : menu étiquettes + « Cité par » (voir _showInfo) ;
  // - clic droit : menu commun (voir showItemMenu, dans
  //   object_actions.dart) à côté de l'icône ;
  // - Ctrl + clic : sélectionne (voir ObjectSelection) ;
  // - pendant une recherche : étiquettes ou extrait trouvés sous le nom
  //   (pas d'extrait pour un dossier : il n'a pas de texte à lui).

  /// Tuile d'un dossier. Double clic : l'ouvre.
  Widget _buildFolderTile(BuildContext context, Folder folder) {
    return GridItem(
      image: objectIconOf(folder, size: FramedDesign.gridIconSize),
      name: folder.name,
      tags: _foundTagsOf(folder.id),
      onInfo: (iconRect) => _showInfo(folder, iconRect),
      onContextMenu: (iconRect) => _showMenu(folder, iconRect),
      selection: _selection,
      item: folder,
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => FolderScreen(folder: folder)),
      ).then((_) {
        // Au retour : la liste a pu changer
        if (context.mounted) context.read<FolderProvider>().loadFolders(widget.folder.id);
      }),
    );
  }

  /// Tuile d'une note. Double clic : l'ouvre en lecture.
  Widget _buildNoteTile(BuildContext context, Note note) {
    return GridItem(
      image: objectIconOf(note, size: FramedDesign.gridIconSize),
      name: note.name,
      tags: _foundTagsOf(note.id),
      excerpt: _excerptOf(note),
      onInfo: (iconRect) => _showInfo(note, iconRect),
      onContextMenu: (iconRect) => _showMenu(note, iconRect),
      selection: _selection,
      item: note,
      onOpen: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => NoteReadScreen(note: note)),
      ).then((_) {
        // Au retour : la note a pu être renommée, modifiée…
        if (context.mounted) context.read<NoteProvider>().loadNotes(widget.folder.id);
      }),
    );
  }

  /// Tuile d'une fiche. Double clic : l'ouvre en lecture.
  Widget _buildSheetTile(BuildContext context, Sheet sheet) {
    return GridItem(
      image: objectIconOf(sheet, size: FramedDesign.gridIconSize),
      name: sheet.name,
      tags: _foundTagsOf(sheet.id),
      excerpt: _excerptOf(sheet),
      onInfo: (iconRect) => _showInfo(sheet, iconRect),
      onContextMenu: (iconRect) => _showMenu(sheet, iconRect),
      selection: _selection,
      item: sheet,
      onOpen: () => _openSheet(context, sheet),
    );
  }

  /// Tuile d'une rubrique (rouleau, ruban, sceau). Double clic : l'ouvre
  /// en lecture.
  Widget _buildRubricTile(BuildContext context, Rubric rubric) {
    return GridItem(
      image: objectIconOf(rubric, size: FramedDesign.gridIconSize),
      name: rubric.name,
      tags: _foundTagsOf(rubric.id),
      excerpt: _excerptOf(rubric),
      onInfo: (iconRect) => _showInfo(rubric, iconRect),
      onContextMenu: (iconRect) => _showMenu(rubric, iconRect),
      selection: _selection,
      item: rubric,
      onOpen: () => _openRubric(context, rubric),
    );
  }

  /// Tuile d'une carte. Double clic : l'ouvre en lecture.
  Widget _buildMapTile(BuildContext context, MapModel map) {
    return GridItem(
      image: objectIconOf(map, size: FramedDesign.gridIconSize),
      name: map.name,
      tags: _foundTagsOf(map.id),
      excerpt: _excerptOf(map),
      onInfo: (iconRect) => _showInfo(map, iconRect),
      onContextMenu: (iconRect) => _showMenu(map, iconRect),
      selection: _selection,
      item: map,
      onOpen: () => _openMap(context, map),
    );
  }

  /// Tuile d'une scène. Double clic : l'ouvre.
  Widget _buildSceneTile(BuildContext context, Scene scene) {
    return GridItem(
      image: objectIconOf(scene, size: FramedDesign.gridIconSize),
      name: scene.name,
      tags: _foundTagsOf(scene.id),
      excerpt: _excerptOf(scene),
      onInfo: (iconRect) => _showInfo(scene, iconRect),
      onContextMenu: (iconRect) => _showMenu(scene, iconRect),
      selection: _selection,
      item: scene,
      onOpen: () => _openScene(context, scene),
    );
  }


  //////////////////////////////////////////////////////
  //                   OUVERTURE                      //
  //////////////////////////////////////////////////////

  /// Ouvre une fiche ([editMode] : directement en édition), puis recharge
  /// la liste au retour (la fiche a pu être modifiée).
  Future<void> _openSheet(BuildContext context, Sheet sheet, {bool editMode = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SheetScreen(sheet: sheet, startInEditMode: editMode),
      ),
    );
    if (context.mounted) context.read<SheetProvider>().loadSheets(widget.folder.id);
  }

  /// Ouvre une rubrique ([editMode] : directement en édition), puis
  /// recharge la liste au retour.
  Future<void> _openRubric(BuildContext context, Rubric rubric, {bool editMode = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RubricScreen(rubric: rubric, startInEditMode: editMode),
      ),
    );
    if (context.mounted) context.read<RubricProvider>().loadRubrics(widget.folder.id);
  }

  /// Ouvre une carte ([editMode] : directement en édition), puis recharge
  /// la liste au retour.
  Future<void> _openMap(BuildContext context, MapModel map, {bool editMode = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MapScreen(map: map, startInEditMode: editMode),
      ),
    );
    if (context.mounted) context.read<MapProvider>().loadMaps(widget.folder.id);
  }

  /// Ouvre une scène ([editMode] : directement en édition), puis recharge
  /// la liste au retour.
  Future<void> _openScene(BuildContext context, Scene scene, {bool editMode = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SceneScreen(scene: scene, startInEditMode: editMode),
      ),
    );
    if (context.mounted) context.read<SceneProvider>().loadScenes(widget.folder.id);
  }

  /// Note tout juste créée : ouverte directement en édition ; en quittant
  /// l'éditeur, retour direct au dossier (liste rechargée).
  Future<void> _openNewNote(Note note) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => NoteEditScreen(note: note),
      ),
    );
    if (mounted) context.read<NoteProvider>().loadNotes(widget.folder.id);
  }


  //////////////////////////////////////////////////////
  //                    CRÉATION                      //
  //////////////////////////////////////////////////////

  // Fenêtres à un seul champ : la touche Entrée fait la même chose que le
  // bouton de validation (submit), si le champ est rempli.

  /// « Nouvelle fiche » : fenêtre de création, puis ouverture en édition.
  Future<void> _createSheet(BuildContext context) async {
    final String? id = await CreateSheetDialog.show(context, widget.folder.id);
    if (id == null || !context.mounted) return; // annulé
    final Sheet sheet = await SheetService().loadSheet(id);
    if (context.mounted) await _openSheet(context, sheet, editMode: true);
  }

  /// « Nouvelle rubrique » : fenêtre de création (nom + template), puis
  /// ouverture en édition.
  Future<void> _createRubric(BuildContext context) async {
    final String? id = await CreateRubricDialog.show(context, widget.folder.id);
    if (id == null || !context.mounted) return; // annulé
    final Rubric rubric = await RubricService().loadRubric(id);
    if (context.mounted) await _openRubric(context, rubric, editMode: true);
  }

  /// « Nouvelle scène » : fenêtre de création (nom + frises), puis
  /// ouverture en édition.
  Future<void> _createScene(BuildContext context) async {
    final Scene? scene = await CreateSceneDialog.show(context, widget.folder.id);
    if (scene == null || !context.mounted) return; // annulé
    await _openScene(context, scene, editMode: true);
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
              widget.folder.id,
              null,
            );
            if (!context.mounted) return;
            Navigator.pop(context);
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

  void _showCreateNoteDialog(BuildContext context) {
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
            final Note note = await context.read<NoteProvider>().createNote(
              controller.text,
              widget.folder.id,
              null,
            );
            if (!context.mounted) return;
            Navigator.pop(context); // ferme la fenêtre de création
            _openNewNote(note);
          } catch (e) {
            if (!context.mounted) return;
            showErrorMessage(context, e);
          }
        }

        return FramedDialog(
          title: Text('Nouvelle note'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(hintText: 'Nom de la note'),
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

  /// « Nouvelle carte » : nom, puis choix de l'image (la fenêtre reste
  /// ouverte pendant l'import, avec une roue de chargement). La carte
  /// s'ouvre ensuite directement en édition.
  void _showCreateMapDialog(BuildContext context) {
    final TextEditingController controller = TextEditingController();
    bool busy = false; // import de l'image en cours
    // Anti double-clic : évite d'ouvrir deux fois le choix d'image
    final ClickCooldown cooldown = ClickCooldown();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) {
          Future<void> submit() async {
            if (controller.text.trim().isEmpty || busy) return;
            final XFile? image =
                await ImagePicker().pickImage(source: ImageSource.gallery);
            if (image == null || !dialogContext.mounted) return; // pas d'image
            setState(() => busy = true);
            try {
              final MapModel map = await context
                  .read<MapProvider>()
                  .createMap(controller.text, widget.folder.id, image.path);
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              if (context.mounted) _openMap(context, map, editMode: true);
            } catch (e) {
              if (!dialogContext.mounted) return;
              setState(() => busy = false);
              showErrorMessage(dialogContext, e);
            }
          }

          return FramedDialog(
            title: const Text('Nouvelle carte'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  enabled: !busy,
                  decoration: const InputDecoration(hintText: 'Nom de la carte'),
                  onSubmitted: (_) => cooldown.run(submit), // touche Entrée
                ),
                if (busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text("Préparation de l'image…"),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(dialogContext),
                child: const Text('Annuler'),
              ),
              // Grisé pendant l'import OU pendant le blocage anti double-clic
              ListenableBuilder(
                listenable: cooldown,
                builder: (context, _) => TextButton(
                  onPressed: busy || cooldown.isBlocked
                      ? null
                      : () => cooldown.run(submit),
                  child: const Text("Choisir l'image"),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
