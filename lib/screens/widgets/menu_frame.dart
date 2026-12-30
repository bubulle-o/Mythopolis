import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart' show SmallIcon;
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//          CADRE DES MENUS ET DES FENÊTRES         //
//////////////////////////////////////////////////////

// Toutes les fenêtres et les menus de l'appli (sauf « Ajouter », qui a son
// propre cadre, voir AddFrame, et le recadrage d'image) sont dessinés de
// la même façon :
// - un FOND (texture back.jpg du thème : sombre ou clair) ;
// - un BORD de quelques pixels, en texture dorée (gold.jpg, la même pour
//   les deux thèmes, directement dans lib/graphism/) ;
// - un TRAIT doré (limit.png) pour séparer deux parties (sous le titre…).
//
// Les deux textures sont de grandes images en 16:9 (gold.jpg et le
// back.jpg du thème sombre : 1920 × 1080 ; celui du thème clair, en
// pause : 3840 × 2160 ; seule la forme 16:9 compte ici). Pour garder un
// maximum de leur effet, chaque menu les montre RÉDUITES au maximum
// (juste assez pour couvrir le menu), puis recadrées ; un menu très
// étroit ou très allongé les déforme un peu (voir _Texture).

/// Forme des deux textures (gold.jpg et back.jpg) : 16:9. (Seules les
/// proportions servent : 1920 × 1080 et 3840 × 2160 donnent la même.)
const Size _textureSize = Size(3840, 2160);

/// Épaisseur du bord doré et arrondi des coins du cadre.
const double _borderWidth = 3;
const double _cornerRadius = 12;

/// Hauteur du trait de séparation (limit.png fait 658 × 55 px).
const double _dividerHeight = 14;

/// La texture dorée du bord : la même pour les deux thèmes.
const String _goldAsset = 'lib/graphism/gold.jpg';

/// Chemin d'une image de menu (back.jpg, limit.png) pour le thème actif.
String _menuAsset(BuildContext context, String fileName) =>
    themedAsset(fileName, MenuLook._theme(context));


//////////////////////////////////////////////////////
//            COULEURS DES MENUS (THÈME)            //
//////////////////////////////////////////////////////

/// Les couleurs des menus, selon le thème de l'appli. POUR L'INSTANT, le
/// clair est identique au sombre (changer les valeurs « clair » plus
/// tard ; le bleu nuit [navy] est gardé pour ça) :
///
/// |                         | sombre          | clair (= sombre) |
/// |-------------------------|-----------------|------------------|
/// | texte, icônes           | blanc           | blanc            |
/// | titres, boutons, choix  | or FDC005       | or FDC005        |
///
/// (La fenêtre « Ajouter » a ses propres couleurs : texte et icônes
/// blancs.)
class MenuLook {
  MenuLook._();

  /// Or des menus.
  static const Color gold = Color(0xFFFDC005);

  /// Bleu nuit (ancien texte du thème clair, pas utilisé pour l'instant).
  static const Color navy = Color(0xFF002250);

  /// Thème actif de l'appli (le widget se redessine s'il change).
  static AppTheme _theme(BuildContext context) =>
      context.watch<SettingsProvider>().appTheme;

  /// Couleur du texte et des icônes des menus.
  static Color text(BuildContext context) =>
      _theme(context) == AppTheme.dark ? Colors.white : Colors.white;

  /// Couleur des titres, des boutons et des choix sélectionnés.
  static Color accent(BuildContext context) =>
      _theme(context) == AppTheme.dark ? gold : gold;

  /// Police des grands titres : celle de theme_assets.dart (kTitleFont),
  /// pour la changer à un seul endroit pour toute l'appli.
  static const String titleFont = kTitleFont;

  /// Style des titres des menus : en or, police des grands titres (24 px).
  static TextStyle title(BuildContext context) => TextStyle(
    color: accent(context),
    fontSize: 24,
    fontFamily: titleFont,
  );

  /// Thème Flutter du contenu des menus (champs, boutons, listes…).
  static ThemeData theme(BuildContext context) =>
      _theme(context) == AppTheme.dark ? _darkTheme : _lightTheme;

  /// Sombre : texte blanc, boutons et champs dorés.
  static final ThemeData _darkTheme = _build(
    appTheme: AppTheme.dark,
    brightness: Brightness.dark,
    text: Colors.white,
    accent: gold,
    onAccent: AppColors.toolbarFill, // texte sur un bouton doré
    surface: AppColors.toolbarFill,  // listes déroulantes
  );

