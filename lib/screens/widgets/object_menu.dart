import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart'
    show TextureSwatch, TransparentDot, kNoColor;
import 'package:mythopolis/screens/widgets/favorite_star.dart';
import 'package:mythopolis/screens/widgets/graphism_manager.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/utils/icon_catalog.dart';


//////////////////////////////////////////////////////
//               MENU DU CLIC DROIT                 //
//////////////////////////////////////////////////////

/// Une action du menu : son icône, son texte, ce qu'elle fait.
typedef MenuAction = ({IconData icon, String label, VoidCallback onTap});

/// L'image personnelle d'une scène, dans le menu : [path], celle d'avant
/// (null = aucune) ; [pick] en choisit une autre et retourne son chemin (null
/// = annulé) ; [remove] l'enlève.
typedef MenuImage = ({
  String? path,
  Future<String?> Function() pick,
  Future<void> Function() remove,
});

/// La ligne « Favoris » du menu : [isFavorite], l'étoile est pleine à
/// l'ouverture ; [onChanged] ajoute l'objet aux favoris, ou l'en retire.
typedef MenuFavorite = ({
  bool isFavorite,
  Future<void> Function(bool favorite) onChanged,
});

/// Menu du clic droit sur l'icône d'un objet :
/// - tout l'écran s'assombrit, SAUF l'icône (redessinée par-dessus) ;
/// - le menu s'ouvre à côté de l'icône : à droite s'il y a la place,
///   sinon à gauche ; aligné sur le haut de l'icône si possible, sinon
///   remonté pour rester dans l'écran.
///
/// Contenu du menu, de haut en bas :
/// - les ronds de couleur (si [kind] et [style] sont donnés) : un par
///   couche coloriable (les couches marquées « # » n'en ont pas), de
///   gauche (fond) à droite (devant), chacun de la couleur de sa couche ;
///   un clic ouvre le choix de couleur ;
/// - « Design… » (si le type a des designs) : fenêtre avec tous les
///   designs ;
/// - « Image… » et « Enlever l'image » (si [image] est donnée : scènes) ;
/// - « Icône… » (si [onPickIcon] est donné : scènes) ;
/// - « Favoris » (si [favorite] est donné) : une étoile pleine ou vide ; un
///   clic la change, le menu reste ouvert ;
/// - les [actions] (Renommer, Déplacer…) : un clic ferme le menu puis
///   lance l'action ;
/// - les [bottomActions] (Exporter), tout en bas, après un 2e trait doré.
///
/// Un changement de couleur, de design ou d'image est enregistré tout de suite
/// ([onStyleChanged]) ; le menu reste ouvert et l'icône éclairée change
/// en direct. Le menu se ferme en cliquant à côté.
/// Sans [onStyleChanged] (tutoriel), l'apparence ne se change pas : [kind],
/// [style] et [image] ne servent qu'à dessiner l'icône éclairée.
///
/// [noteIcon] : l'icône à éclairer quand on ne donne pas [kind] et
/// [style] (une note ; un pin de carte, menu sans couleurs ni design).
Future<void> showObjectMenu(
  BuildContext context, {
  required Rect iconRect,
  required List<MenuAction> actions,
  List<MenuAction> bottomActions = const [],
  ObjectKind? kind,
  IconStyle? style,
  Future<void> Function(IconStyle style)? onStyleChanged,
  MenuImage? image,
  VoidCallback? onPickIcon,
  MenuFavorite? favorite,
  Widget? noteIcon,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true, // clic à côté = fermer
    barrierLabel: 'Fermer le menu',
    barrierColor: Colors.black.withValues(alpha: 0.6), // l'écran assombri
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (dialogContext, _, _) => _ObjectMenu(
      iconRect: iconRect,
      actions: actions,
      bottomActions: bottomActions,
      kind: kind,
      style: style,
      onStyleChanged: onStyleChanged,
      image: image,
      onPickIcon: onPickIcon,
      favorite: favorite,
      noteIcon: noteIcon,
    ),
  );
}

