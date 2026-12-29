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

// Toutes les fenêtres et les menus de l'appli (sauf « Ajouter » et le
// recadrage d'image) sont dessinés de la même façon :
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
class MenuRow extends StatefulWidget {
  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const MenuRow({
    super.key,
    required this.icon,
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
              if (widget.icon != null) ...[
                // (SmallIcon : les frises ont leur propre image)
                SmallIcon(widget.icon!, size: 20, color: color),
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