  /// Clair : pour l'instant identique au sombre.
  static final ThemeData _lightTheme = _build(
    appTheme: AppTheme.light,
    brightness: Brightness.dark,
    text: Colors.white,
    accent: gold,
    onAccent: AppColors.toolbarFill,
    surface: AppColors.toolbarFill,
  );

  /// [appTheme] : le thème de l'appli auquel ce thème des menus
  /// correspond (pour les bulles descriptives, voir appTooltipTheme).
  static ThemeData _build({
    required AppTheme appTheme,
    required Brightness brightness,
    required Color text,
    required Color accent,
    required Color onAccent,
    required Color surface,
  }) =>
      ThemeData(
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
          primary: accent,           // boutons, champ actif, coches…
          onPrimary: onAccent,
          // liens des textes (null = couleur de Flutter, inchangée)
          secondary: appTheme == AppTheme.dark ? AppColors.darkLink : null,
          surface: surface,
          onSurface: text,           // texte
          onSurfaceVariant: text,    // icônes des listes, libellés des champs
        ),
        canvasColor: surface,
        iconTheme: IconThemeData(color: text),
        tooltipTheme: appTooltipTheme(appTheme), // bulles : fond gris, texte blanc
      );
}


//////////////////////////////////////////////////////
//                    LE CADRE                      //
//////////////////////////////////////////////////////

