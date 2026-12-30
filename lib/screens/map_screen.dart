import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/map_pin.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';
import 'package:mythopolis/screens/widgets/object_menu.dart';
import 'package:mythopolis/screens/widgets/pin_widgets.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                   WIDGET PRINCIPAL               //
//////////////////////////////////////////////////////

/// Écran d'une carte, en lecture ou en édition (un bouton pour basculer,
/// comme les fiches). Tout est enregistré IMMÉDIATEMENT.
///
/// Dans les deux modes, zoom et déplacement comme pour les fiches :
/// Ctrl + molette = zoom vers la souris, molette = défilement vertical,
/// Maj + molette = défilement horizontal, clic molette maintenu = déplacer
/// la vue, barre de zoom en bas. En plus, sur une carte zoomée : glisser
/// avec le clic gauche (à côté des pins) déplace la vue.
/// Les pins gardent la même taille à l'écran quel que soit le zoom et
/// restent collés à leur endroit de la carte.
///
/// - édition : « Ajouter un pin » puis clic sur la carte ; glisser un pin
///   le déplace ; clic sur un pin = Modifier le texte / Apparence /
///   Supprimer ; on peut aussi changer l'image de la carte.
/// - lecture : survol d'un pin = son nom ; clic = bulle avec son texte ;
///   clic droit = le même menu qu'en édition.
///
/// Les pins sont gérés ici directement avec MapService (ils ne servent
/// qu'à cet écran).
class MapScreen extends StatefulWidget {
  final MapModel map;
  /// true : ouverture directe en édition (carte tout juste créée).
  final bool startInEditMode;

  const MapScreen({super.key, required this.map, this.startInEditMode = false});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapService _service = MapService();

  late MapModel _map = widget.map;
  List<MapPin> _pins = [];
  late bool _isEditing = widget.startInEditMode;

  /// Mode « Ajouter un pin » : le prochain clic sur la carte pose un pin.
  bool _addingPin = false;

  /// Lecture : pin dont la bulle est ouverte (null = aucune).
  String? _openPinId;

  /// Traitement en cours (changement d'image) : barre de progression.
  bool _busy = false;

  /// Calque des pins : sert à convertir la position de la souris
  /// (coordonnées de l'écran) en coordonnées de ce calque.
  final GlobalKey _pinLayerKey = GlobalKey();

