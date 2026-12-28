import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/providers/page_provider.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/screens/page_management_mixin.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/page_canvas.dart';
import 'package:mythopolis/screens/widgets/page_panel.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//                   WIDGET PRINCIPAL               //
//////////////////////////////////////////////////////

/// Éditeur de template.
///
/// L'écran ne gère que ce qui entoure la page : barre d'outils, image de
/// fond, panneau des pages. La page elle-même (fond, zones, sélection,
/// zoom) est un PageCanvas en mode template, partagé avec les fiches.
class ModifyTemplateScreen extends StatefulWidget {
  final SheetTemplate template;

  const ModifyTemplateScreen({super.key, required this.template});

  @override
  State<ModifyTemplateScreen> createState() => _ModifyTemplateScreenState();
}

// PageManagementMixin : currentPage, duplication, suppression,
// réorganisation des pages (commun avec l'écran de fiche)
// RouteAware : prévenu quand l'éditeur redevient visible (voir didPopNext)
class _ModifyTemplateScreenState extends State<ModifyTemplateScreen>
    with PageManagementMixin, RouteAware {
  bool _showPagePanel = false;
  // Vrai pendant le recadrage/compression d'un fond (barre de progression)
  bool _isProcessingBackground = false;

  // Accès au PageCanvas pour lui demander d'ajouter des zones
  final GlobalKey<PageCanvasState> _pageCanvasKey = GlobalKey<PageCanvasState>();

  // Zoom de la page, piloté par les boutons dorés de la bande du bas
  final PageZoomController _zoomController = PageZoomController();


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // Charge les pages de la template
    Future.microtask(_loadPages);
  }

  /// Charge (ou recharge) les pages de la template dans PageProvider
  /// (`mounted` : écran fermé entre-temps).
  void _loadPages() {
    if (mounted) context.read<PageProvider>().loadPagesFromTemplate(widget.template.id);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    subscribeToRouteObserver(this, context);
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _zoomController.dispose();
    super.dispose();
  }

  /// L'éditeur redevient visible (un écran ouvert par-dessus vient d'être
  /// fermé) : PageProvider contient peut-être d'autres pages → on recharge
  /// celles de la template. Par sécurité : normalement, on ne quitte pas
  /// l'éditeur par un lien. (Les zones sont rechargées par PageCanvas.)
  @override
  void didPopNext() => _loadPages();


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final pageProvider = context.watch<PageProvider>();
    List<PageModel> allpages = pageProvider.getPages();

    // Le provider peut encore contenir les pages d'une autre template
    // (ou d'une fiche) pendant le chargement : on ne garde que les nôtres.
    allpages = allpages
        .where((page) => page.parentTemplate == widget.template.id)
        .toList();

    if (allpages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    // Filet de sécurité : l'index ne doit jamais sortir de la liste
    currentPage = currentPage.clamp(0, allpages.length - 1);
    final PageModel page = allpages[currentPage];

    final AppTheme theme = context.watch<SettingsProvider>().appTheme;

    return Scaffold(
      // Pas d'AppBar : la maquette commence tout en haut de la fenêtre.
      // Derrière la page : la couleur du fond des barres d'outils.
      backgroundColor: AppColors.toolbarFill,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Échelle de la maquette : sa largeur (3840) → largeur de la
          // fenêtre. Tout ce qui est dessiné suit cette échelle, sans
          // jamais être déformé.
          final double s = constraints.maxWidth / _Mockup.width;
          final double topHeight = _Mockup.toolbarBottom * s;
          final double bottomHeight = _Mockup.bottomBandHeight * s;

          return Stack(
            children: [
              // ── 1. La template à éditer (sous tout le reste) ──
              // À 100 % elle tient entre la barre d'outils et la bande du
              // bas ; zoomée, elle passe sous les bandes.
              Positioned.fill(
                child: PageCanvas(
                  key: _pageCanvasKey,
                  page: page,
                  canvasWidth: widget.template.canvasWidth,
                  canvasHeight: widget.template.canvasHeight,
                  mode: PageCanvasMode.template,
                  frameInsets: EdgeInsets.only(top: topHeight, bottom: bottomHeight),
                  zoomController: _zoomController,
                ),
              ),

              // ── 2. La maquette par-dessus (bandes + barre d'outils) ──
              ..._buildMockupOverlay(theme, s),

              // ── 3. Ce qui est posé sur la maquette ──
              ..._buildToolbarIcons(theme, s),
              _buildBackAndTitle(theme, s),
              _buildZoomControls(theme, s),

              // Recadrage / compression d'un fond en cours
              if (_isProcessingBackground)
                Positioned(
                  top: topHeight, left: 0, right: 0,
                  child: const LinearProgressIndicator(),
                ),

              // ── 4. Panneau des pages (entre les deux bandes) ──
              // Fond grisé : un clic dessus ferme le panneau
              if (_showPagePanel)
                Positioned(
                  top: topHeight, bottom: bottomHeight, left: 0, right: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _showPagePanel = false),
                    child: ColoredBox(color: Colors.black.withValues(alpha: 0.4)),
                  ),
                ),
              if (_showPagePanel)
                Positioned(
                  top: topHeight, bottom: bottomHeight, right: 0,
                  child: PagePanel(
                    pages: allpages,
                    currentIndex: currentPage,
                    canvasWidth: widget.template.canvasWidth,
                    canvasHeight: widget.template.canvasHeight,
                    onSelect: showPage,
                    onAdd: _addPage,
                    onDuplicate: duplicatePageAt,
                    onDelete: deletePageAt,
                    onReorder: reorderPageAt,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                    MAQUETTE                      //
  //////////////////////////////////////////////////////

  /// La maquette, à l'échelle de la largeur de la fenêtre :
  /// - la bande du haut et celle du bas, peintes de la couleur des
  ///   bandes (violet, ou crème en thème clair) ;
  /// - la barre d'outils (template_tool_barre.png), à cheval sur la bande
  ///   du haut, centrée.
  ///
  /// Sous chaque bande et sous la barre, une zone qui « avale » les
  /// clics : on ne doit pas pouvoir toucher la page cachée dessous.
  List<Widget> _buildMockupOverlay(AppTheme theme, double s) {
    // Une bande : [top] = collée en haut (haut de l'image des bandes),
    // sinon en bas (bas de l'image)
    Widget band({required bool top, required double height}) {
      return Positioned(
        left: 0,
        right: 0,
        top: top ? 0 : null,
        bottom: top ? null : 0,
        height: height,
        child: IgnorePointer(child: BandBackground(fromTop: top)),
      );
    }

    // Zone invisible qui bloque les clics
    Widget clickBlocker(Rect rect) => Positioned.fromRect(
          rect: rect,
          child: GestureDetector(behavior: HitTestBehavior.opaque),
        );

    return [
      // Bloqueurs : bande du haut, barre d'outils qui en dépasse, bande du bas
      clickBlocker(Rect.fromLTRB(0, 0, _Mockup.width * s, _Mockup.topBandHeight * s)),
      clickBlocker(Rect.fromLTRB(
        _Mockup.toolbarLeft * s, 0, _Mockup.toolbarRight * s, _Mockup.toolbarBottom * s,
      )),
      Positioned(
        left: 0, right: 0, bottom: 0, height: _Mockup.bottomBandHeight * s,
        child: GestureDetector(behavior: HitTestBehavior.opaque),
      ),
      // Bandes, puis la barre d'outils par-dessus
      band(top: true, height: _Mockup.topBandHeight * s),
      band(top: false, height: _Mockup.bottomBandHeight * s),
      Positioned(
        left: _Mockup.barImageLeft * s,
        top: _Mockup.barImageTop * s,
        width: _Mockup.barImageSize.width * s,
        height: _Mockup.barImageSize.height * s,
        child: IgnorePointer(
          child: Image.asset(
            themedAsset('template_tool_barre.png', theme),
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    ];
  }

  /// Les 7 cases de la barre : une icône au centre de chacune, et un
  /// séparateur gris entre deux cases.
  List<Widget> _buildToolbarIcons(AppTheme theme, double s) {
    // Rectangle centré en ([x], milieu de la barre), à l'échelle de l'écran
    Widget centered(double x, Size size, Widget child) => Positioned(
          left: (x - size.width / 2) * s,
          top: (_Mockup.toolbarCenterY - size.height / 2) * s,
          width: size.width * s,
          height: size.height * s,
          child: child,
        );

    return [
      for (int i = 0; i < _Mockup.toolbarIcons.length; i++) ...[
        centered(
          _Mockup.slotCenterX(i),
          _Mockup.slotSize,
          _buildToolbarIcon(_Mockup.toolbarIcons[i], theme, s),
        ),
        // Séparateur au bord gauche de la case (pas pour la première)
        if (i > 0)
          centered(
            _Mockup.slotCenterX(i) - _Mockup.slotSize.width / 2,
            _Mockup.separatorSize,
            const ColoredBox(color: _Mockup.separatorColor),
          ),
      ],
    ];
  }

  /// Le dessin d'une icône, au centre de sa case.
  Widget _buildIconImage(_ToolbarIcon icon, AppTheme theme, double s) {
    final String? asset = icon.asset;
    // Pas encore de PNG : icône Flutter
    if (asset == null) {
      return Center(
        child: Icon(
          Icons.arrow_drop_down_circle_outlined,
          size: _Mockup.flutterIconSize * s,
          color: _Mockup.flutterIconColor,
        ),
      );
    }
    // PNG : le centre du DESSIN tombe sur le centre de la case. Les marges
    // transparentes de l'image débordent de la case, sans effet.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: (_Mockup.slotSize.width / 2 - icon.center.dx) * s,
          top: (_Mockup.slotSize.height / 2 - icon.center.dy) * s,
          width: _Mockup.iconImageSize.width * s,
          height: _Mockup.iconImageSize.height * s,
          child: Image.asset(
            themedAsset(asset, theme),
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ],
    );
  }

  /// Une icône de la barre, avec son action.
  Widget _buildToolbarIcon(_ToolbarIcon icon, AppTheme theme, double s) {
    final Widget image = _buildIconImage(icon, theme, s);

    switch (icon.action) {
      // Textes : clic = au centre ; glisser = à l'endroit du dépôt
      case _ToolbarAction.textZone:
      case _ToolbarAction.fixedText:
        final bool isLocked = icon.action == _ToolbarAction.fixedText;
        return _buildAddTextButton(
          isLocked: isLocked,
          label: icon.tooltip,
          child: _MockupIconButton(
            icon: image,
            tooltip: '${icon.tooltip} (clic : au centre, glisser : à l\'endroit voulu)',
            onTap: (_) =>
                _pageCanvasKey.currentState?.addTextZoneAtCenter(isLocked: isLocked),
          ),
        );

      // Ouvre le menu des formes ; la zone apparaît au centre
      case _ToolbarAction.photoZone:
        return _MockupIconButton(
          icon: image,
          tooltip: icon.tooltip,
          onTap: (_) => _pageCanvasKey.currentState?.addPhotoZone(),
        );

      // Ouvre le menu des jauges ; la jauge apparaît au centre
      case _ToolbarAction.rating:
        return _MockupIconButton(
          icon: image,
          tooltip: icon.tooltip,
          onTap: (_) => _pageCanvasKey.currentState?.addRatingZone(),
        );

      // Le menu déroulant apparaît au centre, et ses options s'ouvrent
      case _ToolbarAction.choiceZone:
        return _MockupIconButton(
          icon: image,
          tooltip: icon.tooltip,
          onTap: (_) => _pageCanvasKey.currentState?.addChoiceZone(),
        );

      // Menu changer / supprimer, juste sous l'icône
      case _ToolbarAction.background:
        return _MockupIconButton(
          icon: image,
          tooltip: icon.tooltip,
          onTap: _isProcessingBackground ? null : _showBackgroundMenu,
        );

      // Ouvre / ferme le panneau des pages
      case _ToolbarAction.pages:
        return _MockupIconButton(
          icon: image,
          tooltip: icon.tooltip,
          onTap: (_) => setState(() => _showPagePanel = !_showPagePanel),
        );
    }
  }

  /// Menu de l'icône « fond », ouvert juste sous l'icône
  /// ([iconContext] = l'icône cliquée, pour connaître sa position).
  Future<void> _showBackgroundMenu(BuildContext iconContext) async {
    final RenderBox icon = iconContext.findRenderObject() as RenderBox;
    final RenderBox screen = Overlay.of(context).context.findRenderObject() as RenderBox;
    // Rectangle de l'icône dans l'écran
    final Rect iconRect = Rect.fromPoints(
      icon.localToGlobal(Offset.zero, ancestor: screen),
      icon.localToGlobal(icon.size.bottomRight(Offset.zero), ancestor: screen),
    );

    final String? choice = await showMenu<String>(
      context: context,
      // Le menu s'ouvre sous l'icône, aligné sur son bord gauche
      position: RelativeRect.fromRect(
        Rect.fromLTWH(iconRect.left, iconRect.bottom, iconRect.width, 0),
        Offset.zero & screen.size,
      ),
      items: [
        const PopupMenuItem(
          value: 'change',
          child: Text("Changer l'image de fond"),
        ),
        PopupMenuItem(
          value: 'remove',
          // Rien à supprimer si la page n'a pas de fond
          enabled: _currentPageModel()?.backgroundPath != null,
          child: const Text("Supprimer l'image de fond"),
        ),
      ],
    );
    if (!mounted) return;
    if (choice == 'change') _changeBackground();
    if (choice == 'remove') _removeBackground();
  }

  /// Sur la bande du haut : flèche retour (jaune) à gauche, et le nom de
  /// la template en jaune, centré au-dessus de la barre d'outils.
  Widget _buildBackAndTitle(AppTheme theme, double s) {
    final double bandHeight = _Mockup.topBandHeight * s;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: bandHeight,
      child: Stack(
        children: [
          // ── Nom : centré sur toute la largeur, dans la partie libre de
          // la bande, au-dessus de la barre d'outils ──
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _Mockup.titleHeight * s,
            child: Center(
              child: Padding(
                // Ne passe pas sous la flèche retour
                padding: EdgeInsets.symmetric(horizontal: bandHeight * 2),
                // Nom orné (point + trait de chaque côté)
                child: OrnateTitle(
                  widget.template.name,
                  // Police des grands titres ; 35 % de la bande (et non
                  // 30 %) : les lettres gothiques paraissent plus petites
                  style: TextStyle(
                    color: AppColors.bandText(theme),
                    fontSize: bandHeight * 0.35,
                    fontFamily: kTitleFont,
                  ),
                ),
              ),
            ),
          ),
          // ── Flèche retour, à gauche, centrée en hauteur ──
          Positioned(
            left: 40 * s,
            top: 0,
            bottom: 0,
            child: Center(
              child: IconButton(
                icon: const Icon(Icons.arrow_back),
                color: AppColors.accent(theme),
                iconSize: bandHeight * 0.4,
                // (pas d'infobulle « Retour »)
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Au centre de la bande du bas : [−] pourcentage [+] « Page entière »,
  /// en jaune. Leur taille suit celle de la bande.
  Widget _buildZoomControls(AppTheme theme, double s) {
    final double bandHeight = _Mockup.bottomBandHeight * s;
    final double iconSize = bandHeight * 0.4;
    final Color gold = AppColors.accent(theme);
    final TextStyle textStyle = TextStyle(color: gold, fontSize: bandHeight * 0.26);

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: bandHeight,
      child: ListenableBuilder(
        listenable: _zoomController,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.zoom_out),
              color: gold,
              disabledColor: gold.withValues(alpha: 0.35),
              iconSize: iconSize,
              tooltip: 'Zoom arrière',
              onPressed: _zoomController.canZoomOut ? _zoomController.zoomOut : null,
            ),
            // Largeur fixe : le texte ne fait pas bouger les boutons
            SizedBox(
              width: bandHeight * 1.1,
              child: Text(
                '${(_zoomController.zoom * 100).round()} %',
                textAlign: TextAlign.center,
                style: textStyle,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.zoom_in),
              color: gold,
              disabledColor: gold.withValues(alpha: 0.35),
              iconSize: iconSize,
              tooltip: 'Zoom avant (ou Ctrl + molette)',
              onPressed: _zoomController.canZoomIn ? _zoomController.zoomIn : null,
            ),
            SizedBox(width: bandHeight * 0.3),
            TextButton.icon(
              icon: Icon(Icons.fit_screen, size: iconSize),
              label: Text('Page entière', style: textStyle),
              style: TextButton.styleFrom(
                foregroundColor: gold,
                disabledForegroundColor: gold.withValues(alpha: 0.35),
              ),
              onPressed: _zoomController.zoom != 1 ? _zoomController.reset : null,
            ),
          ],
        ),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //              BOUTONS "TEXTE" GLISSABLES          //
  //////////////////////////////////////////////////////

  /// Rend [child] (l'icône « zone de texte » ou « texte fixe ») glissable :
  /// la déposer sur la page ajoute une zone de texte ([isLocked] = false)
  /// ou un texte fixe ([isLocked] = true) à cet endroit (le DragTarget est
  /// dans PageCanvas). Le clic, lui, est géré par [child].
  Widget _buildAddTextButton({
    required bool isLocked,
    required String label,
    required Widget child,
  }) {
    return Draggable<String>(
      data: isLocked ? PageCanvas.fixedTextDragData : PageCanvas.textZoneDragData,
      // Le "fantôme" suit la souris par son coin haut-gauche
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _buildTextZoneDragFeedback(label),
      child: child,
    );
  }

  /// Ce qui suit la souris pendant le glisser : un petit cadre.
  Widget _buildTextZoneDragFeedback(String label) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 120,
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.15),
          border: Border.all(color: colors.primary, width: 2),
        ),
        child: Text(label),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                  IMAGE DE FOND                   //
  //////////////////////////////////////////////////////

  /// Page affichée, ou null si les pages ne sont pas encore chargées.
  PageModel? _currentPageModel() {
    final pages = context.read<PageProvider>().getPages();
    if (pages.isEmpty) return null;
    return pages[currentPage.clamp(0, pages.length - 1)];
  }

  /// Choix d'une image sur l'ordinateur → recadrage → enregistrement
  /// (recadrée puis compressée à la taille du canvas par le service).
  Future<void> _changeBackground() async {
    final PageModel? page = _currentPageModel();
    if (page == null) return;
    final pageProvider = context.read<PageProvider>();

    // Sur Windows, ouvre l'explorateur de fichiers
    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;

    final CropArea? crop = await BackgroundCropDialog.show(
      context,
      imagePath: file.path,
      targetWidth: widget.template.canvasWidth,
      targetHeight: widget.template.canvasHeight,
    );
    if (crop == null || !mounted) return; // annulé

    setState(() => _isProcessingBackground = true);
    await runSafely(() => pageProvider.setBackground(
          page.id,
          file.path,
          crop,
          widget.template.canvasWidth,
          widget.template.canvasHeight,
        ));
    if (mounted) setState(() => _isProcessingBackground = false);
  }

  /// Retire le fond de la page affichée (fond blanc).
  Future<void> _removeBackground() async {
    final PageModel? page = _currentPageModel();
    if (page == null) return;
    final pageProvider = context.read<PageProvider>();
    await runSafely(() => pageProvider.removeBackground(page.id));
  }


  //////////////////////////////////////////////////////
  //                GESTION DES PAGES                 //
  //////////////////////////////////////////////////////

  /// Ajoute une page vierge juste après la page affichée et bascule dessus.
  Future<void> _addPage() async {
    final pageProvider = context.read<PageProvider>();
    final String currentId = pageProvider.getPages()[currentPage].id;

    await runSafely(() async {
      await pageProvider.addPageTemplateAfter(
        widget.template.id,
        currentId,
        widget.template.canvasWidth,
        widget.template.canvasHeight,
      );
      if (!mounted) return;
      setState(() => currentPage = currentPage + 1);
    });
  }

  // Dupliquer / supprimer / réorganiser : voir PageManagementMixin
}


//////////////////////////////////////////////////////
//            MESURES DE LA MAQUETTE                //
//////////////////////////////////////////////////////

/// Mesures de la maquette de l'éditeur (pensée pour une fenêtre de
/// 3840 px de large) et des icônes. Tout est en pixels DE LA MAQUETTE : à
/// l'écran, on multiplie par (largeur de la fenêtre / 3840).
class _Mockup {
  _Mockup._();

  /// Largeur de la maquette.
  static const double width = 3840;

  /// Bande du haut : de 0 à 180.
  static const double topBandHeight = 180;

  /// Image de la barre d'outils (template_tool_barre.png, 1301 × 166),
  /// VIERGE, à la même échelle que la maquette. Le milieu de son dessin
  /// (x = 651, y = 85,5 dans l'image) est posé au milieu de la fenêtre
  /// (x = 1920) et sur le bas de la bande (y = 180).
  static const double barImageLeft = 1920 - 651;
  static const double barImageTop = toolbarCenterY - 85.5;
  static const Size barImageSize = Size(1301, 166);

  /// Hauteur libre au-dessus de la barre, où le nom est centré.
  static const double titleHeight = 108;

  /// Barre d'outils : place gardée jusqu'à y = 252, entre x = 1299 et
  /// x = 2541 (pointes dorées comprises).
  static const double toolbarBottom = 252;
  static const double toolbarLeft = barImageLeft + 30;
  static const double toolbarRight = barImageLeft + 1272;

  /// Ligne du milieu de la barre d'outils.
  static const double toolbarCenterY = 180;

  /// Bande du bas : 174 de haut.
  static const double bottomBandHeight = 174;

  /// Une case : la partie droite de la barre (1092 px) partagée entre les
  /// 7 icônes ; sa hauteur est l'intérieur sombre de la barre.
  static const Size slotSize = Size(1092 / 7, 98);

  /// Centre de la case [index] (0 = à gauche) : l'ensemble des cases est
  /// centré dans la fenêtre.
  static double slotCenterX(int index) =>
      width / 2 + (index - (toolbarIcons.length - 1) / 2) * slotSize.width;

  /// Séparateurs gris entre les cases (dessinés par le code).
  static const Size separatorSize = Size(3.5, 74);
  static const Color separatorColor = Color(0xFF787878);

  /// Taille d'une image d'icône (avec ses marges transparentes).
  static const Size iconImageSize = Size(205, 127);

  /// Icône Flutter (quand il n'y a pas de PNG) : même couleur et à peu
  /// près la même taille visible que les PNG.
  static const double flutterIconSize = 86;
  static const Color flutterIconColor = Color(0xFFBBBCCC);

  /// Les icônes, de gauche à droite. Préfixe « temp_ » : icônes de
  /// l'édition des TEMPlates. [center] = centre du DESSIN dans l'image,
  /// mesuré sur chaque PNG (les marges ne sont pas égales).
  /// asset null = pas encore de PNG : icône Flutter (menu déroulant).
  static const List<_ToolbarIcon> toolbarIcons = [
    (asset: 'temp_text_zone.png', center: Offset(102, 67.5), tooltip: 'Zone de texte', action: _ToolbarAction.textZone),
    (asset: 'temp_add_text.png', center: Offset(105, 66), tooltip: 'Texte fixe', action: _ToolbarAction.fixedText),
    (asset: 'temp_photo_zone.png', center: Offset(105, 72), tooltip: 'Zone photo', action: _ToolbarAction.photoZone),
    (asset: 'temp_rating.png', center: Offset(103, 65), tooltip: 'Jauge', action: _ToolbarAction.rating),
    (asset: null, center: Offset.zero, tooltip: 'Menu déroulant', action: _ToolbarAction.choiceZone),
    (asset: 'temp_background.png', center: Offset(103.5, 65.5), tooltip: 'Image de fond', action: _ToolbarAction.background),
    (asset: 'temp_manage_layers.png', center: Offset(102, 65.5), tooltip: 'Gérer les pages', action: _ToolbarAction.pages),
  ];
}

/// Ce que fait une icône de la barre d'outils.
enum _ToolbarAction { textZone, fixedText, photoZone, rating, choiceZone, background, pages }

/// Une icône de la barre : son image (et le centre de son dessin), son nom
/// au survol, son action.
typedef _ToolbarIcon = ({String? asset, Offset center, String tooltip, _ToolbarAction action});


//////////////////////////////////////////////////////
//             ICÔNE-IMAGE CLIQUABLE                //
//////////////////////////////////////////////////////

/// Une icône [icon] utilisée comme bouton ; toute sa case est cliquable :
/// - curseur « main » au survol ;
/// - légère surbrillance au survol (seulement sur la partie visible) ;
/// - légèrement enfoncée (réduite) pendant le clic.
/// [onTap] reçoit le contexte de l'icône (pour placer un menu dessous) ;
/// null = désactivée (grisée).
class _MockupIconButton extends StatefulWidget {
  final Widget icon;
  final String tooltip;
  final void Function(BuildContext iconContext)? onTap;

  const _MockupIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_MockupIconButton> createState() => _MockupIconButtonState();
}

class _MockupIconButtonState extends State<_MockupIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null;

    Widget image = widget.icon;

    if (!enabled) {
      // Désactivée : à moitié transparente
      image = Opacity(opacity: 0.5, child: image);
    } else if (_hovered) {
      // Surbrillance : un voile blanc léger, posé uniquement sur les
      // pixels visibles de l'image (srcATop respecte la transparence)
      image = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.white.withValues(alpha: 0.15),
          BlendMode.srcATop,
        ),
        child: image,
      );
    }

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque, // toute la case est cliquable
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: enabled
              ? (_) {
                  setState(() => _pressed = false);
                  widget.onTap!(context);
                }
              : null,
          // Effet d'appui : 94 % de la taille pendant le clic
          child: AnimatedScale(
            scale: _pressed ? 0.94 : 1,
            duration: const Duration(milliseconds: 80),
            child: image,
          ),
        ),
      ),
    );
  }
}
