import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/button_cluster.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/settings_button.dart';
import 'package:mythopolis/screens/widgets/tab_icon.dart';
import 'package:mythopolis/screens/widgets/tag_pill.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//               MESURES DU DESIGN                  //
//////////////////////////////////////////////////////

/// Mesures communes à l'accueil et aux dossiers (relevées sur leurs
/// anciennes images de fond, 3840 × 2160 px) et sur les rubans
/// (dossier onglet/, 1201 × 233 px).
/// Celles de la page sont en pixels « 3840 » : à l'écran, on multiplie
/// par (largeur de la fenêtre / 3840). Celles des rubans et de la
/// grille sont en pixels ÉCRAN (taille fixe).
/// Couleurs (fond, titre, trait) : voir AppColors, selon le thème.
class FramedDesign {
  FramedDesign._();

  // ── Page ──
  static const double width = 3840;
  /// Zone du titre : de x = 791 à x = 3049 au plus ; le trait jaune qui
  /// le souligne est à y = 262.
  static const double lineLeft = 791;
  static const double lineRight = 3049;
  static const double lineTop = 262;
  /// Épaisseur du trait sous le titre.
  static const double lineThickness = 11;
  /// Le trait dépasse du titre de chaque côté de cette longueur.
  static const double lineOverhang = 200;
  /// Début du contenu, sous le titre.
  static const double contentTop = 440;

  // ── Rubans ──
  // Un ruban = 3 choses superposées (images de lib/graphism/onglet/) :
  //   1. onglet.png : le ruban, blanc, colorié par le code ;
  //   2. onglet_bordure.png : les coutures, blanches, coloriées aussi ;
  //   3. l'icône (voir TabIcon).
  // Les images 1 et 2 font 1201 × 233 px, recadrées au MÊME endroit :
  // elles se superposent exactement. L'icône va de x = 828 à x = 1050
  // et de y = 36 à y = 198 (là où elle était dans les dessins d'origine) ;
  // on compte à partir de 820 pour garder une petite marge. À droite,
  // les pointes.
  static const String tabImage = 'lib/graphism/onglet/onglet.png';
  static const String tabBorderImage = 'lib/graphism/onglet/onglet_bordure.png';
  static const double _tabImageWidth = 1201;
  static const double _tabImageHeight = 233;
  static const double _tabDrawingLeft = 820;
  /// Hauteur d'un ruban à l'écran.
  static const double tabHeight = 44;
  /// Hauteur d'un ruban dont le nom est sur 2 lignes : l'image est étirée
  /// en hauteur (même largeur), l'icône garde sa taille.
  static const double tabTallHeight = 60;
  /// Largeur d'un ruban à l'écran (proportions de l'image gardées).
  static const double tabWidth = _tabImageWidth * tabHeight / _tabImageHeight;
  /// Bord gauche du dessin, mesuré depuis le bord gauche du ruban.
  static const double tabDrawingLeft = _tabDrawingLeft * tabHeight / _tabImageHeight;
  /// Place de l'icône dans le ruban, à l'écran.
  static const Rect tabIconRect = Rect.fromLTRB(
    828 * tabHeight / _tabImageHeight,
    36 * tabHeight / _tabImageHeight,
    1050 * tabHeight / _tabImageHeight,
    198 * tabHeight / _tabImageHeight,
  );

  /// Dégradé des rubans, du plus foncé (en haut) au plus clair (en bas).
  static const List<Color> _tabColors = [
    Color(0xFFA330A4),
    Color(0xFFAD55B4),
    Color(0xFFB77AC4),
    Color(0xFFC19FD5),
    Color(0xFFCBC5E5),
  ];
  /// Coutures du ruban du haut : un cran plus foncé que le dégradé.
  static const Color _tabDarkestBorder = Color(0xFF811683);

  /// Couleur du ruban n° [index] sur [count] : le premier est toujours le
  /// plus foncé, le dernier le plus clair, les autres répartis entre les
  /// deux (5 onglets : les 5 couleurs ; 3 onglets : la 1re, la 3e, la 5e).
  static Color tabColor(int index, int count) {
    if (count <= 1) return _tabColors.first;
    return _tabColors[(index * (_tabColors.length - 1) / (count - 1)).round()];
  }