class _ObjectMenu extends StatefulWidget {
  final Rect iconRect;
  final List<MenuAction> actions;
  /// Actions du bas, séparées des autres par un trait (Exporter).
  final List<MenuAction> bottomActions;
  final ObjectKind? kind;
  final IconStyle? style;
  final Future<void> Function(IconStyle style)? onStyleChanged;
  final MenuImage? image;
  final VoidCallback? onPickIcon;
  final MenuFavorite? favorite;
  final Widget? noteIcon;

  const _ObjectMenu({
    required this.iconRect,
    required this.actions,
    required this.bottomActions,
    required this.kind,
    required this.style,
    required this.onStyleChanged,
    required this.image,
    required this.onPickIcon,
    required this.favorite,
    required this.noteIcon,
  });

  @override
  State<_ObjectMenu> createState() => _ObjectMenuState();
}

class _ObjectMenuState extends State<_ObjectMenu> {
  /// Apparence actuelle de l'icône (change en direct).
  late IconStyle? _style = widget.style;

  /// Image actuelle d'une scène (change en direct aussi ; null = aucune).
  late String? _image = widget.image?.path;

  /// L'étoile des favoris est-elle pleine ? (Change en direct aussi.)
  late bool _isFavorite = widget.favorite?.isFavorite ?? false;

  /// « Favoris » : remplit ou vide l'étoile, puis l'enregistre.
  Future<void> _toggleFavorite(MenuFavorite favorite) async {
    setState(() => _isFavorite = !_isFavorite);
    await favorite.onChanged(_isFavorite);
  }

  /// « Image… » : choisit une autre image.
  Future<void> _pickImage(MenuImage image) async {
    final String? path = await image.pick();
    if (path != null && mounted) setState(() => _image = path);
  }

  /// « Enlever l'image ». (L'icône ne la montre plus AVANT que son fichier
  /// soit effacé.)
  Future<void> _removeImage(MenuImage image) async {
    setState(() => _image = null);
    await image.remove();
  }

  /// Nouvelle apparence : affichée tout de suite, puis enregistrée.
  Future<void> _apply(IconStyle style) async {
    setState(() => _style = style);
    await widget.onStyleChanged?.call(style);
  }

  /// Clic sur le rond de la couche [index] : choix de sa couleur.
  Future<void> _pickColor(int index) async {
    final ObjectKind kind = widget.kind!;
    final IconStyle style = _style!;
    final List<int> colors = resolvedColors(kind, style);
    // (Textures proposées pour tous : la couleur du canva d'une template
    // ne sert qu'à son icône)
    final int? color = await pickIconColor(context,
        title: 'Couleur ${index + 1}',
        current: colors[index],
        allowTransparent: IconCatalog.canBeTransparent(kind, style.design, index));
    if (color == null || !mounted) return; // annulé
    colors[index] = color;
    await _apply(IconStyle(style.design, colors));
  }

  /// « Design… » : fenêtre de choix parmi tous les designs.
  Future<void> _pickDesign() async {
    final ObjectKind kind = widget.kind!;
    final String? design = await showDesignPicker(context, kind, _style!);
    if (design == null || design == _style!.design || !mounted) return;
    // Couleurs gardées si possible, sinon dégradé de gris
    await _apply(styleForDesign(kind, _style!, design));
  }

