import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//          GROUPE DE BOUTONS RONDS (BAS DROIT)     //
//////////////////////////////////////////////////////

/// Les 4 boutons du groupe (pour savoir lequel est survolé / appuyé).
enum _ClusterButton { settings, add, search, back }

/// Le groupe de boutons ronds en bas à droite de l'accueil et des
/// dossiers. Les images, du DESSOUS vers le DESSUS :
/// 1. settings.png : le bouton paramètres (vu à travers le trou de
///    big_button) ;
/// 2. big_button.png : le décor (il dessine aussi une flèche violette,
///    visible seule à l'accueil, où il n'y a pas de retour) ;
/// 3. add.png, search.png (ou search_close.png quand la recherche est
///    ouverte), et return.png (seulement dans les dossiers).
///
/// Les images font 768 × 768 et sont DÉJÀ placées les unes par rapport
/// aux autres : il suffit de les superposer, à la même taille.
/// Chaque bouton ne réagit que dans SON cercle (zone mesurée sur son
/// image), pas sur tout le carré.
///
/// Effets : au survol, le bouton s'ÉCLAIRCIT ; pendant l'appui, il
/// s'ASSOMBRIT. L'effet est appliqué sur l'image du bouton elle-même :
/// pour settings, il reste donc SOUS big_button.
class ButtonCluster extends StatefulWidget {
  /// Taille du groupe à l'écran (le carré 768 × 768 réduit). Choisie pour
  /// que la largeur du DESSIN reste celle de l'ancien groupe (≈ 170 px).
  static const double size = 266;
  /// Écart entre le dessin et les bords droit et bas de l'écran (plus
  /// grand = groupe plus en haut à gauche).
  static const double cornerGap = 20;
  /// Taille des images.
  static const double _imageSize = 768;

  /// Partie dessinée du groupe (big_button), en pixels de l'image :
  /// x 126 → 612, y 216 → 664. Autour, l'image est transparente.
  static const Rect drawnArea = Rect.fromLTRB(126, 216, 612, 664);

  /// Décalage du carré par rapport aux bords droit et bas de l'écran,
  /// pour que le DESSIN (et non le carré transparent) soit calé dans le
  /// coin, à [cornerGap] près. Négatif : la marge transparente du carré
  /// sort de l'écran, ce qui ne se voit pas.
  static double get rightOffset => cornerGap - (_imageSize - drawnArea.right) * size / _imageSize;
  static double get bottomOffset => cornerGap - (_imageSize - drawnArea.bottom) * size / _imageSize;

  /// Hauteur occupée par le groupe depuis le bas de l'écran (pour laisser
  /// de la place sous la grille).
  static double get occupiedHeight => cornerGap + drawnArea.height * size / _imageSize;

  // Partie visible (le cercle) de chaque bouton, en pixels de l'image.
  /// Paramètres : le trou rond de big_button (centre ≈ 432, 482).
  static const Rect settingsArea = Rect.fromLTRB(300, 350, 564, 614);
  static const Rect addArea = Rect.fromLTRB(336, 236, 494, 394);
  static const Rect searchArea = Rect.fromLTRB(144, 284, 302, 442);
  static const Rect backArea = Rect.fromLTRB(156, 470, 314, 628);

  /// Une zone de l'image → la même zone à l'écran (dans le groupe).
  static Rect screenRect(Rect imageArea) => Rect.fromLTRB(
        imageArea.left * size / _imageSize,
        imageArea.top * size / _imageSize,
        imageArea.right * size / _imageSize,
        imageArea.bottom * size / _imageSize,
      );

  final AppTheme theme;
  /// Chaque action reçoit le contexte du bouton (pour placer un menu).
  final void Function(BuildContext anchor) onParameters;
  /// null : pas de bouton + (favoris).
  final void Function(BuildContext anchor)? onAdd;
  final VoidCallback onSearch;
  /// Recherche ouverte : la loupe devient search_close.png.
  final bool searchActive;
  /// null : pas de bouton retour (accueil).
  final VoidCallback? onBack;

  const ButtonCluster({
    super.key,
    required this.theme,
    required this.onParameters,
    required this.onAdd,
    required this.onSearch,
    required this.searchActive,
    required this.onBack,
  });

  @override
  State<ButtonCluster> createState() => _ButtonClusterState();
}

class _ButtonClusterState extends State<ButtonCluster> {
  /// Bouton sous la souris (null : aucun).
  _ClusterButton? _hovered;
  /// Bouton en train d'être appuyé (null : aucun).
  _ClusterButton? _pressed;

  /// Éclaircir : 15 % de blanc posé sur le bouton.
  static const Color _lighter = Color(0x26FFFFFF); // 0x26 ≈ 15 % de 255
  /// Assombrir : 25 % de noir posé sur le bouton.
  static const Color _darker = Color(0x40000000); // 0x40 ≈ 25 % de 255

