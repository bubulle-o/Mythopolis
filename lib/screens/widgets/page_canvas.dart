import 'dart:io';
import 'dart:math' as math;

import 'package:mythopolis/screens/widgets/band_background.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/confirm_delete_dialog.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/models/choice_zone.dart';
import 'package:mythopolis/providers/choice_zone_provider.dart';
import 'package:mythopolis/screens/widgets/choice_zone_options_dialog.dart';
import 'package:mythopolis/screens/widgets/choice_zone_widget.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/models/photo_zone.dart';
import 'package:mythopolis/models/rating_zone.dart';
import 'package:mythopolis/models/text_zone.dart';
import 'package:mythopolis/providers/photo_zone_provider.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/providers/rating_zone_provider.dart';
import 'package:mythopolis/providers/text_zone_provider.dart';
import 'package:mythopolis/screens/widgets/photo_zone_widget.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/screens/widgets/rating_options_dialog.dart';
import 'package:mythopolis/screens/widgets/rating_picker_dialog.dart';
import 'package:mythopolis/screens/widgets/rating_zone_widget.dart';
import 'package:mythopolis/screens/widgets/shape_picker_dialog.dart';
import 'package:mythopolis/screens/widgets/text_zone_widget.dart';
import 'package:mythopolis/services/zone_order_service.dart';
import 'package:mythopolis/utils/rating_geometry.dart';
import 'package:mythopolis/utils/rating_images.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:provider/provider.dart';

/// Pilote le zoom d'un PageCanvas depuis l'extérieur (boutons de zoom
/// dessinés par l'écran parent, ex. sur la bande du bas de l'éditeur de
/// template). Prévient ses écouteurs à chaque changement de zoom.
class PageZoomController extends ChangeNotifier {
  PageCanvasState? _canvas;

  /// Zoom actuel : 1 = 100 % (page entière).
  double get zoom => _canvas?._zoom ?? 1;
  bool get canZoomIn => zoom < PageCanvasState._maxZoom;
  bool get canZoomOut => zoom > PageCanvasState._minZoom;

  /// [+] / [−] : vers le centre de l'espace libre, comme les boutons
  /// de la barre de zoom habituelle.
  void zoomIn() => _canvas?._zoomStepToCenter(PageCanvasState._zoomStep);
  void zoomOut() => _canvas?._zoomStepToCenter(1 / PageCanvasState._zoomStep);

  /// « Page entière » (100 %, centrée).
  void reset() => _canvas?._resetZoomAndRefresh();

  /// Appelé par le PageCanvas. Prévient APRÈS l'image en cours : on ne
  /// peut pas reconstruire d'autres widgets pendant une construction.
  void _changed() {
    WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
  }
}

/// Ce que l'on fait de la page affichée.
enum PageCanvasMode {
  /// Éditeur de template : on crée, déplace, redimensionne les zones.
  template,

  /// Fiche en édition : on remplit les zones (texte, photo, jauge).
  sheetEdit,

  /// Fiche en lecture : rendu final, rien n'est modifiable.
  sheetRead,
}

//////////////////////////////////////////////////////
//              WIDGET RÉUTILISABLE                 //
//////////////////////////////////////////////////////

/// Une page affichée avec son fond et ses zones, zoomable.
///
/// Commun à l'éditeur de template et aux fiches : le [mode] décide des
/// actions permises. Contient :
/// - la barre Quill "format" (quand on édite le style d'une zone de texte) ;
/// - la page zoomable (Ctrl + molette, molette, clic molette) ;
/// - la barre de zoom en bas.
///
/// Les zones sont lues dans les providers (texte, photo, jauge, menu
/// déroulant), qui sont rechargés quand la page change. Changer de page remet aussi le zoom à
/// 100 % et efface la sélection.
///
/// L'écran parent ajoute des zones via un `GlobalKey<PageCanvasState>` :
/// addTextZoneAtCenter, addPhotoZone, addRatingZone, addChoiceZone.
class PageCanvas extends StatefulWidget {
  final PageModel page;
  final int canvasWidth;
  final int canvasHeight;
  final PageCanvasMode mode;

  /// Widget ajouté à gauche de la barre du bas (ex. flèches ◀ page ▶ des
  /// fiches). null : rien.
  final Widget? bottomBarLeading;

  /// Écrans « designés » (ex. éditeur de template) : bandes dessinées
  /// PAR-DESSUS la page, en haut et en bas. [frameInsets] = leur hauteur.
  /// - à 100 %, la page tient dans l'espace libre entre les bandes ;
  /// - zoomée, elle peut passer sous les bandes ;
  /// - la barre de mise en forme du texte flotte juste sous la bande du
  ///   haut ; tant qu'elle est là, la page rétrécit pour tenir en dessous
  ///   (voir _freeArea).
  /// null : affichage classique (barre de texte au-dessus, zoom en bas).
  final EdgeInsets? frameInsets;

  /// Si fourni, le zoom est piloté de l'extérieur (boutons dessinés par
  /// l'écran) et la barre de zoom habituelle n'est pas affichée.
  final PageZoomController? zoomController;

  const PageCanvas({
    super.key,
    required this.page,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.mode,
    this.bottomBarLeading,
    this.frameInsets,
    this.zoomController,
  });

  /// Données transportées par le glisser-déposer des boutons "texte".
  static const String textZoneDragData = 'textZone';
  static const String fixedTextDragData = 'fixedText';

  @override
  State<PageCanvas> createState() => PageCanvasState();
}

// RouteAware : prévenu quand l'écran de la page redevient visible (voir
// didPopNext)
class PageCanvasState extends State<PageCanvas> with RouteAware {
  // ── Sélection ─────────────────────────────────────
  // Zone sélectionnée (bordure + poignées), ou null
  String? _selectedZoneId;
  // Zone en mode édition (double-clic) : style d'un texte, saisie d'un
  // texte fixe, ou taille des icônes d'une jauge
  String? _editingZoneId;
  // Controller Quill de la zone de texte en édition, branché sur la barre
  // "format" (null pour une jauge)
  QuillController? _editingController;

  // Repère la page pour convertir la position d'un dépôt (drop)
  // en coordonnées de la page
  final GlobalKey _pageKey = GlobalKey();
  // Focus pour les raccourcis clavier (Suppr, Échap)
  final FocusNode _focusNode = FocusNode();