  /// Couleur des coutures : celle du ruban juste au-dessus (l'onglet plus
  /// foncé suivant) ; pour le premier, [_tabDarkestBorder].
  static Color tabBorderColor(int index, int count) =>
      index == 0 ? _tabDarkestBorder : tabColor(index - 1, count);
  /// Partie visible quand le ruban est rentré : le dessin et les pointes.
  static const double tabCollapsedVisible = tabWidth - tabDrawingLeft;
  /// Écart entre le nom et le dessin, et marge à gauche du nom.
  static const double tabLabelGap = 6;
  static const double tabLabelMargin = 14;
  /// Le nom de l'onglet (visible quand le ruban est sorti) : violet.
  static const TextStyle tabLabelStyle = TextStyle(
    color: Color(0xFF303474),
    fontSize: 16,
    fontWeight: FontWeight.bold,
  );

  // ── Grille du contenu ──
  /// Taille de l'icône d'un élément (toutes : dossiers, fiches, templates,
  /// notes, cartes).
  static const double gridIconSize = 110;
  /// Largeur maximale d'une case (icône + nom sur 2 lignes).
  static const double gridCellWidth = 160;
  /// Hauteur d'une case : marge + icône + espace + 2 lignes de nom.
  static const double gridCellHeight = 170;

  /// Fond de la zone des icônes (rectangle aux coins arrondis, derrière
  /// la grille de l'accueil et des dossiers).
  /// #1B1D50, opaque à 80 % (0xCC = 204/255).
  static const Color gridAreaColor = Color(0xCC1B1D50);
  /// Arrondi des coins de cette zone.
  static const double gridAreaRadius = 16;
  /// Bordure dorée de cette zone : couleur (le doré des textures) et
  /// épaisseur en pixels.
  static const Color gridAreaBorderColor = Color(0xFFD4AF37);
  static const double gridAreaBorderWidth = 3;
  /// Écart entre le bas de cette zone et le bas de l'écran.
  static const double gridAreaBottom = 40;
}

/// Un onglet en ruban : son icône et son nom (écrit à côté de l'icône
/// quand le ruban sort). Ses couleurs dépendent de sa place dans la liste
/// (voir FramedDesign.tabColor).
/// Un retour à la ligne (\n) dans le nom l'écrit sur 2 lignes : le ruban
/// est alors plus haut (FramedDesign.tabTallHeight).
typedef RibbonTab = ({TabIcon icon, String label});


//////////////////////////////////////////////////////
//                 PAGE « DESIGNÉE »                //
//////////////////////////////////////////////////////

/// Écran au design commun de l'accueil et des dossiers :
/// - fond uni de la couleur des bandes (violet, ou crème en thème clair) ;
/// - [title] en jaune, centré en haut, souligné d'un trait jaune un peu
///   plus large que lui ;
/// - [tabs] : rubans au milieu du bord gauche, liés à [tabController] ;
///   un ruban glisse hors du bord quand il est sélectionné ou survolé ;
/// - [tabViews] : le contenu de chaque onglet, sous la ligne, à droite
///   des rubans ;
/// - en bas à droite, le groupe de boutons ronds (ButtonCluster) :
///   paramètres, + ([onAdd]), recherche, retour ([onBack], null = pas de
///   bouton retour, ex. accueil).
///
/// Recherche : la loupe ouvre une barre juste à côté ; la recliquer la
/// ferme (et efface la recherche). Chaque frappe appelle
/// [onSearchChanged] : c'est l'écran qui filtre son contenu.
class FramedPage extends StatefulWidget {
  final String title;
  final List<RibbonTab> tabs;
  final TabController tabController;
  final List<Widget> tabViews;
  final VoidCallback? onBack;
  final void Function(BuildContext anchor) onAdd;
  final ValueChanged<String> onSearchChanged;
  /// Texte d'aide de la barre de recherche.
  final String searchHint;

  const FramedPage({
    super.key,
    required this.title,
    required this.tabs,
    required this.tabController,
    required this.tabViews,
    required this.onBack,
    required this.onAdd,
    required this.onSearchChanged,
    this.searchHint = 'Rechercher',
  });

  @override
  State<FramedPage> createState() => _FramedPageState();
}

class _FramedPageState extends State<FramedPage> {
  // Onglet survolé par la souris (null = aucun)
  int? _hoveredTab;

  // Recherche : barre ouverte ou non, et son texte
  bool _searchOpen = false;
  final TextEditingController _searchController = TextEditingController();

  /// Loupe : ouvre la barre, ou la ferme et efface la recherche.
  void _toggleSearch() {
    if (_searchOpen) {
      _closeSearch();
    } else {
      setState(() => _searchOpen = true);
    }
  }