  /// Une image du groupe, à la taille du groupe. Si [button] est donné,
  /// l'image prend l'effet de ce bouton (éclaircie / assombrie).
  Widget _layer(String name, [_ClusterButton? button]) {
    // Appui : plus sombre (prioritaire sur le survol) ; survol : plus clair
    final Color? effect = button == null
        ? null
        : (_pressed == button ? _darker : (_hovered == button ? _lighter : null));

    final Widget image = Image.asset(
      themedAsset(name, widget.theme),
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      // L'effet est une couleur posée PAR-DESSUS l'image, mais seulement
      // là où l'image est dessinée (srcATop) : le transparent autour du
      // bouton reste transparent.
      color: effect,
      colorBlendMode: BlendMode.srcATop,
      // Image pas encore fournie : rien (au lieu d'une erreur)
      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
    );

    return Positioned.fill(child: IgnorePointer(child: image));
  }

  /// Zone cliquable ronde d'un bouton, qui prévient le groupe du survol
  /// et de l'appui (pour l'effet sur l'image).
  Widget _hitArea({
    required _ClusterButton button,
    required Rect imageArea,
    String? tooltip,
    required void Function(BuildContext anchor) onTap,
  }) {
    return _RoundHitArea(
      rect: ButtonCluster.screenRect(imageArea),
      tooltip: tooltip,
      onHover: (bool inside) => setState(() {
        if (inside) {
          _hovered = button;
        } else if (_hovered == button) {
          // On quitte le bouton : plus de survol ni d'appui
          _hovered = null;
          if (_pressed == button) _pressed = null;
        }
      }),
      onPressed: (bool down) => setState(() {
        if (down) {
          _pressed = button;
        } else if (_pressed == button) {
          _pressed = null;
        }
      }),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onBack = widget.onBack;
    final onAdd = widget.onAdd;

    return Stack(
      children: [
        // ── Les images, du dessous vers le dessus ──
        _layer('settings.png', _ClusterButton.settings), // 1 : sous le décor
        _layer('big_button.png'), // 2 : le décor
        if (onAdd != null) _layer('add.png', _ClusterButton.add), // 3 : par-dessus
        _layer(widget.searchActive ? 'search_close.png' : 'search.png',
            _ClusterButton.search),
        if (onBack != null) _layer('return.png', _ClusterButton.back),

        // ── Les zones cliquables, une par cercle ──
        // (settings en premier : add, posé au-dessus, a la priorité là où
        // les deux cercles se touchent)
        _hitArea(
          button: _ClusterButton.settings,
          imageArea: ButtonCluster.settingsArea,
          onTap: widget.onParameters,
        ),
        if (onAdd != null)
          _hitArea(
            button: _ClusterButton.add,
            imageArea: ButtonCluster.addArea,
            tooltip: 'Ajouter (Ctrl+N)',
            onTap: onAdd,
          ),
        _hitArea(
          button: _ClusterButton.search,
          imageArea: ButtonCluster.searchArea,
          tooltip: widget.searchActive ? 'Fermer la recherche (Échap)' : 'Rechercher (Ctrl+F)',
          onTap: (_) => widget.onSearch(),
        ),
        if (onBack != null)
          _hitArea(
            button: _ClusterButton.back,
            imageArea: ButtonCluster.backArea,
            onTap: (_) => onBack(),
          ),
      ],
    );
  }
}


/// Zone cliquable RONDE et INVISIBLE posée sur un bouton dessiné : curseur
/// main. Elle ne dessine rien : elle prévient seulement le groupe quand la
/// souris entre / sort ([onHover]) et quand on appuie / relâche
/// ([onPressed]).
/// [tooltip] : infobulle, seulement pour un bouton qui a un raccourci
/// clavier (elle l'écrit) ; null = aucune.
class _RoundHitArea extends StatelessWidget {
  final Rect rect;
  final String? tooltip;
  final ValueChanged<bool> onHover;
  final ValueChanged<bool> onPressed;
  final void Function(BuildContext anchor) onTap;

  const _RoundHitArea({
    required this.rect,
    required this.tooltip,
    required this.onHover,
    required this.onPressed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Widget area = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onPressed(true),
        onTapCancel: () => onPressed(false),
        onTapUp: (_) {
          onPressed(false);
          onTap(context);
        },
        // Rien à dessiner : la zone est transparente
        child: const SizedBox.expand(),
      ),
    );

    return Positioned.fromRect(
      rect: rect,
      // ClipOval : le clic n'est pris QUE dans le cercle (les coins du
      // carré laissent passer vers les autres boutons)
      child: ClipOval(
        child: tooltip == null ? area : Tooltip(message: tooltip!, child: area),
      ),
    );
  }
}