/// Le cadre d'un menu : bord doré, fond sombre, [child] dedans (avec le
/// thème des menus). Sa taille est celle de [child] (+ [padding] + le
/// bord).
class MenuFrame extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const MenuFrame({super.key, required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: MenuLook.theme(context),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: MenuLook.text(context)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_cornerRadius),
          child: Stack(
            children: [
              // 1. La texture dorée sur TOUT le cadre : seul le bord
              //    restera visible (le fond est posé dessus)
              Positioned.fill(child: _Texture(_goldAsset)),
              // 2. Le fond du thème, à l'intérieur du bord
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(_borderWidth),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(_cornerRadius - _borderWidth),
                    child: _Texture(_menuAsset(context, 'back.jpg')),
                  ),
                ),
              ),
              // 3. Le contenu : c'est LUI qui donne sa taille au cadre
              //    (les textures, « positionnées », s'adaptent à lui).
              //    Material transparent AU-DESSUS des textures : les effets
              //    de survol / clic des boutons et des listes sont peints
              //    sur lui, donc visibles.
              Material(
                type: MaterialType.transparency,
                child: Padding(
                  padding: const EdgeInsets.all(_borderWidth).add(padding),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


//////////////////////////////////////////////////////
//            LE CADRE ORNÉ (ENCADRÉ DES SCÈNES)    //
//////////////////////////////////////////////////////

/// Le cadre de l'encadré des scènes : un ornement en méandre dans chaque
/// coin, un trait épais entre deux coins et, à l'intérieur, un trait fin en
/// escalier. Le marbre n'est QUE dans le trait fin : entre les deux traits,
/// on voit la page.
///
/// Tout est dessiné par le code (pas d'image de cadre) : la texture dorée
/// est découpée selon la forme des traits (voir _OrnateGold), et le marbre
/// selon le trait fin (voir _OrnateInside). Les coins gardent toujours la
/// même taille ; seuls les traits droits s'allongent.
class OrnateFrame extends StatelessWidget {
  final Widget child;

  /// Du bord du cadre au contenu : assez pour qu'il ne touche jamais les
  /// marches des coins.
  static const EdgeInsets _padding = EdgeInsets.symmetric(horizontal: 26, vertical: 28);

  /// Hauteur minimale : en dessous, les coins du haut et du bas se
  /// toucheraient.
  static const double _minHeight = 100;

  const OrnateFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: MenuLook.theme(context),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: MenuLook.text(context)),
        child: Stack(
          children: [
            // 1. Le marbre, à l'intérieur du trait fin
            Positioned.fill(
              child: ClipPath(
                clipper: const _OrnateInside(),
                child: _Texture(_menuAsset(context, 'back.jpg')),
              ),
            ),
            // 2. Les traits et les coins dorés
            const Positioned.fill(
              child: ClipPath(clipper: _OrnateGold(), child: _Texture(_goldAsset)),
            ),
            // 3. Le contenu : c'est LUI qui donne sa taille au cadre.
            //    (Material transparent : effets de survol visibles)
            Material(
              type: MaterialType.transparency,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _minHeight),
                // Contenu très court : au milieu de la hauteur
                child: Align(
                  heightFactor: 1, // pas plus haut que le contenu
                  child: Padding(padding: _padding, child: child),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Les mesures du cadre orné ──
// Prises sur le modèle, en pixels du modèle, depuis le coin en haut à
// gauche du cadre. Les trois autres coins sont le même, en miroir.

/// Taille à l'écran d'un pixel du modèle : LE réglage pour agrandir ou
/// réduire les ornements (_padding et _minHeight sont alors à adapter).
const double _ornateScale = 0.28;

/// Épaisseur des traits épais et du trait fin, en pixels de l'écran.
const double _thickLine = 3;
const double _thinLine = 1.5;

/// L'ornement d'un coin : une seule ligne brisée, d'un crochet à l'autre.
const List<Offset> _cornerLine = [
  Offset(90, 23), // le crochet du haut
  Offset(90, 7),
  Offset(121, 7),
  Offset(121, 51),
  Offset(7, 51), // le petit carré du coin
  Offset(7, 7),
  Offset(52, 7),
  Offset(52, 120),
  Offset(7, 120), // le crochet de gauche
  Offset(7, 91),
  Offset(23, 91),
];

/// Les marches du trait fin, dans un coin : du trait du haut à celui de
/// gauche.
const List<Offset> _stepLine = [
  Offset(141, 44),
  Offset(141, 73),
  Offset(69, 73),
  Offset(69, 140),
  Offset(39, 140),
];

/// Où commencent les traits épais, en haut et à gauche.
const Offset _topLineStart = Offset(148, 21);
const Offset _leftLineStart = Offset(22, 144);

/// Un point du modèle, à sa place dans un cadre de taille [size].
/// [right] / [bottom] : en miroir, pour les coins de droite / du bas.
Offset _ornatePoint(Offset point, Size size, {bool right = false, bool bottom = false}) {
  final Offset scaled = point * _ornateScale;
  return Offset(
    right ? size.width - scaled.dx : scaled.dx,
    bottom ? size.height - scaled.dy : scaled.dy,
  );
}

/// Le contour du trait fin, dans le sens des aiguilles d'une montre depuis
/// le coin en haut à gauche.
List<Offset> _insideCorners(Size size) => [
      for (final Offset point in _stepLine.reversed) _ornatePoint(point, size),
      for (final Offset point in _stepLine) _ornatePoint(point, size, right: true),
      for (final Offset point in _stepLine.reversed)
        _ornatePoint(point, size, right: true, bottom: true),
      for (final Offset point in _stepLine) _ornatePoint(point, size, bottom: true),
    ];

/// Découpe le marbre : l'intérieur du trait fin.
class _OrnateInside extends CustomClipper<Path> {
  const _OrnateInside();

  @override
  Path getClip(Size size) => Path()..addPolygon(_insideCorners(size), true);

  @override
  bool shouldReclip(_OrnateInside oldClipper) => false;
}

/// Découpe la texture dorée : tous les traits du cadre. Chaque morceau de
/// trait est un petit rectangle : les angles et les bouts sont bien carrés.
class _OrnateGold extends CustomClipper<Path> {
  const _OrnateGold();

  @override
  Path getClip(Size size) {
    final Path path = Path();

    /// Un trait droit de [a] à [b]. (Il dépasse d'une demi-épaisseur à
    /// chaque bout : deux traits qui se touchent font un angle plein.)
    void line(Offset a, Offset b, double thickness) =>
        path.addRect(Rect.fromPoints(a, b).inflate(thickness / 2));

    // Les quatre coins
    for (final bool right in [false, true]) {
      for (final bool bottom in [false, true]) {
        final List<Offset> corner = [
          for (final Offset point in _cornerLine)
            _ornatePoint(point, size, right: right, bottom: bottom),
        ];
        for (int i = 1; i < corner.length; i++) {
          line(corner[i - 1], corner[i], _thickLine);
        }
      }
    }

    // Les quatre traits épais, entre les coins
    for (final bool far in [false, true]) {
      // En haut, puis en bas
      line(_ornatePoint(_topLineStart, size, bottom: far),
          _ornatePoint(_topLineStart, size, right: true, bottom: far), _thickLine);
      // À gauche, puis à droite
      line(_ornatePoint(_leftLineStart, size, right: far),
          _ornatePoint(_leftLineStart, size, right: far, bottom: true), _thickLine);
    }

    // Le trait fin, qui revient à son point de départ
    final List<Offset> inside = _insideCorners(size);
    for (int i = 0; i < inside.length; i++) {
      line(inside[i], inside[(i + 1) % inside.length], _thinLine);
    }
    return path;
  }

  @override
  bool shouldReclip(_OrnateGold oldClipper) => false;
}


//////////////////////////////////////////////////////
//        LE CADRE DE LA FENÊTRE « AJOUTER »        //
//////////////////////////////////////////////////////

/// Le cadre de la fenêtre « Ajouter » (accueil et dossiers) :
/// - un trait FIN, rectangle simple, rempli de marbre ;
/// - un trait ÉPAIS qui en fait le tour, plus loin, et rentre à l'intérieur
///   à chaque coin ;
/// - un petit CARRÉ vide à l'extérieur de chaque coin.
/// En dehors du trait fin, c'est transparent : on voit la page.
///
/// Même méthode que OrnateFrame : la texture dorée est découpée selon la
/// forme des traits (voir _AddGold). Les coins gardent toujours la même
/// taille ; seuls les traits droits s'allongent avec le contenu.
class AddFrame extends StatelessWidget {
  final Widget child;

  /// Du bord du cadre au contenu. À gauche et à droite : plus loin que
  /// l'angle rentrant des coins (_addNotch), pour que rien ne le touche.
  static const EdgeInsets _padding = EdgeInsets.symmetric(horizontal: 54, vertical: 34);

  const AddFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: MenuLook.theme(context),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: MenuLook.text(context)),
        child: Stack(
          children: [
            // 1. Le marbre, à l'intérieur du trait fin
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(_addInset),
                child: _Texture(_menuAsset(context, 'back.jpg')),
              ),
            ),
            // 2. Les traits dorés
            const Positioned.fill(
              child: ClipPath(clipper: _AddGold(), child: _Texture(_goldAsset)),
            ),
            // 3. Le contenu : c'est LUI qui donne sa taille au cadre.
            //    (Material transparent : effets de survol visibles)
            Material(
              type: MaterialType.transparency,
              child: Padding(padding: _padding, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Les mesures du cadre « Ajouter » ──
// En pixels de l'écran, depuis le bord du cadre, au MILIEU des traits.

/// Épaisseur du trait épais, et du trait fin (rectangle et petits carrés).
const double _addThickLine = 4.5;
const double _addThinLine = 2.5;

/// Le trait épais, le long des bords (la moitié de son épaisseur : il
/// touche juste le bord du cadre).
const double _addEdge = _addThickLine / 2;

/// Le bord extérieur des petits carrés.
const double _addSquare = 3;

/// Le trait fin (c'est aussi le bord intérieur des petits carrés).
const double _addInset = 20;

/// L'angle rentrant du trait épais, dans chaque coin.
const double _addNotch = 47;

/// Découpe la texture dorée : tous les traits du cadre « Ajouter ».
class _AddGold extends CustomClipper<Path> {
  const _AddGold();

  @override
  Path getClip(Size size) {
    final Path path = Path();

    /// Un trait droit de [a] à [b]. (Il dépasse d'une demi-épaisseur à
    /// chaque bout : deux traits qui se touchent font un angle plein.)
    void line(Offset a, Offset b, double thickness) =>
        path.addRect(Rect.fromPoints(a, b).inflate(thickness / 2));

    /// Les quatre côtés d'un rectangle, en trait fin.
    void thinRect(Rect rect) {
      line(rect.topLeft, rect.topRight, _addThinLine);
      line(rect.topRight, rect.bottomRight, _addThinLine);
      line(rect.bottomRight, rect.bottomLeft, _addThinLine);
      line(rect.bottomLeft, rect.topLeft, _addThinLine);
    }

    // Le grand rectangle fin, autour du marbre
    thinRect((Offset.zero & size).deflate(_addInset));

    // Les quatre coins : le même dessin, en miroir à droite et en bas
    for (final bool right in [false, true]) {
      for (final bool bottom in [false, true]) {
        /// Un point du coin en haut à gauche, mis en miroir si besoin.
        Offset at(double x, double y) =>
            Offset(right ? size.width - x : x, bottom ? size.height - y : y);

        // Le petit carré, à l'extérieur du trait fin
        thinRect(Rect.fromPoints(at(_addSquare, _addSquare), at(_addInset, _addInset)));

        // Le trait épais qui rentre : du bord du haut (ou du bas) à
        // l'angle, puis de l'angle au bord de gauche (ou de droite)
        line(at(_addNotch, _addEdge), at(_addNotch, _addNotch), _addThickLine);
        line(at(_addNotch, _addNotch), at(_addEdge, _addNotch), _addThickLine);
      }
    }

    // Les quatre traits épais, le long des bords, d'un coin à l'autre
    final double right = size.width - _addEdge;
    final double bottom = size.height - _addEdge;
    for (final double y in [_addEdge, bottom]) {
      line(Offset(_addNotch, y), Offset(size.width - _addNotch, y), _addThickLine);
    }
    for (final double x in [_addEdge, right]) {
      line(Offset(x, _addNotch), Offset(x, size.height - _addNotch), _addThickLine);
    }
    return path;
  }

  @override
  bool shouldReclip(_AddGold oldClipper) => false;
}


//////////////////////////////////////////////////////
//             LES TEXTURES ET LE TRAIT             //
//////////////////////////////////////////////////////

/// Une texture qui couvre toute sa place, réduite au maximum puis
/// recadrée (le surplus est coupé, centré).
///
/// L'image (16:9) est d'abord « déformée » vers la forme de la place,
/// au plus ×[_maxStretch] : un menu étroit et haut montre ainsi bien plus
/// de texture qu'une simple tranche. Puis elle est réduite juste assez
/// pour couvrir la place, et le surplus coupé.
///
/// Elle est aussi DÉCODÉE à cette taille (cacheWidth / cacheHeight) :
/// l'appli ne garde pas l'image entière en mémoire.
class _Texture extends StatelessWidget {
  final String asset;

  /// Déformation maximale de l'image (2 = deux fois plus étirée dans un
  /// sens que dans l'autre).
  static const double _maxStretch = 2;

  const _Texture(this.asset);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final double height = constraints.maxHeight;
        if (width <= 0 || height <= 0 || !width.isFinite || !height.isFinite) {
          return const SizedBox.shrink();
        }
        // Forme de l'image (largeur / hauteur) et forme de la place
        final double imageRatio = _textureSize.aspectRatio;
        final double placeRatio = width / height;
        // Forme de l'image après déformation : celle de la place, sans
        // dépasser la déformation maximale
        final double ratio =
            placeRatio.clamp(imageRatio / _maxStretch, imageRatio * _maxStretch);
        // Taille réduite au minimum qui couvre encore la place
        final double shownWidth = ratio > placeRatio ? height * ratio : width;
        final double shownHeight = ratio > placeRatio ? height : width / ratio;
        // Pixels réels de l'écran (ex. ×1,5 sur Windows à 150 %)
        final double pixelRatio = MediaQuery.devicePixelRatioOf(context);

        return ClipRect(
          child: OverflowBox(
            minWidth: shownWidth,
            maxWidth: shownWidth,
            minHeight: shownHeight,
            maxHeight: shownHeight,
            child: Image.asset(
              asset,
              width: shownWidth,
              height: shownHeight,
              fit: BoxFit.fill, // (déformation)
              cacheWidth: math.max(1, (shownWidth * pixelRatio).ceil()),
              cacheHeight: math.max(1, (shownHeight * pixelRatio).ceil()),
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true, // pas de clignotement si la taille change
            ),
          ),
        );
      },
    );
  }
}

/// Le trait doré de séparation (limit.png), étiré sur la largeur, en
/// laissant [indent] de chaque côté (il ne touche pas les bords).
class MenuDivider extends StatelessWidget {
  /// Marge au-dessus et en dessous du trait.
  final double spacing;

  /// Marge à gauche et à droite du trait.
  final double indent;

  const MenuDivider({super.key, this.spacing = 4, this.indent = 32});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: spacing, horizontal: indent),
      child: SizedBox(
        height: _dividerHeight,
        width: double.infinity,
        child: Image.asset(
          _menuAsset(context, 'limit.png'),
          fit: BoxFit.fill, // étiré à la largeur du menu
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}


//////////////////////////////////////////////////////
//          FENÊTRE (REMPLACE ALERTDIALOG)          //
//////////////////////////////////////////////////////

/// Une fenêtre au milieu de l'écran, dans le cadre des menus. S'utilise
/// comme AlertDialog : [title] (en or, souligné du trait doré),
/// [content], [actions] (boutons en bas à droite).
///
/// Ou, pour une fenêtre entièrement libre : [FramedDialog.custom] (le
/// contenu est posé tel quel dans le cadre).
class FramedDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final Widget? _custom;

  const FramedDialog({super.key, this.title, this.content, this.actions}) : _custom = null;

  /// Fenêtre libre : [child] est posé tel quel dans le cadre.
  const FramedDialog.custom({super.key, required Widget child})
      : _custom = child,
        title = null,
        content = null,
        actions = null;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent, // c'est le cadre qui dessine
      elevation: 0,
      child: _custom != null
          ? MenuFrame(child: _custom)
          // Comme AlertDialog : la fenêtre prend la largeur de son contenu
          : IntrinsicWidth(
              child: MenuFrame(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Titre, en or, puis le trait doré ──
                    if (title case final Widget title) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                        child: DefaultTextStyle.merge(
                          style: MenuLook.title(context),
                          textAlign: TextAlign.center,
                          child: title,
                        ),
                      ),
                      const MenuDivider(),
                    ],
                    // ── Contenu (rétrécit si la fenêtre est trop haute) ──
                    if (content case final Widget content)
                      Flexible(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(24, title == null ? 20 : 8, 24, 8),
                          child: content,
                        ),
                      ),
                    // ── Boutons, en bas à droite ──
                    if (actions case final List<Widget> actions when actions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          children: actions,
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}


//////////////////////////////////////////////////////
//            MENU À CÔTÉ D'UN BOUTON               //
//////////////////////////////////////////////////////

/// Un choix d'un menu : la valeur renvoyée, son icône (facultative), son
/// texte.
typedef FramedMenuItem<T> = ({T value, IconData? icon, String label});

/// Ouvre un petit menu (dans le cadre des menus) juste sous [anchor] (le
/// bouton cliqué, en coordonnées de l'écran). Retourne la valeur du choix
/// cliqué, ou null si on clique à côté.
Future<T?> showFramedMenu<T>(
  BuildContext context, {
  required Rect anchor,
  required List<FramedMenuItem<T>> items,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true, // clic à côté = fermer
    barrierLabel: 'Fermer le menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 100),
    pageBuilder: (menuContext, _, _) => CustomSingleChildLayout(
      delegate: _BelowLayout(anchor),
      child: IntrinsicWidth(
        child: MenuFrame(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final FramedMenuItem<T> item in items)
                MenuRow(
                  icon: item.icon,
                  label: item.label,
                  onTap: () => Navigator.pop(menuContext, item.value),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Place un menu sous [anchor], aligné sur sa gauche ; décalé si besoin
/// pour rester dans l'écran (au-dessus du bouton s'il n'y a pas la place
/// en dessous).
class _BelowLayout extends SingleChildLayoutDelegate {
  final Rect anchor;

  /// Écart avec le bouton, et marge minimale avec les bords de l'écran.
  static const double _gap = 4;
  static const double _margin = 8;

  _BelowLayout(this.anchor);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest).deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final double x = anchor.left
        .clamp(_margin, math.max(_margin, size.width - _margin - childSize.width));
    final double below = anchor.bottom + _gap;
    final double y = below + childSize.height <= size.height - _margin
        ? below
        : math.max(_margin, anchor.top - _gap - childSize.height);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BelowLayout oldDelegate) => oldDelegate.anchor != anchor;
}


//////////////////////////////////////////////////////
//                LIGNE D'UN MENU                   //
//////////////////////////////////////////////////////

/// Une ligne de menu : icône (facultative) + texte, en [color] (par
/// défaut : la couleur du texte des menus, selon le thème).
/// Au survol : curseur main et voile de la même couleur à 10 %, aux coins
/// arrondis, comme les icônes des grilles.
/// [image] : un dessin à la place de l'icône (l'étoile des favoris).
class MenuRow extends StatefulWidget {
  /// Taille de l'icône (ou du dessin).
  static const double iconSize = 20;

  final IconData? icon;
  final Widget? image;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const MenuRow({
    super.key,
    this.icon,
    this.image,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  State<MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<MenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    // Couleur donnée, sinon celle du texte des menus (blanc / bleu nuit)
    final Color color = widget.color ?? MenuLook.text(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? color.withValues(alpha: 0.10) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.image != null) ...[
                widget.image!,
                const SizedBox(width: 12),
              ] else if (widget.icon != null) ...[
                // (SmallIcon : les frises ont leur propre image)
                SmallIcon(widget.icon!, size: MenuRow.iconSize, color: color),
                const SizedBox(width: 12),
              ],
              Flexible(child: Text(widget.label, style: TextStyle(color: color))),
            ],
          ),
        ),
      ),
    );
  }
}