  bool get _isTemplate => widget.mode == PageCanvasMode.template;
  bool get _isSheetEdit => widget.mode == PageCanvasMode.sheetEdit;
  Size get _canvasSize =>
      Size(widget.canvasWidth.toDouble(), widget.canvasHeight.toDouble());

  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    widget.zoomController?._canvas = this;
    _loadZones();
  }

  @override
  void didUpdateWidget(covariant PageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Contrôleur de zoom remplacé : on se branche sur le nouveau
    if (oldWidget.zoomController != widget.zoomController) {
      if (oldWidget.zoomController?._canvas == this) oldWidget.zoomController?._canvas = null;
      widget.zoomController?._canvas = this;
    }
    // Passage lecture ↔ édition : les zones recréent leur controller
    // Quill, la barre ne doit plus pointer vers l'ancien → plus de sélection
    if (oldWidget.mode != widget.mode) {
      _selectedZoneId = null;
      _editingZoneId = null;
      _editingController = null;
    }

    // Nouvelle page : zoom initial, plus de sélection, zones rechargées
    if (oldWidget.page.id != widget.page.id) {
      _resetZoom();
      widget.zoomController?._changed();
      _selectedZoneId = null;
      _editingZoneId = null;
      _editingController = null;
      _loadZones();
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    if (widget.zoomController?._canvas == this) widget.zoomController?._canvas = null;
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    subscribeToRouteObserver(this, context);
  }

  /// L'écran de la page redevient visible (l'écran ouvert par-dessus, ex.
  /// une autre fiche suivie par un lien, vient d'être fermé) : les
  /// providers contiennent peut-être les zones d'une autre page → on
  /// recharge celles de NOTRE page. La sélection et le zoom ne changent pas.
  @override
  void didPopNext() => _loadZones();

  /// Charge les zones de la page dans les quatre providers.
  /// (Microtask : pas de notifyListeners pendant un build.)
  void _loadZones() {
    final String pageId = widget.page.id;
    Future.microtask(() {
      if (!mounted) return;
      context.read<TextZoneProvider>().loadTextZonesFromPage(pageId);
      context.read<PhotoZoneProvider>().loadPhotoZonesFromPage(pageId);
      context.read<RatingZoneProvider>().loadRatingZonesFromPage(pageId);
      context.read<ChoiceZoneProvider>().loadChoiceZonesFromPage(pageId);
    });
  }

  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // Raccourcis : Suppr supprime la zone sélectionnée (template),
    // Échap désélectionne. Actifs tant que _focusNode a le focus.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.delete): _deleteSelectedZone,
        const SingleActivator(LogicalKeyboardKey.escape): clearSelection,
        // Ctrl+D : duplique la zone sélectionnée (template)
        const SingleActivator(LogicalKeyboardKey.keyD, control: true):
            _duplicateSelectedZone,
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: widget.frameInsets == null ? _buildClassicLayout() : _buildFramedLayout(),
      ),
    );
  }

  /// Affichage classique (fiches) : barre de texte au-dessus de la page,
  /// barre de zoom en bas.
  Widget _buildClassicLayout() {
    return Column(
      children: [
        // Barre Quill "format", visible pendant l'édition d'un texte
        if (_editingController != null) _buildFormatToolbar(),
        // Recadrage / compression d'une photo en cours
        if (_isProcessingPhoto) const LinearProgressIndicator(),
        Expanded(child: _buildZoomableCanvas()),
        if (widget.zoomController == null) _buildZoomBar(),
      ],
    );
  }

  /// Affichage « designé » (voir frameInsets) : la page occupe tout
  /// l'écran ; la barre de texte (l'image PNG, sur toute la largeur) et
  /// la barre de progression flottent juste sous la bande du haut.
  Widget _buildFramedLayout() {
    final double top = widget.frameInsets!.top;
    return Stack(
      children: [
        Positioned.fill(child: _buildZoomableCanvas()),
        if (_isProcessingPhoto)
          Positioned(top: top, left: 0, right: 0, child: const LinearProgressIndicator()),
        if (_editingController != null)
          Positioned(
            top: top,
            left: 0,
            right: 0,
            child: _buildFormatToolbar(),
          ),
      ],
    );
  }

  //////////////////////////////////////////////////////
  //                      ZOOM                        //
  //////////////////////////////////////////////////////

  // Principe : la page est dessinée à l'échelle  fitScale × _zoom
  //   - fitScale : échelle où la page entière tient dans la zone (= 100 %) ;
  //   - _zoom    : de 1 (100 %) à 5 (500 %).
  // _pan est la position du coin haut-gauche de la page dans la zone
  // d'affichage (pixels écran). Quand la page est plus petite que la zone
  // dans une direction, elle y est centrée ; sinon on peut la déplacer,
  // sans laisser de vide sur les bords.

  static const double _minZoom = 1;
  static const double _maxZoom = 5;

  /// Multiplicateur des boutons [−] / [+].
  static const double _zoomStep = 1.25;

  double _zoom = 1;
  Offset _pan = Offset.zero;

  // Dernières valeurs connues de l'affichage (mises à jour à chaque
  // build), utilisées par la souris et les boutons entre deux builds.
  Size _viewportSize = Size.zero;
  double _fitScale = 1;

  // Vrai pendant un déplacement de la vue au clic molette
  bool _isPanningView = false;

  /// Échelle réelle : pixels écran par pixel de la page.
  double get _scale => _fitScale * _zoom;

  /// Taille de la page à l'écran, à l'échelle actuelle.
  Size get _scaledCanvasSize => _canvasSize * _scale;

  /// Espace libre où la page s'affiche à 100 % : toute la zone, moins les
  /// bandes dessinées par-dessus (frameInsets) s'il y en a.
  /// Pendant l'édition d'un texte, la barre d'outils flotte sous la bande
  /// du haut : on lui laisse AUSSI sa place, la page rétrécit donc pour
  /// passer en dessous (comme les fiches, où la barre pousse la page).
  Rect get _freeArea {
    final Rect all = Offset.zero & _viewportSize;
    final EdgeInsets? insets = widget.frameInsets;
    if (insets == null) return all;
    // Hauteur de la barre d'outils (toute la largeur), si elle est visible
    final double toolbar = _editingController != null
        ? QuillToolbar.heightFor(_viewportSize.width)
        : 0;
    final Rect free = insets.copyWith(top: insets.top + toolbar).deflateRect(all);
    // Fenêtre minuscule : on évite une zone vide ou négative
    return free.width > 1 && free.height > 1 ? free : all;
  }

  /// Corrige une position de page : centrée dans l'espace libre si elle y
  /// tient, sinon gardée sans vide sur les bords de l'espace libre (elle
  /// peut alors passer sous les bandes).
  Offset _clampPan(Offset pan) {
    final Size page = _scaledCanvasSize;
    final Rect free = _freeArea;
    double clampAxis(double value, double pageLength, double start, double viewLength) {
      if (pageLength <= viewLength) {
        return start + (viewLength - pageLength) / 2; // centrée
      }
      return value.clamp(start + viewLength - pageLength, start);
    }

    return Offset(
      clampAxis(pan.dx, page.width, free.left, free.width),
      clampAxis(pan.dy, page.height, free.top, free.height),
    );
  }

  /// [+] / [−] du contrôleur externe : zoom vers le centre de l'espace libre.
  void _zoomStepToCenter(double factor) {
    _setZoom(_zoom * factor, _freeArea.center);
  }

  /// « Page entière » du contrôleur externe.
  void _resetZoomAndRefresh() {
    setState(_resetZoom);
    widget.zoomController?._changed();
  }

  /// Change le zoom en gardant fixe le point de la page situé sous
  /// [focal] (la souris, ou le centre de la zone pour les boutons).
  void _setZoom(double newZoom, Offset focal) {
    newZoom = newZoom.clamp(_minZoom, _maxZoom);
    // Point de la page (pixels de la page) actuellement sous le focal…
    final Offset pagePoint = (focal - _pan) / _scale;
    setState(() {
      _zoom = newZoom;
      // …qui doit y rester après le zoom
      _pan = _clampPan(focal - pagePoint * _scale);
    });
    widget.zoomController?._changed(); // boutons externes à mettre à jour
  }

  /// Déplace la vue de [delta] pixels écran.
  void _panView(Offset delta) {
    setState(() => _pan = _clampPan(_pan + delta));
  }

  /// Fin du déplacement de la vue au clic molette.
  void _stopPanningView() {
    if (_isPanningView) setState(() => _isPanningView = false);
  }

  /// Retour à la page entière (100 %, centrée).
  void _resetZoom() {
    _zoom = 1;
    _pan = Offset.zero; // recentrée par _clampPan au prochain build
  }

  /// Molette : Ctrl → zoom vers la souris ; Maj → défilement horizontal ;
  /// sinon → défilement vertical.
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final Offset scroll = event.scrollDelta;
    if (HardwareKeyboard.instance.isControlPressed) {
      // Molette vers le haut (dy < 0) → zoom avant ; exp : zoom régulier
      _setZoom(_zoom * math.exp(-scroll.dy / 400), event.localPosition);
    } else if (HardwareKeyboard.instance.isShiftPressed) {
      // Certaines souris envoient déjà dx avec Maj, d'autres seulement dy
      _panView(Offset(-(scroll.dx != 0 ? scroll.dx : scroll.dy), 0));
    } else {
      _panView(Offset(-scroll.dx, -scroll.dy));
    }
  }

  /// La page, zoomée et positionnée dans la zone d'affichage.
  /// Un Listener (et non un GestureDetector) capte molette et clic
  /// molette : il n'entre pas en concurrence avec les gestes des zones,
  /// qui n'écoutent que le clic gauche.
  Widget _buildZoomableCanvas() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _viewportSize = constraints.biggest;
        // 100 % = la page entière tient dans l'espace libre
        final Rect free = _freeArea;
        _fitScale = math.min(
          free.width / widget.canvasWidth,
          free.height / widget.canvasHeight,
        );
        // La fenêtre a pu changer de taille : on revalide la position
        _pan = _clampPan(_pan);
        final Size scaled = _scaledCanvasSize;

        return Listener(
          onPointerSignal: _onPointerSignal,
          // Clic molette : début / suite / fin du déplacement de la vue
          // (setState : le curseur "quatre flèches" s'affiche / disparaît)
          onPointerDown: (event) {
            if (event.buttons & kMiddleMouseButton != 0) {
              setState(() => _isPanningView = true);
            }
          },
          onPointerMove: (event) {
            if (_isPanningView) _panView(event.delta);
          },
          onPointerUp: (_) => _stopPanningView(),
          onPointerCancel: (_) => _stopPanningView(),
          child: MouseRegion(
            cursor: _isPanningView
                ? SystemMouseCursors.move
                : MouseCursor.defer,
            child: ClipRect(
              child: Stack(
                children: [
                  Positioned(
                    left: _pan.dx,
                    top: _pan.dy,
                    width: scaled.width,
                    height: scaled.height,
                    // La page garde sa taille réelle (pixels de la page) ;
                    // FittedBox la réduit/agrandit à la taille affichée.
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(
                        key: _pageKey,
                        width: _canvasSize.width,
                        height: _canvasSize.height,
                        // 1 / _scale : pixels de la page pour 1 pixel écran
                        // (poignées et bordures gardent leur taille écran)
                        child: _buildPage(1 / _scale),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Barre du bas : [−] pourcentage [+] et « Page entière ».
  Widget _buildZoomBar() {
    // Les boutons zooment vers le centre de la zone d'affichage
    final Offset center = _viewportSize.center(Offset.zero);
    // Bande du bas (couleur : voir le thème) : boutons et texte en jaune
    final Color accent = AppColors.accent(context.watch<SettingsProvider>().appTheme);

    // Sur le bas de l'image des bandes
    return BandBottomBar(
      height: 56,
      child: IconTheme(
        data: IconThemeData(color: accent),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: accent),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Ex. navigation entre les pages d'une fiche
              if (widget.bottomBarLeading != null) ...[
                widget.bottomBarLeading!,
                const SizedBox(width: 32),
              ],
              IconButton(
                icon: const Icon(Icons.zoom_out),
                color: accent,
                tooltip: 'Zoom arrière',
                onPressed: _zoom > _minZoom
                    ? () => _setZoom(_zoom / _zoomStep, center)
                    : null,
              ),
              // Largeur fixe : le texte ne fait pas bouger les boutons
              SizedBox(
                width: 56,
                child: Text(
                  '${(_zoom * 100).round()} %',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.zoom_in),
                color: accent,
                tooltip: 'Zoom avant (ou Ctrl + molette)',
                onPressed: _zoom < _maxZoom
                    ? () => _setZoom(_zoom * _zoomStep, center)
                    : null,
              ),
              const SizedBox(width: 16),
              TextButton.icon(
                icon: const Icon(Icons.fit_screen),
                label: const Text('Page entière'),
                style: TextButton.styleFrom(foregroundColor: accent),
                onPressed: _zoom != 1 ? () => setState(_resetZoom) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  //////////////////////////////////////////////////////
  //                      PAGE                        //
  //////////////////////////////////////////////////////

  /// La page : fond + zones, et cible du glisser-déposer (template).
  /// Tout ici est en pixels de la page (la FittedBox réduit l'ensemble).
  /// [uiScale] : pixels de la page pour 1 pixel d'écran.
  ///
  /// Couches, de l'arrière vers l'avant :
  ///   [photos sous le fond, en lecture] → fond →
  ///   [contours des photos sous le fond, hors lecture] →
  ///   photos → textes → jauges → menus déroulants.
  /// Dans chaque type, l'ordre suit le zOrder (voir ZoneOrderService).
  Widget _buildPage(double uiScale) {
    final String pageId = widget.page.id;
    final bool isReading = widget.mode == PageCanvasMode.sheetRead;

    // Les providers peuvent encore contenir les zones de la page
    // précédente pendant le chargement : on ne garde que celles-ci.
    final List<TextZone> textZones = context
        .watch<TextZoneProvider>()
        .getTextZones()
        .where((zone) => zone.parentPage == pageId)
        .toList();
    final List<PhotoZone> photoZones = context
        .watch<PhotoZoneProvider>()
        .getPhotoZones()
        .where((zone) => zone.parentPage == pageId)
        .toList();
    final List<RatingZone> ratingZones = context
        .watch<RatingZoneProvider>()
        .getRatingZones()
        .where((zone) => zone.parentPage == pageId)
        .toList();
    final List<ChoiceZone> choiceZones = context
        .watch<ChoiceZoneProvider>()
        .getChoiceZones()
        .where((zone) => zone.parentPage == pageId)
        .toList();

    final belowPhotos = photoZones.where((zone) => zone.belowBackground);
    final abovePhotos = photoZones.where((zone) => !zone.belowBackground);

    // Décorations d'éditeur (cadres, pointillés, forme grise des photos
    // vides) : partout sauf en lecture de fiche.
    final bool decorated = !isReading;
    // Template : on déplace / redimensionne les zones.
    // Fiche en édition : on remplit les zones (texte, photo).
    // Chaque zone décide de ce qu'elle permet selon ces deux réglages.
    final bool canEditLayout = _isTemplate;
    final bool canEditContent = widget.mode == PageCanvasMode.sheetEdit;

    // La page (fond + zones) est TOUJOURS en thème clair : le texte des
    // fiches et templates s'affiche pareil, que l'appli soit en clair ou
    // en sombre. Theme change les couleurs standard (cadres, jauges…),
    // DefaultTextStyle la couleur du texte par défaut (noir au lieu de
    // blanc). Les barres et menus autour de la page suivent, eux, le thème.
    return Theme(
      data: kLightThemeData,
      child: DefaultTextStyle(
        style: kLightThemeData.textTheme.bodyMedium!,
        child: _buildPageContent(
          isReading: isReading,
          textZones: textZones,
          ratingZones: ratingZones,
          choiceZones: choiceZones,
          belowPhotos: belowPhotos,
          abovePhotos: abovePhotos,
          decorated: decorated,
          canEditLayout: canEditLayout,
          canEditContent: canEditContent,
          uiScale: uiScale,
        ),
      ),
    );
  }

  /// Contenu de la page (fond + zones), déjà calculé par [_buildPage].
  Widget _buildPageContent({
    required bool isReading,
    required List<TextZone> textZones,
    required List<RatingZone> ratingZones,
    required List<ChoiceZone> choiceZones,
    required Iterable<PhotoZone> belowPhotos,
    required Iterable<PhotoZone> abovePhotos,
    required bool decorated,
    required bool canEditLayout,
    required bool canEditContent,
    required double uiScale,
  }) {
    return DragTarget<String>(
      // Template seulement : boutons "zone de texte" et "texte fixe"
      onWillAcceptWithDetails: (details) =>
          _isTemplate &&
          (details.data == PageCanvas.textZoneDragData ||
              details.data == PageCanvas.fixedTextDragData),
      onAcceptWithDetails: (details) => _addTextZoneAt(
        details.offset,
        isLocked: details.data == PageCanvas.fixedTextDragData,
      ),
      builder: (context, candidates, rejected) {
        return Stack(
          children: [
            // Photos sous le fond : vrai rendu, en lecture uniquement
            if (isReading)
              for (final PhotoZone zone in belowPhotos)
                _buildPhotoZone(zone, uiScale, decorated: false),

            // Fond de page. Un clic sur le fond désélectionne la zone.
            Positioned.fill(
              child: GestureDetector(
                onTap: clearSelection,
                child: widget.page.backgroundPath == null
                    ? Container(color: Colors.white)
                    : Image.file(
                        File(widget.page.backgroundPath!),
                        // Fond introuvable : image « introuvable »
                        errorBuilder: imageNotFoundBuilder,
                      ),
              ),
            ),

            // Toutes les zones au-dessus du fond, dans un Stack de la taille
            // de la page.
            Positioned.fill(
                child: Stack(
                  children: [
                    // Photos sous le fond, hors lecture : contour par-dessus le
                    // fond, pour pouvoir les voir et les sélectionner
                    if (!isReading)
                      for (final PhotoZone zone in belowPhotos)
                        _buildPhotoZone(zone, uiScale, outlineOnly: true),

                    for (final PhotoZone zone in abovePhotos)
                      _buildPhotoZone(zone, uiScale, decorated: decorated),

                    for (final TextZone zone in textZones)
                      TextZoneWidget(
                        key: ValueKey(zone.id),
                        zone: zone,
                        canvasSize: _canvasSize,
                        uiScale: uiScale,
                        isSelected: zone.id == _selectedZoneId,
                        isEditing: zone.id == _editingZoneId,
                        decorated: decorated,
                        canEditLayout: canEditLayout,
                        canEditContent: canEditContent,
                        onSelect: () => _selectZone(zone.id),
                        onStartEditing: (controller) =>
                            _startEditingText(zone.id, controller),
                        onRectChanged: (rect) =>
                            _saveTextZoneRect(zone.id, rect),
                        onContentChanged: (json) =>
                            _saveTextZoneContent(zone.id, json),
                        onContextMenu: (position) =>
                            _showZoneMenu(zone.id, position),
                      ),

                    for (final RatingZone zone in ratingZones)
                      RatingZoneWidget(
                        key: ValueKey(zone.id),
                        zone: zone,
                        canvasSize: _canvasSize,
                        uiScale: uiScale,
                        isSelected: zone.id == _selectedZoneId,
                        isEditing: zone.id == _editingZoneId,
                        decorated: decorated,
                        canEditLayout: canEditLayout,
                        // Fiche en édition : clic sur une icône = valeur
                        onValueChanged: canEditContent
                            ? (value) => _saveRatingZone(zone.copyWith(currentValue: value))
                            : null,
                        onSelect: () => _selectZone(zone.id),
                        onStartIconResize: () => _startIconResize(zone.id),
                        onRectChanged: (rect) => _saveRatingZone(
                          zone.copyWith(
                            topLeftCornerX: rect.left,
                            topLeftCornerY: rect.top,
                            width: rect.width,
                            height: rect.height,
                          ),
                        ),
                        // Taille des icônes ET cadre (agrandi en hauteur
                        // si besoin), enregistrés en une fois
                        onIconSizeChanged: (change) => _saveRatingZone(
                          zone.copyWith(
                            iconSize: change.iconSize,
                            topLeftCornerX: change.frame.left,
                            topLeftCornerY: change.frame.top,
                            width: change.frame.width,
                            height: change.frame.height,
                          ),
                        ),
                        // Clic droit : menu commun (template), nombre
                        // d'icônes visibles (fiche en édition)
                        onContextMenu: (position) => _isTemplate
                            ? _showZoneMenu(zone.id, position)
                            : _chooseVisibleIcons(zone),
                      ),

                    for (final ChoiceZone zone in choiceZones)
                      ChoiceZoneWidget(
                        key: ValueKey(zone.id),
                        zone: zone,
                        canvasSize: _canvasSize,
                        uiScale: uiScale,
                        isSelected: zone.id == _selectedZoneId,
                        decorated: decorated,
                        canEditLayout: canEditLayout,
                        onSelect: () => _selectZone(zone.id),
                        onOpenOptions: () => _openChoiceOptions(zone.id),
                        onRectChanged: (rect) => _saveChoiceZoneRect(zone, rect),
                        onContextMenu: (position) => _showZoneMenu(zone.id, position),
                        // Fiche en édition : un clic ouvre la liste des choix
                        onPick: canEditContent
                            ? (position) => _pickChoice(zone, position)
                            : null,
                      ),
                  ],
                ),
            ),

            // Survol pendant un glisser : léger voile pour montrer la cible
            if (candidates.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.08),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Une zone photo ([outlineOnly] : contour seul, pour une photo sous le
  /// fond ; [decorated] false : rendu de lecture).
  Widget _buildPhotoZone(
    PhotoZone zone,
    double uiScale, {
    bool outlineOnly = false,
    bool decorated = true,
  }) {
    return PhotoZoneWidget(
      key: ValueKey(zone.id),
      zone: zone,
      canvasSize: _canvasSize,
      uiScale: uiScale,
      isSelected: zone.id == _selectedZoneId,
      outlineOnly: outlineOnly,
      decorated: decorated,
      canEditLayout: _isTemplate,
      onSelect: () => _selectZone(zone.id),
      // Fiche en édition : un clic choisit la photo
      onPickPhoto: _isSheetEdit ? () => _pickPhoto(zone) : null,
      onRectChanged: (rect) => _savePhotoZoneRect(zone.id, rect),
      // Clic droit : menu commun (template), Changer / Retirer la photo
      // (fiche en édition, s'il y a une photo), rien en lecture
      onContextMenu: _isTemplate
          ? (position) => _showZoneMenu(zone.id, position)
          : (_isSheetEdit && zone.photoPath != null)
              ? (position) => _showPhotoMenu(zone, position)
              : null,
    );
  }


  //////////////////////////////////////////////////////
  //             PHOTOS (FICHE EN ÉDITION)            //
  //////////////////////////////////////////////////////

  /// Vrai pendant le recadrage / la compression d'une photo
  bool _isProcessingPhoto = false;

  /// Choisir (ou changer) la photo d'une zone :
  /// explorateur → recadrage dans la forme de la zone → enregistrement
  /// (recadrée, compressée à 1,5× la taille de la zone).
  Future<void> _pickPhoto(PhotoZone zone) async {
    final String? shapePath = zone.shapePath;
    if (shapePath == null) return;
    final photoZoneProvider = context.read<PhotoZoneProvider>();

    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return; // annulé

    final ShapeInfo shape = await ShapeCatalog.load(shapePath);

    // Taille finale : 1,5× la taille de la zone sur la page (nette au
    // zoom courant, ~45 % plus légère qu'à 2×), limitée à 4096 px de côté
    final int targetWidth =
        math.min(4096, (zone.width * _canvasSize.width * 1.5).round());
    final int targetHeight =
        math.min(4096, (zone.height * _canvasSize.height * 1.5).round());

    if (!mounted) return;
    final CropArea? crop = await BackgroundCropDialog.show(
      context,
      imagePath: file.path,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      title: 'Recadrer la photo',
      shapeMask: shape.bytes,
    );
    if (crop == null || !mounted) return; // annulé

    setState(() => _isProcessingPhoto = true);
    await _runSafely(() => photoZoneProvider.setPhoto(
          zone.id, file.path, crop, targetWidth, targetHeight));
    if (mounted) setState(() => _isProcessingPhoto = false);
  }

  /// Clic droit sur une photo (fiche en édition) : Changer / Retirer.
  Future<void> _showPhotoMenu(PhotoZone zone, Offset position) async {
    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      items: const [
        PopupMenuItem(value: 'change', child: Text('Changer la photo')),
        PopupMenuItem(value: 'remove', child: Text('Retirer la photo')),
      ],
    );
    if (action == null || !mounted) return;
    if (action == 'change') {
      await _pickPhoto(zone);
    } else if (action == 'remove') {
      final photoZoneProvider = context.read<PhotoZoneProvider>();
      await _runSafely(() => photoZoneProvider.removePhoto(zone.id));
    }
  }

  //////////////////////////////////////////////////////
  //                    SÉLECTION                     //
  //////////////////////////////////////////////////////

  /// Sélectionne une zone. Sort du mode édition si c'était une autre zone.
  void _selectZone(String id) {
    if (!mounted) return;
    setState(() {
      if (_editingZoneId != id) {
        _editingZoneId = null;
        _editingController = null;
      }
      _selectedZoneId = id;
    });
    // Récupère le focus pour que la touche Suppr fonctionne
    _focusNode.requestFocus();
  }

  /// Désélectionne tout et sort du mode édition.
  /// Reprendre le focus retire aussi le curseur d'une zone de texte.
  void clearSelection() {
    setState(() {
      _selectedZoneId = null;
      _editingZoneId = null;
      _editingController = null;
    });
    _focusNode.requestFocus();
  }

  /// Zone de texte en édition : branche son controller sur la barre Quill.
  /// - template : après un double-clic, barre "format seul" ;
  /// - fiche : dès le clic dans la zone, barre complète (liens…).
  void _startEditingText(String id, QuillController controller) {
    setState(() {
      _selectedZoneId = id;
      _editingZoneId = id;
      _editingController = controller;
    });
  }

  /// Double-clic sur une jauge : mode "taille des icônes" (pas de barre
  /// Quill : _editingController reste null).
  void _startIconResize(String id) {
    setState(() {
      _selectedZoneId = id;
      _editingZoneId = id;
      _editingController = null;
    });
    _focusNode.requestFocus();
  }

  /// Barre d'outils de texte (image PNG, voir QuillToolbar) :
  /// - template : barre de la zone de texte ou du texte fixe ;
  /// - fiche : barre des pins (liens compris, sans image).
  /// Pas de bouton « Terminer » : pour sortir de l'édition, on clique sur
  /// la page en dehors du texte (voir clearSelection).
  Widget _buildFormatToolbar() {
    // La zone éditée est-elle un texte fixe ? (barre avec plus de boutons)
    final bool isFixedText = context
        .watch<TextZoneProvider>()
        .getTextZones()
        .any((zone) => zone.id == _editingZoneId && zone.isLocked);

    return QuillToolbar(
      controller: _editingController!,
      // Template : barre du texte fixe ou de la zone de texte ;
      // fiche : la barre des pins (liens, sans image : les fiches ont
      // leurs zones photo)
      kind: !_isTemplate
          ? TextToolbarKind.pinText
          : (isFixedText ? TextToolbarKind.fixedText : TextToolbarKind.textZone),
    );
  }

  //////////////////////////////////////////////////////
  //              MENU COMMUN DES ZONES               //
  //////////////////////////////////////////////////////

  /// Menu du clic droit, le même pour toutes les zones :
  ///   [Options… (jauge, menu déroulant)] · Avancer / Reculer d'un niveau ·
  ///   Premier plan / Arrière-plan · [Sous l'image de fond (photo)] ·
  ///   Supprimer.
  /// L'ordre ne compare la zone qu'aux zones de SON type.
  Future<void> _showZoneMenu(String id, Offset position) async {
    if (!_isTemplate) return; // menus des fiches : étape suivante

    final bool isPhoto = _isPhotoZone(id);
    final bool isRating = _isRatingZone(id);
    final PhotoZone? photo = isPhoto ? _findPhotoZone(id) : null;

    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        if (isRating || _isChoiceZone(id))
          const PopupMenuItem(value: 'options', child: Text('Options…')),
        const PopupMenuItem(value: 'duplicate', child: Text('Dupliquer   Ctrl+D')),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'forward',
          child: Text("Avancer d'un niveau"),
        ),
        const PopupMenuItem(
          value: 'backward',
          child: Text("Reculer d'un niveau"),
        ),
        const PopupMenuItem(value: 'front', child: Text('Premier plan')),
        const PopupMenuItem(value: 'back', child: Text('Arrière-plan')),
        if (photo != null) ...[
          const PopupMenuDivider(),
          // Taille et proportions de la création (annule les
          // déformations), même centre
          const PopupMenuItem(value: 'resetSize', child: Text('Proportions initiales')),
          CheckedPopupMenuItem(
            value: 'below',
            checked: photo.belowBackground,
            child: const Text("Sous l'image de fond"),
          ),
        ],
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
      ],
    );
    if (action == null || !mounted) return;

    switch (action) {
      case 'options' when _isChoiceZone(id):
        await _openChoiceOptions(id);
      case 'options':
        final RatingZone? rating = _findRatingZone(id);
        if (rating != null) await _openRatingOptions(rating);
      case 'duplicate':
        await _duplicateZone(id);
      case 'forward':
        await _moveZone(id, ZoneMove.forward);
      case 'backward':
        await _moveZone(id, ZoneMove.backward);
      case 'front':
        await _moveZone(id, ZoneMove.front);
      case 'back':
        await _moveZone(id, ZoneMove.back);
      case 'resetSize':
        await _resetPhotoZoneSize(photo!);
      case 'below':
        final photoZoneProvider = context.read<PhotoZoneProvider>();
        await _runSafely(
          () => photoZoneProvider.updatePhotoZone(
            id: id,
            belowBackground: !photo!.belowBackground,
          ),
        );
      case 'delete':
        await _deleteZone(id);
    }
  }

  // Le type d'une zone se reconnaît au début de son ID
  bool _isPhotoZone(String id) => id.startsWith('photoZone_');
  bool _isRatingZone(String id) => id.startsWith('ratingZone_');
  bool _isChoiceZone(String id) => id.startsWith('choiceZone_');

  PhotoZone? _findPhotoZone(String id) => context
      .read<PhotoZoneProvider>()
      .getPhotoZones()
      .where((zone) => zone.id == id)
      .firstOrNull;

  RatingZone? _findRatingZone(String id) => context
      .read<RatingZoneProvider>()
      .getRatingZones()
      .where((zone) => zone.id == id)
      .firstOrNull;

  /// Avance / recule une zone dans l'ordre de son type.
  Future<void> _moveZone(String id, ZoneMove move) async {
    final textZoneProvider = context.read<TextZoneProvider>();
    final photoZoneProvider = context.read<PhotoZoneProvider>();
    final ratingZoneProvider = context.read<RatingZoneProvider>();
    final choiceZoneProvider = context.read<ChoiceZoneProvider>();
    await _runSafely(() {
      if (_isPhotoZone(id)) return photoZoneProvider.moveZone(id, move);
      if (_isRatingZone(id)) return ratingZoneProvider.moveZone(id, move);
      if (_isChoiceZone(id)) return choiceZoneProvider.moveZone(id, move);
      return textZoneProvider.moveZone(id, move);
    });
  }

  /// Supprime une zone, quel que soit son type, après confirmation (clic
  /// droit et touche Suppr passent tous les deux ici).
  Future<void> _deleteZone(String id) async {
    final bool confirmed = await confirmDelete(
      context,
      title: 'Supprimer cette zone ?',
      message: 'Son contenu et ses réglages seront perdus. Cette action est irréversible.',
    );
    if (!confirmed || !mounted) return;

    final textZoneProvider = context.read<TextZoneProvider>();
    final photoZoneProvider = context.read<PhotoZoneProvider>();
    final ratingZoneProvider = context.read<RatingZoneProvider>();
    final choiceZoneProvider = context.read<ChoiceZoneProvider>();
    if (_selectedZoneId == id) clearSelection();
    await _runSafely(() {
      if (_isPhotoZone(id)) return photoZoneProvider.deletePhotoZone(id);
      if (_isRatingZone(id)) return ratingZoneProvider.deleteRatingZone(id);
      if (_isChoiceZone(id)) return choiceZoneProvider.deleteChoiceZone(id);
      return textZoneProvider.deleteTextZone(id);
    });
  }

  /// Duplique une zone, quel que soit son type : la copie apparaît
  /// légèrement décalée, au premier plan de son type, et est sélectionnée.
  Future<void> _duplicateZone(String id) async {
    final textZoneProvider = context.read<TextZoneProvider>();
    final photoZoneProvider = context.read<PhotoZoneProvider>();
    final ratingZoneProvider = context.read<RatingZoneProvider>();
    final choiceZoneProvider = context.read<ChoiceZoneProvider>();
    await _runSafely(() async {
      final String newId = _isPhotoZone(id)
          ? await photoZoneProvider.duplicateZone(id)
          : _isRatingZone(id)
              ? await ratingZoneProvider.duplicateZone(id)
              : _isChoiceZone(id)
                  ? await choiceZoneProvider.duplicateZone(id)
                  : await textZoneProvider.duplicateZone(id);
      _selectZone(newId);
    });
  }

  /// Ctrl+D : duplique la zone sélectionnée (template uniquement, pas
  /// pendant l'édition d'un texte).
  void _duplicateSelectedZone() {
    final String? id = _selectedZoneId;
    if (!_isTemplate || id == null || _editingZoneId != null) return;
    _duplicateZone(id);
  }

  /// Touche Suppr : supprime la zone sélectionnée (template uniquement).
  /// Ignorée en mode édition (on règle le style, pas la zone).
  void _deleteSelectedZone() {
    final String? id = _selectedZoneId;
    if (!_isTemplate || id == null || _editingZoneId != null) return;
    _deleteZone(id);
  }

  //////////////////////////////////////////////////////
  //                  ZONES DE TEXTE                  //
  //////////////////////////////////////////////////////

  // Deux sortes de zones de texte, distinguées par isLocked :
  // - zone de texte (isLocked = false) : placeholder, remplie dans la fiche ;
  // - texte fixe   (isLocked = true)  : contenu tapé dans la template.

  /// Taille d'une nouvelle zone de texte, en fractions de la page.
  static const double _newZoneWidth = 0.4;
  static const double _newZoneHeight = 0.15;

  /// Un texte fixe est deux fois plus petit (quelques mots en général).
  static const double _newFixedTextWidth = _newZoneWidth / 2;
  static const double _newFixedTextHeight = _newZoneHeight / 2;

  /// Clic sur un bouton de la barre : zone au centre de la page.
  Future<void> addTextZoneAtCenter({required bool isLocked}) =>
      _createTextZone(0.5, 0.5, isLocked: isLocked);

  /// Dépôt d'un bouton sur la page : crée une zone centrée sur la souris.
  /// [globalOffset] est en coordonnées écran ; globalToLocal le convertit
  /// en pixels de la page (en tenant compte du zoom).
  Future<void> _addTextZoneAt(
    Offset globalOffset, {
    required bool isLocked,
  }) async {
    final RenderBox? pageBox =
        _pageKey.currentContext?.findRenderObject() as RenderBox?;
    if (pageBox == null) return;
    final Offset local = pageBox.globalToLocal(globalOffset);

    // Centre de la zone = position de la souris, en fractions de la page
    await _createTextZone(
      local.dx / pageBox.size.width,
      local.dy / pageBox.size.height,
      isLocked: isLocked,
    );
  }

  /// Crée une zone centrée sur ([centerX], [centerY]) — en fractions de
  /// la page — en la gardant entièrement dans la page, puis la sélectionne.
  /// Le service y met le placeholder (zone de texte) ou « Texte par
  /// défaut » (texte fixe).
  Future<void> _createTextZone(
    double centerX,
    double centerY, {
    required bool isLocked,
  }) async {
    final double width = isLocked ? _newFixedTextWidth : _newZoneWidth;
    final double height = isLocked ? _newFixedTextHeight : _newZoneHeight;

    // Coin haut-gauche = centre - demi-taille, bloqué aux bords
    final double x = (centerX - width / 2).clamp(0, 1 - width);
    final double y = (centerY - height / 2).clamp(0, 1 - height);

    final textZoneProvider = context.read<TextZoneProvider>();
    await _runSafely(() async {
      final String id = await textZoneProvider.addTextZone(
        parentPage: widget.page.id,
        width: width,
        height: height,
        topLeftCornerX: x,
        topLeftCornerY: y,
        isLocked: isLocked,
      );
      _selectZone(id);
    });
  }

  /// Sauvegarde la position/taille d'une zone de texte (fractions de la page).
  Future<void> _saveTextZoneRect(String id, Rect rect) async {
    final textZoneProvider = context.read<TextZoneProvider>();
    await _runSafely(
      () => textZoneProvider.updateTextZone(
        id: id,
        topLeftCornerX: rect.left,
        topLeftCornerY: rect.top,
        width: rect.width,
        height: rect.height,
      ),
    );
  }

  /// Sauvegarde le contenu (Delta JSON) après chaque changement (lettre
  /// tapée, style…). Seule CETTE zone est écrite : les autres zones ne
  /// sont ni relues ni rechargées, et la page n'est pas redessinée (voir
  /// TextZoneProvider.saveContent).
  /// Dans la template, le contenu d'une zone de texte EST son placeholder :
  /// on enregistre les deux, pour que les fiches retrouvent son design.
  /// Si ça échoue, le provider garde le texte : nouvel essai en quittant la
  /// fiche (voir SheetScreen).
  Future<void> _saveTextZoneContent(String id, String json) async {
    final textZoneProvider = context.read<TextZoneProvider>();
    final bool isTemplatePlaceholder = _isTemplate &&
        textZoneProvider.getTextZones().any((zone) => zone.id == id && !zone.isLocked);
    try {
      await textZoneProvider.saveContent(
        id: id,
        content: json,
        placeholder: isTemplatePlaceholder ? json : null,
      );
    } catch (e) {
      if (!mounted) return;
      // On enlève le message précédent : sinon, un message par lettre tapée
      // s'ajouterait à la file
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text("Le texte n'a pas pu être enregistré. ${errorMessage(e)}"),
        ));
    }
  }

  //////////////////////////////////////////////////////
  //                   ZONES PHOTO                    //
  //////////////////////////////////////////////////////

  /// Largeur d'une nouvelle zone photo, en fraction de la page ;
  /// la hauteur découle des proportions de la forme.
  static const double _newPhotoZoneWidth = 0.3;

  /// Menu des formes → zone créée au centre de la page, aux proportions
  /// de la forme, puis sélectionnée.
  Future<void> addPhotoZone() async {
    final photoZoneProvider = context.read<PhotoZoneProvider>();

    final String? shapePath = await ShapePickerDialog.show(context);
    if (shapePath == null) return; // annulé

    await _runSafely(() async {
      final ShapeInfo shape = await ShapeCatalog.load(shapePath);

      // Taille initiale, en fractions de la page ; zone centrée
      final Size initial = _initialPhotoZoneSize(shape);
      final double width = initial.width;
      final double height = initial.height;
      final String id = await photoZoneProvider.addPhotoZone(
        parentPage: widget.page.id,
        shapePath: shapePath,
        width: width,
        height: height,
        topLeftCornerX: (1 - width) / 2,
        topLeftCornerY: (1 - height) / 2,
      );
      _selectZone(id);
    });
  }

  /// Taille INITIALE d'une zone photo (à sa création), en fractions de la
  /// page : 30 % de la largeur de page, hauteur selon les proportions de
  /// la forme ; réduite si elle dépasse 60 % de la hauteur de page.
  Size _initialPhotoZoneSize(ShapeInfo shape) {
    final double pageW = _canvasSize.width;
    final double pageH = _canvasSize.height;
    // Calcul en pixels (les proportions de la forme sont en pixels)
    double widthPx = _newPhotoZoneWidth * pageW;
    double heightPx = widthPx / shape.aspectRatio;
    if (heightPx > 0.6 * pageH) {
      heightPx = 0.6 * pageH;
      widthPx = heightPx * shape.aspectRatio;
    }
    return Size(widthPx / pageW, heightPx / pageH);
  }

  /// Clic droit → « Proportions initiales » : la zone reprend sa taille
  /// et ses proportions de création (plus de déformation). Son CENTRE ne
  /// bouge pas, sauf s'il faut la décaler pour qu'elle reste dans la page.
  Future<void> _resetPhotoZoneSize(PhotoZone zone) async {
    final String? shapePath = zone.shapePath;
    if (shapePath == null) return;
    await _runSafely(() async {
      final ShapeInfo shape = await ShapeCatalog.load(shapePath);
      final Size size = _initialPhotoZoneSize(shape);
      // Centre actuel (fractions de la page)
      final double centerX = zone.topLeftCornerX + zone.width / 2;
      final double centerY = zone.topLeftCornerY + zone.height / 2;
      // Nouveau coin haut-gauche, gardé dans la page (0 → 1 - taille)
      final double left = (centerX - size.width / 2).clamp(0, 1 - size.width);
      final double top = (centerY - size.height / 2).clamp(0, 1 - size.height);
      await _savePhotoZoneRect(zone.id, Rect.fromLTWH(left, top, size.width, size.height));
    });
  }

  /// Sauvegarde la position/taille d'une zone photo (fractions de la page).
  Future<void> _savePhotoZoneRect(String id, Rect rect) async {
    final photoZoneProvider = context.read<PhotoZoneProvider>();
    await _runSafely(
      () => photoZoneProvider.updatePhotoZone(
        id: id,
        topLeftCornerX: rect.left,
        topLeftCornerY: rect.top,
        width: rect.width,
        height: rect.height,
      ),
    );
  }

  //////////////////////////////////////////////////////
  //                     JAUGES                       //
  //////////////////////////////////////////////////////

  /// Réglages d'une nouvelle jauge.
  static const int _newRatingCount = 5;

  /// Largeur d'une icône, en fraction de la largeur de la page.
  static const double _newRatingIconWidth = 0.06;

  /// Menu des jauges → jauge créée au centre de la page, sur une ligne,
  /// avec un peu d'espace entre les icônes, puis sélectionnée.
  Future<void> addRatingZone() async {
    final ratingZoneProvider = context.read<RatingZoneProvider>();

    final String? ratingId = await RatingPickerDialog.show(context);
    if (ratingId == null) return; // annulé

    await _runSafely(() async {
      final RatingImages images = await RatingImages.load(ratingId);
      final double pageW = _canvasSize.width;
      final double pageH = _canvasSize.height;

      // Icône et cadre en pixels : cadre minimal + 30 % d'espace en largeur
      final double iconW = _newRatingIconWidth * pageW;
      final Size icon = Size(iconW, iconW / images.aspectRatio);
      final Size minFrame = RatingGeometry.minFrameSize(
        layout: RatingLayout.line,
        count: _newRatingCount,
        rowCount: 2,
        icon: icon,
      );
      final double frameW = math.min(minFrame.width * 1.3, pageW);
      final double frameH = math.min(minFrame.height, pageH);

      final String id = await ratingZoneProvider.addRatingZone(
        RatingZone(
          id: '', // calculé par le service
          parentPage: widget.page.id,
          ratingId: ratingId,
          width: frameW / pageW,
          height: frameH / pageH,
          iconSize: iconW / pageW,
          topLeftCornerX: (1 - frameW / pageW) / 2,
          topLeftCornerY: (1 - frameH / pageH) / 2,
          currentValue: 0,
          maxValue: _newRatingCount,
          layout: RatingLayout.line,
          rowCount: 2,
          showEmpty: true,
          zOrder: 0, // calculé par le service
        ),
      );
      _selectZone(id);
    });
  }

  /// Fiche en édition, clic droit sur une jauge : une seule fenêtre pour
  /// - combien d'icônes afficher (pleines et vides comprises). Les autres
  ///   sont masquées, sans que les icônes affichées changent de place ; la
  ///   valeur est plafonnée ;
  /// - les couleurs, si la jauge est à colorier.
  Future<void> _chooseVisibleIcons(RatingZone zone) async {
    // La jauge est-elle à colorier ? (images en cache, lecture immédiate)
    final RatingImages images = await RatingImages.load(zone.ratingId);
    if (!mounted) return;

    final SheetRatingOptions? options = await SheetRatingOptionsDialog.show(
      context,
      initial: (visibleCount: zone.visibleIcons, colors: ratingColorsOf(zone)),
      maxCount: zone.maxValue,
      tintable: images.rating.isTintable,
    );
    if (options == null) return; // annulé
    await _saveRatingZone(zone.copyWith(
      visibleCount: options.visibleCount,
      currentValue: math.min(zone.currentValue, options.visibleCount),
      fillColor: options.colors.fill.toARGB32(),
      outlineColor: options.colors.outline.toARGB32(),
      emptyColor: options.colors.empty.toARGB32(),
    ));
  }

  /// Enregistre une jauge modifiée (position, taille, options).
  Future<void> _saveRatingZone(RatingZone zone) async {
    final ratingZoneProvider = context.read<RatingZoneProvider>();
    await _runSafely(() => ratingZoneProvider.updateRatingZone(zone));
  }

  /// Options… : applique les nouvelles options, puis s'assure que les
  /// icônes ne se superposent pas :
  /// 1. le cadre grandit si besoin (sans sortir de la page) ;
  /// 2. si la page est trop petite, ce sont les icônes qui rétrécissent.
  Future<void> _openRatingOptions(RatingZone zone) async {
    // Images de la jauge : savoir si elle est à colorier (et ses
    // proportions, plus bas). Déjà en cache : lecture immédiate.
    final RatingImages images = await RatingImages.load(zone.ratingId);
    if (!mounted) return;

    final RatingOptions? options = await RatingOptionsDialog.show(
      context,
      (
        count: zone.maxValue,
        value: zone.currentValue,
        showEmpty: zone.showEmpty,
        layout: zone.layout,
        rowCount: zone.rowCount,
        colors: ratingColorsOf(zone),
      ),
      tintable: images.rating.isTintable,
    );
    if (options == null) return; // annulé

    await _runSafely(() async {
      final double pageW = _canvasSize.width;
      final double pageH = _canvasSize.height;

      // Icône et cadre actuels, en pixels
      double iconW = zone.iconSize * pageW;
      final Size minFrame = RatingGeometry.minFrameSize(
        layout: options.layout,
        count: options.count,
        rowCount: options.rowCount,
        icon: Size(iconW, iconW / images.aspectRatio),
      );

      // 1. Cadre agrandi jusqu'au minimum, limité à la page
      final double frameW = math.min(
        math.max(zone.width * pageW, minFrame.width),
        pageW,
      );
      final double frameH = math.min(
        math.max(zone.height * pageH, minFrame.height),
        pageH,
      );

      // 2. Icônes réduites si le cadre (limité par la page) est trop petit
      iconW = math.min(
        iconW,
        RatingGeometry.maxIconWidth(
          layout: options.layout,
          count: options.count,
          rowCount: options.rowCount,
          frame: Size(frameW, frameH),
          iconAspectRatio: images.aspectRatio,
        ),
      );

      // Le cadre agrandi ne doit pas déborder : on le recule si besoin
      final double left = math.min(zone.topLeftCornerX * pageW, pageW - frameW);
      final double top = math.min(zone.topLeftCornerY * pageH, pageH - frameH);

      await _saveRatingZone(
        zone.copyWith(
          maxValue: options.count,
          currentValue: options.value,
          showEmpty: options.showEmpty,
          layout: options.layout,
          rowCount: options.rowCount,
          iconSize: iconW / pageW,
          width: frameW / pageW,
          height: frameH / pageH,
          topLeftCornerX: left / pageW,
          topLeftCornerY: top / pageH,
          fillColor: options.colors.fill.toARGB32(),
          outlineColor: options.colors.outline.toARGB32(),
          emptyColor: options.colors.empty.toARGB32(),
        ),
      );
    });
  }

  //////////////////////////////////////////////////////
  //                MENUS DÉROULANTS                  //
  //////////////////////////////////////////////////////

  /// Taille d'un nouveau menu déroulant, en fractions de la page.
  static const double _newChoiceZoneWidth = 0.25;
  static const double _newChoiceZoneHeight = 0.08;

  /// Bouton de la barre : menu déroulant créé au centre de la page, puis
  /// ses options s'ouvrent pour ajouter ses choix.
  Future<void> addChoiceZone() async {
    final choiceZoneProvider = context.read<ChoiceZoneProvider>();
    await _runSafely(() async {
      final String id = await choiceZoneProvider.addChoiceZone(
        ChoiceZone(
          id: '', // calculé par le service
          parentPage: widget.page.id,
          width: _newChoiceZoneWidth,
          height: _newChoiceZoneHeight,
          topLeftCornerX: (1 - _newChoiceZoneWidth) / 2,
          topLeftCornerY: (1 - _newChoiceZoneHeight) / 2,
          zOrder: 0, // calculé par le service
        ),
      );
      _selectZone(id);
      await _openChoiceOptions(id);
    });
  }

  /// Options… (ou double-clic) : choix, taille et couleur du texte.
  Future<void> _openChoiceOptions(String id) async {
    if (!mounted) return;
    await ChoiceZoneOptionsDialog.show(context, id);
  }

  /// Sauvegarde la position/taille d'un menu déroulant (fractions).
  Future<void> _saveChoiceZoneRect(ChoiceZone zone, Rect rect) async {
    final choiceZoneProvider = context.read<ChoiceZoneProvider>();
    await _runSafely(
      () => choiceZoneProvider.updateChoiceZone(
        zone.copyWith(
          topLeftCornerX: rect.left,
          topLeftCornerY: rect.top,
          width: rect.width,
          height: rect.height,
        ),
      ),
    );
  }

  /// Fiche en édition, clic sur un menu déroulant : la liste de ses choix
  /// s'ouvre sous la souris ; « — » vide la zone. Enregistré tout de suite.
  Future<void> _pickChoice(ChoiceZone zone, Offset position) async {
    final choiceZoneProvider = context.read<ChoiceZoneProvider>();
    final String? choiceId = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      initialValue: zone.selectedChoice?.id ?? '', // choix actuel surligné
      items: [
        const PopupMenuItem(value: '', child: Text('—')),
        for (final ZoneChoice choice in zone.choices)
          PopupMenuItem(value: choice.id, child: _buildChoiceMenuRow(choice)),
      ],
    );
    if (choiceId == null) return; // clic à côté : rien ne change
    await _runSafely(
      () => choiceZoneProvider.selectChoice(zone.id, choiceId.isEmpty ? null : choiceId),
    );
  }

  /// Une ligne de la liste : l'image (48 px) au-dessus du texte, comme
  /// dans les rubriques.
  Widget _buildChoiceMenuRow(ZoneChoice choice) {
    final String? image = choice.imagePath;
    final String? label = choice.label;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image != null)
            SizedBox(
              width: 48,
              height: 48,
              child: Image.file(File(image), fit: BoxFit.cover, errorBuilder: imageNotFoundBuilder),
            ),
          if (label != null) Text(label),
        ],
      ),
    );
  }

  //////////////////////////////////////////////////////
  //                     OUTILS                       //
  //////////////////////////////////////////////////////

  /// Exécute une action et affiche l'erreur éventuelle dans une SnackBar.
  Future<void> _runSafely(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showErrorMessage(context, e);
    }
  }
}