  /// Ferme la barre de recherche (si elle est ouverte) et efface la
  /// recherche : tout le contenu réapparaît.
  void _closeSearch() {
    if (!_searchOpen) return;
    setState(() => _searchOpen = false);
    if (_searchController.text.isNotEmpty) {
      _searchController.clear();
      widget.onSearchChanged('');
    }
  }

  @override
  void initState() {
    super.initState();
    // Changement d'onglet : le ruban sélectionné change
    widget.tabController.addListener(_onTabChanged);
  }

  @override
  void didUpdateWidget(covariant FramedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabController != widget.tabController) {
      oldWidget.tabController.removeListener(_onTabChanged);
      widget.tabController.addListener(_onTabChanged);
    }
  }

  @override
  void dispose() {
    widget.tabController.removeListener(_onTabChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = context.watch<SettingsProvider>().appTheme;

    final Color accent = AppColors.accent(theme);

    return Scaffold(
      // Pas de barre en haut ; dessous, la couleur des bandes
      backgroundColor: AppColors.band(theme),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Échelle de la page : 3840 → la largeur de la fenêtre
          final double s = constraints.maxWidth / FramedDesign.width;

          // Écart entre le bord de l'écran et la zone des icônes : à
          // gauche, après le plus long ruban sorti (+ 16 px) ; le même
          // écart est repris à droite
          final double contentSide = widget.tabs
                  .map(_extendedVisible)
                  .fold<double>(0, (a, b) => math.max(a, b)) +
              16;

          return Stack(
            children: [
              // ── Fond : l'image des bandes (folder_background.jpg) à la
              // largeur de la fenêtre, répétée vers le bas si besoin ──
              const Positioned.fill(child: BandBackground(repeat: true)),

              // ── Titre, centré, et le trait jaune qui le souligne ──
              // IntrinsicWidth : la colonne prend la largeur du titre (plus
              // le dépassement), et le trait (étiré) la même largeur. Un
              // titre trop long est coupé (…) à la largeur maximale.
              Positioned(
                left: FramedDesign.lineLeft * s,
                right: constraints.maxWidth - FramedDesign.lineRight * s,
                top: 0,
                height: (FramedDesign.lineTop + FramedDesign.lineThickness) * s,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: FramedDesign.lineOverhang * s,
                          ),
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            // Police des grands titres, sans gras.
                            // Taille ×1,1 par rapport à avant (90 → 99).
                            style: TextStyle(
                              color: accent,
                              fontSize: math.max(20, 99 * s),
                              fontFamily: MenuLook.titleFont,
                            ),
                          ),
                        ),
                        SizedBox(height: 16 * s),
                        // Le trait, aux bouts arrondis
                        Container(
                          height: math.max(2, FramedDesign.lineThickness * s),
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(
                              FramedDesign.lineThickness * s,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ── Contenu : sous la ligne, à droite des rubans ──
              // (même sortis, les rubans ne le cachent pas : on se place
              // après le plus long ruban sorti)
              Positioned(
                top: FramedDesign.contentTop * s,
                left: contentSide,
                // Même écart à droite qu'à gauche : le rectangle est centré
                right: contentSide,
                bottom: FramedDesign.gridAreaBottom,
                // Zone des icônes : rectangle bleu aux coins arrondis.
                // ClipRRect : en défilant, les icônes restent dans le
                // rectangle (coins compris)
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(FramedDesign.gridAreaRadius),
                  child: Container(
                    color: FramedDesign.gridAreaColor,
                    // Bordure dorée DEVANT le contenu (foreground) : les
                    // icônes qui défilent passent dessous, jamais dessus
                    foregroundDecoration: BoxDecoration(
                      border: Border.all(
                        color: FramedDesign.gridAreaBorderColor,
                        width: FramedDesign.gridAreaBorderWidth,
                      ),
                      borderRadius: BorderRadius.circular(FramedDesign.gridAreaRadius),
                    ),
                    padding: const EdgeInsets.all(8 + FramedDesign.gridAreaBorderWidth),
                    child: TabBarView(
                      controller: widget.tabController,
                      children: widget.tabViews,
                    ),
                  ),
                ),
              ),

              // ── Onglets : rubans à gauche, centrés en hauteur ──
              _buildTabRibbons(constraints.maxHeight),

              // ── Barre de recherche, juste à gauche de la loupe ──
              if (_searchOpen) _buildSearchBar(),

              // ── Groupe de boutons ronds, en bas à droite ──
              // (calé dans le coin : voir ButtonCluster.rightOffset)
              Positioned(
                right: ButtonCluster.rightOffset,
                bottom: ButtonCluster.bottomOffset,
                width: ButtonCluster.size,
                height: ButtonCluster.size,
                child: ButtonCluster(
                  theme: theme,
                  // Paramètres et + ferment d'abord la recherche
                  onParameters: (anchor) {
                    _closeSearch();
                    showSettingsMenu(anchor);
                  },
                  onAdd: (anchor) {
                    _closeSearch();
                    widget.onAdd(anchor);
                  },
                  onSearch: _toggleSearch,
                  searchActive: _searchOpen,
                  onBack: widget.onBack,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Barre de recherche : son bord droit touche presque la loupe, et
  /// elle est centrée sur elle en hauteur.
  Widget _buildSearchBar() {
    const double height = 44;
    final Rect search = ButtonCluster.screenRect(ButtonCluster.searchArea);

    return Positioned(
      // Distance au bord droit de l'écran : marge + ce qui, dans le
      // groupe, est à droite du bord gauche de la loupe + petit écart
      right: ButtonCluster.rightOffset + (ButtonCluster.size - search.left) + 8,
      // Distance au bord bas : même calcul, sur le centre de la loupe
      bottom: ButtonCluster.bottomOffset + (ButtonCluster.size - search.center.dy) - height / 2,
      width: 320,
      height: height,
      child: Material(
        color: Colors.white,
        elevation: 4,
        borderRadius: BorderRadius.circular(height / 2),
        child: TextField(
          controller: _searchController,
          autofocus: true,
          onChanged: widget.onSearchChanged,
          style: const TextStyle(color: Colors.black87),
          decoration: InputDecoration(
            hintText: widget.searchHint,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            prefixIcon: const Icon(Icons.search, color: Colors.black54),
          ),
        ),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                ONGLETS EN RUBANS                 //
  //////////////////////////////////////////////////////

  /// Hauteur d'un ruban : plus grande si son nom est sur 2 lignes.
  double _ribbonHeight(RibbonTab tab) => tab.label.contains('\n')
      ? FramedDesign.tabTallHeight
      : FramedDesign.tabHeight;

  /// Les rubans les uns sous les autres, au milieu du bord gauche.
  Widget _buildTabRibbons(double screenHeight) {
    const double gap = 8;
    // Position du haut de chaque ruban : on descend à chaque fois de la
    // hauteur du ruban + l'écart (ils n'ont pas tous la même hauteur)
    final List<double> tops = [];
    double y = 0;
    for (final RibbonTab tab in widget.tabs) {
      tops.add(y);
      y += _ribbonHeight(tab) + gap;
    }
    // Hauteur de l'ensemble : pas d'écart après le dernier ruban
    final double total = y - gap;

    return Positioned(
      left: 0,
      top: (screenHeight - total) / 2,
      width: FramedDesign.tabWidth,
      height: total,
      child: Stack(
        children: [
          for (int i = 0; i < widget.tabs.length; i++)
            _buildTabRibbon(i, top: tops[i]),
        ],
      ),
    );
  }

  /// Largeur visible d'un ruban SORTI : le dessin et les pointes, plus son
  /// nom et une petite marge. Elle dépend donc de la longueur du nom
  /// (« Notes » sort moins que « Templates »), sans dépasser l'image.
  double _extendedVisible(RibbonTab tab) {
    // Mesure la largeur du nom, écrit dans le style des rubans (sur
    // 2 lignes : la largeur de la plus longue)
    final TextPainter painter = TextPainter(
      text: TextSpan(text: tab.label, style: FramedDesign.tabLabelStyle),
      textDirection: TextDirection.ltr,
      maxLines: 2,
    )..layout();
    final double visible = FramedDesign.tabCollapsedVisible +
        FramedDesign.tabLabelGap +
        painter.width +
        FramedDesign.tabLabelMargin;
    painter.dispose();
    return math.min(visible, FramedDesign.tabWidth);
  }

  /// Un ruban. Il fait toujours la même largeur (seul un nom sur 2 lignes
  /// l'étire en hauteur, voir _ribbonHeight) : pour le « rentrer », on le décale vers la gauche, hors
  /// de l'écran, en ne laissant voir que le dessin et les pointes.
  /// Il sort (assez pour montrer son nom) quand il est sélectionné ou
  /// survolé.
  Widget _buildTabRibbon(int index, {required double top}) {
    final RibbonTab tab = widget.tabs[index];
    final int count = widget.tabs.length;
    final bool extended = widget.tabController.index == index || _hoveredTab == index;
    // Partie visible : avec le nom si sorti, sinon juste le dessin
    final double visible =
        extended ? _extendedVisible(tab) : FramedDesign.tabCollapsedVisible;
    final double height = _ribbonHeight(tab);
    // Ruban plus haut : on descend l'icône de la moitié de la hauteur en
    // plus, pour qu'elle reste au milieu (0 pour un ruban normal)
    final double iconShift = (height - FramedDesign.tabHeight) / 2;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      top: top,
      left: visible - FramedDesign.tabWidth,
      width: FramedDesign.tabWidth,
      height: height,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoveredTab = index),
        onExit: (_) => setState(() => _hoveredTab = null),
        child: GestureDetector(
          onTap: () => widget.tabController.animateTo(index),
          child: Stack(
            children: [
              // 1. Le ruban, puis 2. ses coutures juste dessus
              _ribbonLayer(FramedDesign.tabImage, FramedDesign.tabColor(index, count)),
              _ribbonLayer(FramedDesign.tabBorderImage, FramedDesign.tabBorderColor(index, count)),
              // 3. L'icône
              Positioned.fromRect(
                rect: FramedDesign.tabIconRect.translate(0, iconShift),
                child: tab.icon,
              ),
              // Le nom, en violet, juste à gauche du dessin. Il est
              // toujours là, mais hors de l'écran tant que le ruban est
              // rentré : il n'apparaît que quand le ruban sort.
              Positioned(
                left: 0,
                width: FramedDesign.tabDrawingLeft - FramedDesign.tabLabelGap,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    tab.label,
                    maxLines: 2,
                    // Sur 2 lignes : l'une au-dessus de l'autre, centrées
                    textAlign: TextAlign.center,
                    style: FramedDesign.tabLabelStyle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Une image blanche du ruban, coloriée en [color], sur tout le ruban.
  Widget _ribbonLayer(String asset, Color color) {
    return Positioned.fill(
      child: Image.asset(
        asset,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        color: color,
        colorBlendMode: BlendMode.modulate, // blanc → exactement [color]
      ),
    );
  }
}


//////////////////////////////////////////////////////
//                     GRILLE                       //
//////////////////////////////////////////////////////

/// Les cases d'une grille : autant par ligne que la largeur le permet.
SliverGridDelegate _gridCells(double cellHeight) => SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: FramedDesign.gridCellWidth,
      mainAxisExtent: cellHeight,
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
    );

/// Une partie d'une [SectionedItemGrid] : un titre et ses éléments.
typedef GridSection = ({
  String title,
  int itemCount,
  double cellHeight,
  IndexedWidgetBuilder itemBuilder,
});

/// Plusieurs grilles les unes sous les autres, chacune avec son titre,
/// dans une seule zone qui défile (CustomScrollView = plusieurs morceaux,
/// ici titres et grilles, qui défilent ensemble).
/// Utilisée par l'onglet Templates (accueil) et l'onglet Fiches (dossiers).
class SectionedItemGrid extends StatelessWidget {
  final List<GridSection> sections;

  const SectionedItemGrid({super.key, required this.sections});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        for (final GridSection section in sections) ...[
          // Le titre (apparence provisoire)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
              child: Text(
                section.title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          // Sa grille, mêmes cases que ItemGrid
          SliverGrid(
            gridDelegate: _gridCells(section.cellHeight),
            delegate: SliverChildBuilderDelegate(
              section.itemBuilder,
              childCount: section.itemCount,
            ),
          ),
        ],
        // Place sous la dernière ligne pour le groupe de boutons du bas
        // (comme ItemGrid)
        SliverToBoxAdapter(child: SizedBox(height: ButtonCluster.occupiedHeight + 8)),
      ],
    );
  }
}

/// Grille d'éléments : autant de cases par ligne que la largeur le
/// permet (une case fait au plus 140 px de large). [cellHeight] : plus
/// grand si les cases ont un sous-titre.
class ItemGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double cellHeight;

  const ItemGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.cellHeight = FramedDesign.gridCellHeight,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      // Place sous la dernière ligne pour le groupe de boutons du bas
      padding: EdgeInsets.only(bottom: ButtonCluster.occupiedHeight + 8),
      gridDelegate: _gridCells(cellHeight),
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    );
  }
}

/// Un élément de la grille : grande icône blanche, nom dessous (centré,
/// 2 lignes max, nom complet au survol), [subtitle] facultatif en petit.
/// Au survol : curseur main et fond blanc très léger arrondi.
/// Clics :
/// - si [onInfo] est donné (dossiers, notes, fiches, cartes) : clic
///   gauche = [onInfo] (menu étiquettes + « Cité par »), DOUBLE clic =
///   [onOpen] (ouvre l'objet) ; menu ouvert, un clic sur l'icône éclairée
///   ouvre aussi l'objet ([onInfo] répond alors true → [onOpen]) ;
/// - sinon (templates) : un simple clic = [onOpen].
/// - clic droit : [onContextMenu].
/// [onInfo] et [onContextMenu] reçoivent la position de l'ICÔNE à
/// l'écran (pour l'éclairer et poser le menu à côté : voir
/// object_menu.dart).
/// [tags] : étiquettes trouvées par la recherche, en petites pastilles
/// sous le nom (voir TagPill).
class GridItem extends StatefulWidget {
  /// Icône Material (notes)…
  final IconData? icon;
  /// …ou icône dessinée (dossiers, fiches, cartes, templates : voir
  /// object_icons.dart), de taille FramedDesign.gridIconSize.
  /// Prioritaire sur [icon].
  final Widget? image;
  final String name;
  final String? subtitle;
  final List<Tag> tags;
  final VoidCallback onOpen;
  /// Ouvre le menu du clic gauche ; répond true si l'objet doit être
  /// ouvert (clic sur l'icône éclairée, voir showObjectInfoMenu).
  final Future<bool> Function(Rect iconRect)? onInfo;
  final void Function(Rect iconRect)? onContextMenu;

  const GridItem({
    super.key,
    this.icon,
    this.image,
    required this.name,
    this.subtitle,
    this.tags = const [],
    required this.onOpen,
    this.onInfo,
    this.onContextMenu,
  });

  @override
  State<GridItem> createState() => _GridItemState();
}

class _GridItemState extends State<GridItem> {
  bool _hovered = false;

  /// Repère l'icône, pour connaître sa position à l'écran au clic droit.
  final GlobalKey _iconKey = GlobalKey();

  /// Position et taille de l'icône à l'écran (null si pas encore dessinée).
  Rect? _iconRect() {
    final RenderBox? box = _iconKey.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  /// Clic droit : le menu des actions, à côté de l'icône.
  void _openContextMenu() {
    final Rect? rect = _iconRect();
    if (rect != null) widget.onContextMenu?.call(rect);
  }

  /// Clic gauche (objets avec [GridItem.onInfo]) : le menu étiquettes +
  /// « Cité par », à côté de l'icône. Si on y clique sur l'icône éclairée,
  /// l'objet est ouvert, exactement comme au double clic ([onOpen]).
  Future<void> _openInfo() async {
    final Rect? rect = _iconRect();
    if (rect == null) return;
    final bool open = await widget.onInfo?.call(rect) ?? false;
    if (open && mounted) widget.onOpen();
  }

  @override
  Widget build(BuildContext context) {
    final String? subtitle = widget.subtitle;
    // Avec un menu au clic gauche, l'ouverture passe au double clic
    final bool hasInfo = widget.onInfo != null;
    final AppTheme theme = context.watch<SettingsProvider>().appTheme;
    // Blanc sur violet ; foncé sur crème (thème clair)
    final Color color = AppColors.content(theme);

    // (Pas d'infobulle avec le nom au survol : il est déjà écrit dessous)
    return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          // Clic simple : menu d'infos (ou ouverture, pour les templates).
          // (Flutter attend un court instant pour savoir si c'est un
          // double clic : le menu s'ouvre donc avec un léger délai.)
          onTap: hasInfo ? _openInfo : widget.onOpen,
          onDoubleTap: hasInfo ? widget.onOpen : null,
          onSecondaryTap: widget.onContextMenu == null ? null : _openContextMenu,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _hovered ? color.withValues(alpha: 0.10) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                // L'icône, dans une case carrée repérée par _iconKey
                SizedBox.square(
                  key: _iconKey,
                  dimension: FramedDesign.gridIconSize,
                  child: widget.image ??
                      Icon(widget.icon, size: FramedDesign.gridIconSize, color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: color, fontSize: 14),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color.withValues(alpha: 0.7),
                      fontSize: 11,
                    ),
                  ),
                // Étiquettes trouvées par la recherche, en petites
                // pastilles sur une ligne (rétrécie si elle est trop
                // longue pour la case)
                if (widget.tags.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          for (final Tag tag in widget.tags)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 1.5),
                              child: TagPill.of(tag, small: true),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
    );
  }
}