  @override
  Widget build(BuildContext context) {
    final ObjectKind? kind = widget.kind;
    final IconStyle? style = _style;
    final Rect rect = widget.iconRect;

    return Stack(
      children: [
        // ── L'icône, redessinée par-dessus l'ombre (donc éclairée) ──
        Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: kind != null && style != null
                ? ObjectIcon(kind: kind, style: style, size: rect.shortestSide, image: _image)
                : (widget.noteIcon ?? const SizedBox.shrink()),
          ),
        ),

        // ── Le menu, à côté de l'icône, sur le tableau doré ──
        CustomSingleChildLayout(
          delegate: SideMenuLayout(rect),
          child: _buildFramedMenu(kind, style),
        ),
      ],
    );
  }

  /// Les lignes du haut du menu : ronds de couleur (s'il y a des couches
  /// coloriables), « Design… » (si le type a des designs), l'image et l'icône
  /// (scènes).
  List<Widget> _styleRows(ObjectKind? kind, IconStyle? style) {
    if (kind == null || style == null || widget.onStyleChanged == null) return const [];
    return [
      if (IconCatalog.colorCount(kind, style.design) > 0) _buildColorDots(kind, style),
      if (IconCatalog.hasDesigns(kind)) _buildRow(Icons.style, 'Design…', _pickDesign),
      if (widget.image case final MenuImage image) ...[
        _buildRow(Icons.image_outlined, 'Image…', () => _pickImage(image)),
        if (_image != null)
          _buildRow(Icons.hide_image_outlined, "Enlever l'image", () => _removeImage(image)),
      ],
      if (widget.onPickIcon case final VoidCallback onPickIcon)
        _buildRow(Icons.add_location_alt_outlined, 'Icône…', onPickIcon),
    ];
  }

  /// Les lignes d'une liste d'actions (Renommer, Déplacer… ou Exporter) :
  /// un clic ferme le menu puis lance l'action.
  List<Widget> _actionRows(List<MenuAction> actions) => [
        for (final MenuAction action in actions)
          _buildRow(action.icon, action.label, () {
            Navigator.pop(context); // ferme le menu…
            action.onTap();         // …puis lance l'action
          }),
      ];

  /// Menu dans le cadre des menus (bord doré, fond sombre, voir
  /// MenuFrame), à la taille de son contenu :
  /// - en haut : ronds de couleur et/ou « Design… » ;
  /// - le trait doré de séparation (s'il y a les deux parties) ;
  /// - puis les actions, en blanc ;
  /// - tout en bas, après un autre trait : les actions du bas (Exporter).
  Widget _buildFramedMenu(ObjectKind? kind, IconStyle? style) {
    final List<Widget> styleRows = _styleRows(kind, style);
    final List<Widget> actionRows = [
      if (widget.favorite case final MenuFavorite favorite)
        MenuRow(
          image: FavoriteStar(filled: _isFavorite, size: MenuRow.iconSize),
          label: 'Favoris',
          onTap: () => _toggleFavorite(favorite),
        ),
      ..._actionRows(widget.actions),
    ];
    final List<Widget> bottomRows = _actionRows(widget.bottomActions);
    return SizedBox(
      width: _menuWidth,
      child: MenuFrame(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...styleRows,
            if (styleRows.isNotEmpty && actionRows.isNotEmpty) const MenuDivider(),
            ...actionRows,
            if (bottomRows.isNotEmpty && (styleRows.isNotEmpty || actionRows.isNotEmpty))
              const MenuDivider(),
            ...bottomRows,
          ],
        ),
      ),
    );
  }

  /// Largeur du menu du clic droit.
  static const double _menuWidth = 240;

  /// Les ronds de couleur, de gauche (fond) à droite (devant).
  Widget _buildColorDots(ObjectKind kind, IconStyle style) {
    final List<int> colors = resolvedColors(kind, style);
    final Color border = Theme.of(context).colorScheme.outline;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (int i = 0; i < colors.length; i++)
            Tooltip(
              message: 'Couleur ${i + 1}',
              child: InkWell(
                onTap: () => _pickColor(i),
                customBorder: const CircleBorder(),
                child: _buildDot(colors[i], border),
              ),
            ),
        ],
      ),
    );
  }

  /// Un rond de couleur : rempli de la texture si la couche est texturée
  /// (doré, marbre), sinon de sa couleur ; gris barré si elle est
  /// transparente.
  Widget _buildDot(int color, Color border) {
    if (color == kNoColor.toARGB32()) return const TransparentDot(size: 30);
    final IconTexture? texture = IconTextures.of(color);
    if (texture != null) {
      return TextureSwatch(texture: texture, size: 30, borderColor: border);
    }
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Color(color),
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
      ),
    );
  }

  /// Une ligne du menu : icône + texte, cliquable (voir MenuRow).
  Widget _buildRow(IconData icon, String label, VoidCallback onTap) =>
      MenuRow(icon: icon, label: label, onTap: onTap);
}