  /// Pendant le glissement d'un pin : écart entre la souris et le point
  /// désigné par le pin (pour que le pin ne « saute » pas sous la souris).
  Offset _dragGrabOffset = Offset.zero;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // Ouverture = « dernière modification » (tri des dossiers)
    LastModified.touch('maps', widget.map.id);
    _loadPins();
  }

  Future<void> _loadPins() async {
    final List<MapPin> pins = await _service.getPins(_map.id);
    if (mounted) setState(() => _pins = pins);
  }


  //////////////////////////////////////////////////////
  //                     CALCULS                      //
  //////////////////////////////////////////////////////

  double get _imageWidth => _map.imageWidth.toDouble();
  double get _imageHeight => _map.imageHeight.toDouble();

  /// Position À L'ÉCRAN (dans la zone d'affichage) du point désigné par
  /// un pin.
  Offset _toScreen(MapPin pin) =>
      _pan + Offset(pin.x * _imageWidth, pin.y * _imageHeight) * _scale;

  /// Point de la zone d'affichage → point de l'image (en pixels de l'image).
  Offset _toImage(Offset screenPoint) => (screenPoint - _pan) / _scale;


  //////////////////////////////////////////////////////
  //                      ZOOM                        //
  //////////////////////////////////////////////////////

  // Même principe que les fiches (PageCanvas) :
  // la carte est dessinée à l'échelle  fitScale × _zoom
  //   - fitScale : échelle où la carte entière tient dans la zone (= 100 %) ;
  //   - _zoom    : de 1 (100 %) à 5 (500 %).
  // _pan est la position du coin haut-gauche de la carte dans la zone
  // d'affichage (pixels écran). Quand la carte est plus petite que la zone
  // dans une direction, elle y est CENTRÉE ; sinon on peut la déplacer,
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

  // Vrai pendant un déplacement de la vue (clic gauche ou clic molette)
  bool _isPanningView = false;

  /// Peut-on déplacer la vue ? Non à 100 % : la carte est entière.
  bool get _canPan => _zoom > _minZoom;

  /// Échelle réelle : pixels écran par pixel de l'image.
  double get _scale => _fitScale * _zoom;

  /// Corrige une position de carte : centrée si elle tient dans la zone,
  /// sinon gardée sans vide sur les bords.
  Offset _clampPan(Offset pan) {
    double clampAxis(double value, double mapLength, double viewLength) {
      if (mapLength <= viewLength) {
        return (viewLength - mapLength) / 2; // centrée
      }
      return value.clamp(viewLength - mapLength, 0.0);
    }

    return Offset(
      clampAxis(pan.dx, _imageWidth * _scale, _viewportSize.width),
      clampAxis(pan.dy, _imageHeight * _scale, _viewportSize.height),
    );
  }

  /// Change le zoom en gardant fixe le point de la carte situé sous
  /// [focal] (la souris, ou le centre de la zone pour les boutons).
  void _setZoom(double newZoom, Offset focal) {
    newZoom = newZoom.clamp(_minZoom, _maxZoom);
    // Point de la carte actuellement sous le focal…
    final Offset imagePoint = _toImage(focal);
    setState(() {
      _zoom = newZoom;
      // …qui doit y rester après le zoom
      _pan = _clampPan(focal - imagePoint * _scale);
    });
  }

  /// Déplace la vue de [delta] pixels écran.
  void _panView(Offset delta) {
    setState(() => _pan = _clampPan(_pan + delta));
  }

  /// Fin du déplacement de la vue.
  void _stopPanningView() {
    if (_isPanningView) setState(() => _isPanningView = false);
  }

  /// Retour à la carte entière (100 %, centrée).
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

  /// Barre du bas : [−] pourcentage [+] et « Carte entière ».
  Widget _buildZoomBar() {
    // Les boutons zooment vers le centre de la zone d'affichage
    final Offset center = _viewportSize.center(Offset.zero);
    // Bande du bas (couleur : voir le thème) : boutons et texte en jaune
    final Color accent = AppColors.accent(context.watch<SettingsProvider>().appTheme);

    // Sur le bas de l'image des bandes
    return BandBottomBar(
      height: 56,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(Icons.zoom_out),
            color: accent,
            tooltip: 'Zoom arrière',
            onPressed: _zoom > _minZoom ? () => _setZoom(_zoom / _zoomStep, center) : null,
          ),
          // Largeur fixe : le texte ne fait pas bouger les boutons
          SizedBox(
            width: 56,
            child: Text(
              '${(_zoom * 100).round()} %',
              textAlign: TextAlign.center,
              style: TextStyle(color: accent),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            color: accent,
            tooltip: 'Zoom avant (ou Ctrl + molette)',
            onPressed: _zoom < _maxZoom ? () => _setZoom(_zoom * _zoomStep, center) : null,
          ),
          const SizedBox(width: 16),
          TextButton.icon(
            icon: const Icon(Icons.fit_screen),
            label: const Text('Carte entière'),
            style: TextButton.styleFrom(foregroundColor: accent),
            onPressed: _zoom != 1 ? () => setState(_resetZoom) : null,
          ),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  /// Lecture ↔ édition (bouton ou Ctrl+E).
  void _toggleEditing() => setState(() {
        _isEditing = !_isEditing;
        _addingPin = false;
        _openPinId = null;
      });

  @override
  Widget build(BuildContext context) {
    return AppShortcuts(
      onToggleEdit: _isLocked ? null : _toggleEditing,
      child: _buildScreen(),
    );
  }

  /// Carte du tutoriel : lecture seule, sans crayon.
  bool get _isLocked => isTutorialId(widget.map.id);

  Widget _buildScreen() {
    return Scaffold(
      appBar: AppBar(
        leading: const QuietBackButton(), // retour sans infobulle
        title: OrnateTitle(_map.name), // nom orné (point + trait)
        flexibleSpace: const BandBackground(), // haut de l'image des bandes
        actions: [
          if (_isEditing) ...[
            IconButton(
              icon: const Icon(Icons.add_location_alt),
              tooltip: 'Ajouter une épingle',
              isSelected: _addingPin,
              onPressed: () => setState(() => _addingPin = !_addingPin),
            ),
            IconButton(
              icon: const Icon(Icons.image),
              tooltip: "Changer l'image",
              onPressed: _busy ? null : _changeImage,
            ),
          ],
          // Bascule lecture ↔ édition
          if (!_isLocked)
            IconButton(
              icon: Icon(_isEditing ? Icons.remove_red_eye_rounded : Icons.edit),
              tooltip: _isEditing ? 'Lecture (Ctrl+E)' : 'Modifier (Ctrl+E)',
              onPressed: _toggleEditing,
            ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final Size viewport = constraints.biggest;
          _viewportSize = viewport;
          // 100 % = la carte entière tient dans la zone
          _fitScale = math.min(
            viewport.width / _imageWidth,
            viewport.height / _imageHeight,
          );
          // La fenêtre (ou l'image) a pu changer : on revalide la position
          _pan = _clampPan(_pan);

          // Listener (et non GestureDetector) pour la molette et le clic
          // molette : pas de concurrence avec les clics gauches des pins.
          return Listener(
            onPointerSignal: _onPointerSignal,
            // Clic molette : début / suite / fin du déplacement de la vue
            onPointerDown: (event) {
              if (event.buttons & kMiddleMouseButton != 0) {
                setState(() => _isPanningView = true);
              }
            },
            onPointerMove: (event) {
              // (Clic molette seulement : le clic gauche est géré par le
              // GestureDetector de la carte, plus bas)
              if (_isPanningView && event.buttons & kMiddleMouseButton != 0) {
                _panView(event.delta);
              }
            },
            onPointerUp: (_) => _stopPanningView(),
            onPointerCancel: (_) => _stopPanningView(),
            child: ClipRect(
              child: Stack(
                key: _pinLayerKey,
                children: [
                  // ── La carte, à l'échelle et à la position actuelles ──
                  Positioned(
                    left: _pan.dx,
                    top: _pan.dy,
                    width: _imageWidth * _scale,
                    height: _imageHeight * _scale,
                    child: Image.file(
                      File(_map.imagePath),
                      fit: BoxFit.fill,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.medium,
                      // Image de la carte introuvable : image « introuvable »
                      // à la place (les pins restent utilisables)
                      errorBuilder: imageNotFoundBuilder,
                    ),
                  ),

                  // ── Clics sur la carte (toute la zone, sous les pins) ──
                  // Un clic : voir _onMapTap ; glisser : déplace la vue. Un
                  // pin est au-dessus : le glisser ne déplace que lui.
                  Positioned.fill(
                    child: MouseRegion(
                      cursor: _mapCursor,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (details) => _onMapTap(details.localPosition),
                        onPanStart: (_) {
                          if (_canPan) setState(() => _isPanningView = true);
                        },
                        onPanUpdate: (details) => _panView(details.delta),
                        onPanEnd: (_) => _stopPanningView(),
                        onPanCancel: _stopPanningView,
                      ),
                    ),
                  ),

                  // ── Pins (taille fixe) et bulle ──
                  for (final MapPin pin in _pins) _buildPin(pin),
                  if (!_isEditing && _openPinId != null) ?_buildBubble(viewport),

                  // ── Consigne du mode « Ajouter un pin » ──
                  if (_addingPin) _buildAddingHint(),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: _buildZoomBar(),
    );
  }

  /// La souris au-dessus de la carte (les pins ont la leur) : quatre flèches
  /// pendant qu'on déplace la vue, croix pour poser un pin, quatre flèches
  /// aussi si la carte est zoomée (on peut la glisser), flèche normale sinon.
  /// (Pas de main ouverte / fermée : grab et grabbing n'existent pas sous
  /// Windows, la souris y garderait sa flèche normale.)
  MouseCursor get _mapCursor {
    if (_isPanningView) return SystemMouseCursors.move;
    if (_addingPin) return SystemMouseCursors.precise;
    return _canPan ? SystemMouseCursors.move : MouseCursor.defer;
  }

  /// Un pin : son point désigné (milieu du bas de l'icône, ou son centre
  /// pour une icône globale) est placé sur sa position dans la carte.
  Widget _buildPin(MapPin pin) {
    final double size = pin.size.pixels;

    return Positioned.fromRect(
      rect: PinIcon.rectAt(_toScreen(pin), pin),
      child: Tooltip(
        message: pin.name, // nom au survol
        child: MouseRegion(
          cursor: _isEditing ? SystemMouseCursors.move : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (_) => _isEditing ? _showPinMenu(pin) : _toggleBubble(pin),
            // Clic droit = le menu, en lecture aussi (pas sur la carte du
            // tutoriel : elle ne se modifie pas)
            onSecondaryTapUp: _isLocked ? null : (_) => _showPinMenu(pin),
            // Glisser = déplacer (édition seulement)
            onPanStart: _isEditing ? (details) => _startDragPin(pin, details.globalPosition) : null,
            onPanUpdate: _isEditing ? (details) => _dragPin(pin, details.globalPosition) : null,
            onPanEnd: _isEditing ? (_) => _savePin(pin) : null,
            child: PinIcon(style: pin.iconStyle, size: size),
          ),
        ),
      ),
    );
  }

  /// Bulle du pin ouvert : à droite du pin (à gauche s'il n'y a pas la
  /// place), toujours entièrement à l'écran. Null si le pin n'existe plus.
  Widget? _buildBubble(Size viewport) {
    final MapPin? pin = _pins.where((p) => p.id == _openPinId).firstOrNull;
    if (pin == null) return null;

    const double width = 300;
    const double margin = 8;
    final double maxHeight = math.max(80, math.min(320, viewport.height - 2 * margin));
    final Rect pinRect = PinIcon.rectAt(_toScreen(pin), pin);

    double left = pinRect.right + margin;
    if (left + width > viewport.width - margin) {
      left = pinRect.left - margin - width;
    }
    left = left.clamp(margin, math.max(margin, viewport.width - width - margin));
    final double top =
        pinRect.top.clamp(margin, math.max(margin, viewport.height - maxHeight - margin));

    return Positioned(
      left: left,
      top: top,
      // Clé = id du pin : changer de pin rejoue l'animation de déroulé
      child: PinBubble(key: ValueKey(pin.id), pin: pin, width: width, maxHeight: maxHeight),
    );
  }

  /// Bandeau en haut : « Cliquez sur la carte… » + Annuler.
  Widget _buildAddingHint() {
    return Positioned(
      top: 12,
      left: 0,
      right: 0,
      child: Center(
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Cliquez sur la carte pour poser l\'épingle'),
                TextButton(
                  onPressed: () => setState(() => _addingPin = false),
                  child: const Text('Annuler'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                ACTIONS SUR LA CARTE              //
  //////////////////////////////////////////////////////

  /// Clic dans la zone d'affichage ([position] en pixels écran) :
  /// - mode « Ajouter un pin » : pose un pin ici (si le clic est bien
  ///   sur la carte, pas dans les bandes vides autour) ;
  /// - lecture : ferme la bulle ouverte.
  void _onMapTap(Offset position) {
    if (_addingPin) {
      final Offset point = _toImage(position);
      final double x = point.dx / _imageWidth;
      final double y = point.dy / _imageHeight;
      if (x < 0 || x > 1 || y < 0 || y > 1) return; // hors de la carte
      _addPinAt(x, y);
    } else if (_openPinId != null) {
      setState(() => _openPinId = null);
    }
  }

  /// Change l'image de la carte. Les pins restent au même endroit
  /// relatif ; la carte est recadrée pour tenir à l'écran.
  Future<void> _changeImage() async {
    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _service.changeImage(_map.id, file.path);
      final MapModel fresh = await _service.loadMap(_map.id);
      if (!mounted) return;
      setState(() {
        _map = fresh;
        _resetZoom(); // nouvelles dimensions : carte entière
      });
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  //////////////////////////////////////////////////////
  //                ACTIONS SUR LES PINS              //
  //////////////////////////////////////////////////////

  /// Pose un pin en ([x], [y]) (fractions de l'image) après avoir demandé
  /// son nom et son texte. Annuler = pas de pin.
  Future<void> _addPinAt(double x, double y) async {
    setState(() => _addingPin = false);
    final PinText? text = await PinTextDialog.show(context, title: 'Nouvelle épingle');
    if (text == null) return;
    try {
      final MapPin pin = await _service.createPin(
        mapId: _map.id,
        x: x,
        y: y,
        name: text.name,
        content: text.content,
      );
      if (mounted) setState(() => _pins.add(pin));
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Position de la souris ([globalPosition], coordonnées de l'écran)
  /// dans le calque des pins. Null si le calque n'est pas affiché.
  Offset? _toPinLayer(Offset globalPosition) {
    final RenderObject? layer = _pinLayerKey.currentContext?.findRenderObject();
    if (layer is! RenderBox) return null;
    return layer.globalToLocal(globalPosition);
  }

  /// Début du glissement : on mémorise où la souris a attrapé le pin
  /// (par rapport à son point désigné).
  void _startDragPin(MapPin pin, Offset globalPosition) {
    final Offset? mouse = _toPinLayer(globalPosition);
    if (mouse == null) return;
    _dragGrabOffset = mouse - _toScreen(pin);
  }

  /// Glissement : le pin suit EXACTEMENT la souris. La position de la
  /// souris est ramenée dans l'image (en enlevant zoom et déplacement),
  /// puis convertie en fraction. Enregistré au lâcher (_savePin).
  void _dragPin(MapPin pin, Offset globalPosition) {
    final Offset? mouse = _toPinLayer(globalPosition);
    if (mouse == null) return;
    // Point voulu à l'écran → point dans l'image
    final Offset imagePoint = _toImage(mouse - _dragGrabOffset);
    setState(() {
      pin.x = (imagePoint.dx / _imageWidth).clamp(0.0, 1.0);
      pin.y = (imagePoint.dy / _imageHeight).clamp(0.0, 1.0);
    });
  }

  /// Enregistre un pin (après déplacement, texte ou apparence modifiés).
  Future<void> _savePin(MapPin pin) async {
    try {
      await _service.updatePin(pin);
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Lecture : ouvre la bulle du pin (ou la ferme si elle l'était déjà).
  void _toggleBubble(MapPin pin) {
    setState(() => _openPinId = _openPinId == pin.id ? null : pin.id);
  }

  /// Menu d'un pin (clic droit, ou clic gauche en édition), le MÊME que le
  /// clic droit sur un dossier (voir object_menu.dart) : l'écran s'assombrit
  /// sauf le pin, et le menu (bord doré, fond sombre) s'ouvre à côté du pin.
  void _showPinMenu(MapPin pin) {
    // Lecture : la bulle ouverte se ferme, seul le menu reste
    if (_openPinId != null) setState(() => _openPinId = null);

    // Où est le pin à l'écran : sa place dans le calque des pins
    // (voir _buildPin), convertie en coordonnées de l'écran
    final RenderObject? layer = _pinLayerKey.currentContext?.findRenderObject();
    if (layer is! RenderBox) return;
    final double size = pin.size.pixels;
    final Rect inLayer = PinIcon.rectAt(_toScreen(pin), pin);
    final Rect pinRect = layer.localToGlobal(inLayer.topLeft) & inLayer.size;

    showObjectMenu(
      context,
      iconRect: pinRect,
      // Le pin, redessiné par-dessus l'ombre (éclairé)
      noteIcon: PinIcon(style: pin.iconStyle, size: size),
      // Un clic ferme le menu puis lance l'action
      actions: [
        (icon: Icons.edit, label: 'Modifier le texte', onTap: () => _editPinText(pin)),
        (icon: Icons.palette, label: 'Apparence', onTap: () => _editPinAppearance(pin)),
        (icon: Icons.delete, label: 'Supprimer', onTap: () => _deletePin(pin)),
      ],
    );
  }

  /// Modifier le nom et le texte d'un pin.
  Future<void> _editPinText(MapPin pin) async {
    final PinText? text = await PinTextDialog.show(
      context,
      title: 'Modifier l\'épingle',
      initialName: pin.name,
      initialContent: pin.content,
    );
    if (text == null) return;
    setState(() {
      pin.name = text.name;
      pin.content = text.content;
    });
    await _savePin(pin);
  }

  /// Changer le design, les couleurs et la taille d'un pin.
  Future<void> _editPinAppearance(MapPin pin) async {
    final PinAppearance? look = await PinAppearanceDialog.show(context, pin);
    if (look == null) return;
    setState(() {
      pin.iconDesign = look.style.design;
      pin.iconColors = look.style.colors;
      pin.size = look.size;
    });
    await _savePin(pin);
  }

  /// Supprimer un pin (après confirmation).
  Future<void> _deletePin(MapPin pin) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text('Supprimer l\'épingle « ${pin.name} » ?'),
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
    try {
      await _service.deletePin(pin.id);
      if (mounted) setState(() => _pins.remove(pin));
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  /// Affiche une erreur en bas de l'écran.
  void _showError(Object error) => showErrorMessage(context, error);
}