/// Place le menu à côté de l'icône [anchor] : à droite s'il tient, sinon
/// à gauche (sinon collé au bord) ; en hauteur, aligné sur le haut de
/// l'icône, remonté si besoin pour rester dans l'écran.
/// (Public : sert aussi au menu du clic gauche, object_info_menu.dart.)
class SideMenuLayout extends SingleChildLayoutDelegate {
  final Rect anchor;

  /// Écart entre l'icône et le menu, et marge minimale avec les bords.
  static const double _gap = 12;
  static const double _margin = 8;

  SideMenuLayout(this.anchor);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest).deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Horizontal : à droite, sinon à gauche, sinon au mieux
    final double right = anchor.right + _gap;
    final double left = anchor.left - _gap - childSize.width;
    final double x;
    if (right + childSize.width <= size.width - _margin) {
      x = right;
    } else if (left >= _margin) {
      x = left;
    } else {
      x = (size.width - _margin - childSize.width).clamp(_margin, size.width);
    }
    // Vertical : haut de l'icône, dans la limite de l'écran
    final double maxY = math.max(_margin, size.height - _margin - childSize.height);
    final double y = anchor.top.clamp(_margin, maxY);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(SideMenuLayout oldDelegate) => oldDelegate.anchor != anchor;
}


//////////////////////////////////////////////////////
//               CHOIX DU DESIGN                    //
//////////////////////////////////////////////////////

/// Fenêtre avec tous les designs d'un type d'objet, chacun dessiné avec
/// les couleurs qu'il aurait (celles de [current] si le nombre de couches
/// est le même, sinon dégradé de gris). Le design actuel est encadré.
/// La 1re case est un « + » (dossiers, notes, fiches, rubriques, cartes) :
/// création d'un nouveau design, choisi s'il est créé.
/// Retourne le design cliqué (null si fermée sans choix).
Future<String?> showDesignPicker(BuildContext context, ObjectKind kind, IconStyle current) {
  final List<String> designs = IconCatalog.designs(kind);
  final bool canCreate = kind == ObjectKind.folder ||
      kind == ObjectKind.note ||
      kind == ObjectKind.sheet ||
      kind == ObjectKind.rubric ||
      kind == ObjectKind.map;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      // Le design actuel est encadré (couleur des choix des menus)
      final Color selectedColor = MenuLook.accent(dialogContext);
      return FramedDialog(
        title: const Text('Design'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                // 1re case : « + » → création ; le nouveau design est choisi
                if (canCreate)
                  InkWell(
                    onTap: () async {
                      final String? created = await showIconCreator(dialogContext, kind);
                      if (created != null && dialogContext.mounted) {
                        Navigator.pop(dialogContext, created);
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: const SizedBox(
                      width: 120,
                      height: 120,
                      child: Icon(Icons.add, size: 48),
                    ),
                  ),
                for (final String design in designs)
                  InkWell(
                    onTap: () => Navigator.pop(dialogContext, design),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 120,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        // Le design actuel est encadré
                        border: Border.all(
                          color: design == current.design ? selectedColor : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Column(
                        children: [
                          ObjectIcon(
                            kind: kind,
                            style: styleForDesign(kind, current, design),
                            size: 80,
                            // Rubriques : seul le sceau change d'un design à
                            // l'autre, on ne montre que lui (ou l'icône
                            // complète, pour ce genre de design)
                            sealOnly: true,
                          ),
                          const SizedBox(height: 6),
                          Text(IconCatalog.label(design), textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
        ],
      );
    },
  );
}
