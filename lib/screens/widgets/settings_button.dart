import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/rating_zone.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/screens/widgets/graphism_manager.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/restore_backup_dialog.dart';
import 'package:mythopolis/screens/widgets/tag_manager.dart';
import 'package:mythopolis/utils/decode_size.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';

//////////////////////////////////////////////////////
//                  PARAMÈTRES                      //
//////////////////////////////////////////////////////

/// Fenêtre des paramètres, au milieu de l'écran, ouverte depuis le bouton
/// rond « paramètres » de l'accueil et des dossiers. Fond : settings_menu.png
/// (cadre doré et trait vertical déjà dessinés).
/// - titre « Paramètres » en haut ;
/// - à GAUCHE du trait : Thèmes (2 ronds marbrés), Trier (menu
///   déroulant), tutoriel, « Restaurer une copie », Compte (texte
///   seulement, pour l'instant) ;
/// - à DROITE : Gestion des designs (icônes par défaut + nom).
/// Les titres sont en doré, le reste en blanc. Un choix (thème, tri)
/// s'applique tout de suite, la fenêtre RESTE ouverte. Tout est mémorisé
/// (SettingsProvider). On ferme en cliquant à côté.
Future<void> showSettingsMenu(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => const _SettingsDialog(),
  );
}

// ---------- Mesures relevées sur settings_menu.png (3840 × 2160) ----------
// L'image est grande et presque toute transparente : seul le cadre
// compte. On place donc tout par rapport au CADRE (bord doré extérieur :
// x 1044 → 2796, y 482 → 1678, soit 1752 × 1196 px), en FRACTIONS du
// cadre (0 = bord gauche / haut, 1 = bord droit / bas).

/// Le cadre dans l'image, en pixels de l'image.
const Rect _settingsFrame = Rect.fromLTRB(1044, 482, 2796, 1678);

/// Taille totale de l'image, en pixels.
const Size _settingsImage = Size(3840, 2160);

/// Zone du titre « Paramètres » (en fractions du cadre).
const Rect _titleArea = Rect.fromLTRB(0.10, 0.03, 0.90, 0.18);

/// Colonne de gauche (thèmes, tri, compte) : du bord gauche au trait
/// vertical (trait à x ≈ 1691 dans l'image). Bord gauche à 0.07 (et non
/// collé au cadre) : la colonne est un peu décalée vers la droite, loin
/// des ornements dorés du bord.
const Rect _leftArea = Rect.fromLTRB(0.07, 0.20, 0.35, 0.90);

/// Colonne de droite (gestion des designs) : du trait au bord droit.
const Rect _rightArea = Rect.fromLTRB(0.39, 0.20, 0.96, 0.90);

/// La fenêtre des paramètres. Elle écoute SettingsProvider (watch) : quand
/// on change le thème ou le tri, elle se redessine avec le nouveau choix.
class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog();

  @override
  Widget build(BuildContext context) {
    final SettingsProvider settings = context.watch<SettingsProvider>();

    // Largeur du CADRE : 760 px au plus, sans dépasser l'écran (90 % de
    // sa largeur, et de sa hauteur une fois convertie en largeur)
    final Size screen = MediaQuery.sizeOf(context);
    final double frameRatio = _settingsFrame.width / _settingsFrame.height;
    double width = 760;
    if (width > screen.width * 0.9) {
      width = screen.width * 0.9;
    }
    if (width > screen.height * 0.9 * frameRatio) {
      width = screen.height * 0.9 * frameRatio;
    }
    final double height = width / frameRatio;

    // L'image entière, à l'échelle du cadre : elle déborde du cadre
    // (parties transparentes), d'où les positions négatives
    final double scale = width / _settingsFrame.width;

    /// Place [child] dans la zone [area] (fractions du cadre).
    Widget placed(Rect area, Widget child) => Positioned(
      left: area.left * width,
      top: area.top * height,
      width: area.width * width,
      height: area.height * height,
      child: child,
    );

    return Dialog(
      // Pas de fond ni d'ombre : c'est l'image qui fait la fenêtre
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none, // l'image dépasse du cadre (transparent)
          children: [
            // ── Le fond : cadre doré + trait vertical ──
            Positioned(
              left: -_settingsFrame.left * scale,
              top: -_settingsFrame.top * scale,
              width: _settingsImage.width * scale,
              height: _settingsImage.height * scale,
              child: Image.asset(
                themedAsset('settings_menu.png', settings.appTheme),
                fit: BoxFit.fill,
                // Décodée à la taille affichée (voir decodeWidth) : ~5 Mo
                // de mémoire au lieu de ~33 Mo pour l'image 3840 × 2160
                cacheWidth: decodeWidth(context, _settingsImage.width * scale),
              ),
            ),
            // ── Titre ──
            placed(_titleArea, const Center(child: _UnderlinedTitle('Paramètres'))),
            // ── Colonne de gauche ──
            // (Défile si la fenêtre est trop petite : elle est bien remplie)
            placed(
              _leftArea,
              SingleChildScrollView(child: _LeftColumn(settings: settings)),
            ),
            // ── Colonne de droite ──
            placed(_rightArea, const _DesignColumn()),
          ],
        ),
      ),
    );
  }
}

/// Grand titre souligné des fenêtres « Paramètres » et « Ajouter » :
/// texte doré dans la police des grands titres (34 px, sans gras), et
/// dessous le même trait doré aux bouts arrondis que sous le nom des
/// dossiers (voir FramedPage), un peu plus large que le mot, collé
/// presque au bas des lettres.
class _UnderlinedTitle extends StatelessWidget {
  final String label;
  const _UnderlinedTitle(this.label);

  /// Le trait dépasse du mot de chaque côté de cette longueur.
  static const double _overhang = 16;

  /// Épaisseur du trait.
  static const double _thickness = 3;

  /// Remontée du trait vers le mot, en px. Sous le texte, Flutter garde
  /// un espace vide (pour les jambages : p, q…) : on remonte le trait
  /// dans cet espace. Plus grand = plus près des lettres.
  static const double _lift = 8;

  @override
  Widget build(BuildContext context) {
    final Color gold = MenuLook.accent(context);
    // FittedBox : si la zone est trop petite (petit écran), le titre
    // rapetisse au lieu de déborder
    return FittedBox(
      fit: BoxFit.scaleDown,
      // IntrinsicWidth : la colonne prend la largeur du mot (plus le
      // dépassement), et le trait (étiré) la même largeur
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _overhang),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: gold,
                  fontSize: 34,
                  fontFamily: MenuLook.titleFont, // police des grands titres
                ),
              ),
            ),
            // Le trait, aux bouts arrondis, remonté de [_lift] vers le mot
            // (Transform.translate le déplace sans changer la mise en page)
            Transform.translate(
              offset: const Offset(0, -_lift),
              child: Container(
                height: _thickness,
                decoration: BoxDecoration(
                  color: gold,
                  borderRadius: BorderRadius.circular(_thickness),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Titre de section des paramètres (« Thèmes », « Trier »…) : en doré.
class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle(this.label);

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: MenuLook.accent(context),
      fontSize: 18,
      fontWeight: FontWeight.bold,
    ),
  );
}

/// Texte normal des paramètres : en blanc.
const TextStyle _whiteText = TextStyle(color: Colors.white, fontSize: 14);

/// Séparation entre deux sections de la colonne de gauche : le trait doré
/// des menus (limit.png), avec 16 px d'espace au-dessus et en dessous
/// pour bien écarter les sections, et une petite marge de 8 px sur les
/// côtés (la colonne est étroite).
const Widget _sectionLine = MenuDivider(spacing: 16, indent: 8);

//////////////////////////////////////////////////////
//          COLONNE DE GAUCHE : THÈME, TRI, COMPTE  //
//////////////////////////////////////////////////////

class _LeftColumn extends StatelessWidget {
  final SettingsProvider settings;
  const _LeftColumn({required this.settings});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Thèmes : un rond marbré par thème ──
        // Thème bloqué en sombre (SettingsProvider.themeLocked) : la
        // section reste visible mais grisée (à moitié transparente) et
        // ne réagit plus aux clics (IgnorePointer).
        const _SectionTitle('Thèmes'),
        const SizedBox(height: 8),
        IgnorePointer(
          ignoring: SettingsProvider.themeLocked,
          child: Opacity(
            opacity: SettingsProvider.themeLocked ? 0.4 : 1,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ThemeDot(
                  texture: IconTextures.lightMarble,
                  label: 'Clair',
                  selected: settings.appTheme == AppTheme.light,
                  onTap: () => settings.setTheme(AppTheme.light),
                ),
                _ThemeDot(
                  texture: IconTextures.darkMarble,
                  label: 'Sombre',
                  selected: settings.appTheme == AppTheme.dark,
                  onTap: () => settings.setTheme(AppTheme.dark),
                ),
              ],
            ),
          ),
        ),
        _sectionLine,

        // ── Trier : menu déroulant ──
        // Fermé, il montre le tri choisi ; au clic, il se déroule et
        // présente toutes les options.
        const _SectionTitle('Trier'),
        DropdownButton<SortMode>(
          value: settings.sortMode,
          isExpanded: true, // prend toute la largeur de la colonne
          dropdownColor: const Color(0xFF252632), // marbre sombre uni
          style: _whiteText,
          iconEnabledColor: Colors.white,
          underline: const SizedBox.shrink(), // pas de trait sous le menu
          items: [
            for (final SortMode mode in SortMode.values)
              DropdownMenuItem(value: mode, child: Text(mode.label)),
          ],
          onChanged: (mode) {
            if (mode != null) settings.setSortMode(mode);
          },
        ),
        // ── Montrer ou masquer le tutoriel ──
        // Une ligne basse (24 px) : la colonne est presque pleine. Un clic
        // n'importe où sur la ligne change la case.
        InkWell(
          onTap: () => settings.setShowTutorial(!settings.showTutorial),
          child: Row(
            children: [
              const Expanded(child: Text('Afficher le tutoriel', style: _whiteText)),
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: settings.showTutorial,
                  onChanged: (show) => settings.setShowTutorial(show ?? true),
                ),
              ),
            ],
          ),
        ),
        // ── Restaurer une copie de la base ──
        // Une ligne basse aussi (20 px) : ouvre la liste des copies par
        // date (voir restore_backup_dialog.dart).
        InkWell(
          onTap: () => showRestoreBackup(context),
          child: const Row(
            children: [
              Expanded(child: Text('Restaurer une copie', style: _whiteText)),
              // Même largeur que la case du dessus : bien alignés
              SizedBox(
                width: 24,
                child: Icon(Icons.history, color: Colors.white, size: 18),
              ),
            ],
          ),
        ),
        _sectionLine,

        // ── Compte : texte seulement pour l'instant ──
        // Le stylo doré à droite du titre ne fait rien (à venir).
        Row(
          children: [
            const _SectionTitle('Compte'),
            const Spacer(),
            IconButton(
              icon: Icon(Icons.edit, color: MenuLook.accent(context)),
              tooltip: 'Modifier le compte (à venir)',
              onPressed: () {}, // ne fait rien pour l'instant
            ),
          ],
        ),
        const Text('Nom d\'utilisateur : …', style: _whiteText),
        const SizedBox(height: 4),
        const Text('E-mail : …', style: _whiteText),
      ],
    );
  }
}

/// Un rond de thème : rempli du marbre du thème, entouré de doré. Le
/// thème actif a un bord doré plus épais.
class _ThemeDot extends StatelessWidget {
  final IconTexture texture;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeDot({
    required this.texture,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const double size = 38; // diamètre du rond (réduit : 44 → 38)
    // Texture décodée petite (pas les 3840 px de l'image)
    final int pixels = (size * MediaQuery.devicePixelRatioOf(context) * 2)
        .ceil();
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            image: DecorationImage(
              image: ResizeImage(AssetImage(texture.asset), width: pixels),
              fit: BoxFit.cover,
            ),
            border: Border.all(
              color: MenuLook.accent(context),
              width: selected ? 4 : 1.5,
            ),
          ),
        ),
      ),
    );
  }
}

//////////////////////////////////////////////////////
//      COLONNE DE DROITE : GESTION DES DESIGNS     //
//////////////////////////////////////////////////////

/// Un objet de « Gestion des designs » : son icône par défaut, son nom,
/// et ce qu'un clic ouvre ([open] : sa fenêtre de gestion).
typedef _DesignEntry = ({
  Widget icon,
  String label,
  Future<void> Function(BuildContext context) open,
});

class _DesignColumn extends StatelessWidget {
  const _DesignColumn();

  /// Taille des icônes (agrandies : 56 → 72).
  static const double _iconSize = 72;

  /// Ouvre la fenêtre de gestion des images [what] (voir graphism_manager).
  static Future<void> Function(BuildContext) _manager(ManagedGraphism what) =>
      (context) => showGraphismManager(context, what);

  @override
  Widget build(BuildContext context) {
    // Les objets, dans l'ordre du croquis. Icônes dans leurs couleurs
    // par défaut (comme un objet tout juste créé).
    final List<_DesignEntry> entries = [
      (
        icon: ObjectIcon(
          kind: ObjectKind.folder,
          style: newObjectStyle(ObjectKind.folder)!,
          size: _iconSize,
        ),
        label: 'Dossier',
        open: _manager(ManagedGraphism.folder),
      ),
      (
        icon: ObjectIcon(
            kind: ObjectKind.note,
            style: newObjectStyle(ObjectKind.note)!,
            size: _iconSize),
        label: 'Note',
        open: _manager(ManagedGraphism.note),
      ),
      (
        icon: ObjectIcon(
          kind: ObjectKind.sheet,
          style: newObjectStyle(ObjectKind.sheet)!,
          size: _iconSize,
        ),
        label: 'Fiche',
        open: _manager(ManagedGraphism.sheet),
      ),
      // Rubrique : rouleau, ruban et sceaux (les cartes n'ont plus de
      // designs à gérer : une boussole, une couleur)
      (
        icon: ObjectIcon(
          kind: ObjectKind.rubric,
          style: newObjectStyle(ObjectKind.rubric)!,
          size: _iconSize,
        ),
        label: 'Rubrique',
        open: _manager(ManagedGraphism.rubric),
      ),
      (
        icon: ObjectIcon(
          kind: ObjectKind.pin,
          style: newObjectStyle(ObjectKind.pin)!,
          size: _iconSize,
        ),
        label: 'Épingle',
        open: _manager(ManagedGraphism.pin),
      ),
      (
        // L'étoile ronde pleine (blanche), dans la couleur de remplissage
        // par défaut des jauges
        icon: Image.asset(
          'lib/graphism/rating/etoile_ronde_full.png',
          width: _iconSize,
          height: _iconSize,
          color: const Color(RatingZone.defaultFillColor),
          colorBlendMode: BlendMode.modulate,
        ),
        label: 'Jauge',
        open: _manager(ManagedGraphism.rating),
      ),
      (
        // Pas d'image de zone photo : icône Flutter provisoire
        icon: const Icon(
          Icons.image_outlined,
          color: Colors.white,
          size: _iconSize,
        ),
        label: 'Zone photo',
        open: _manager(ManagedGraphism.photoZone),
      ),
      (
        // Une étiquette : icône Flutter provisoire, en blanc
        icon: const Icon(Icons.sell, color: Colors.white, size: _iconSize),
        label: 'Étiquettes',
        open: showTagManager, // voir tag_manager.dart
      ),
    ];

    // Par lignes de 3 (la dernière ligne complétée par du vide, pour que
    // ses icônes restent alignées à gauche, sous les autres)
    const int perRow = 3;
    return Column(
      children: [
        const _SectionTitle('Gestion des designs'),
        // Petit espace sous le titre (2 px) : sans défilement, les 3
        // lignes d'icônes doivent tenir pile dans le cadre
        const SizedBox(height: 2),
        for (int i = 0; i < entries.length; i += perRow)
          Row(
            children: [
              for (int j = i; j < i + perRow; j++)
                Expanded(
                  child: j < entries.length
                      ? _DesignTile(entry: entries[j])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
      ],
    );
  }
}

/// Une tuile de « Gestion des designs » : l'icône, le nom en blanc
/// dessous. Clic : ouvre la fenêtre de gestion PAR-DESSUS les paramètres
/// (on y revient en la fermant).
class _DesignTile extends StatelessWidget {
  final _DesignEntry entry;
  const _DesignTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => entry.open(context),
          borderRadius: BorderRadius.circular(12),
          hoverColor: Colors.white.withValues(alpha: 0.08),
          splashColor: Colors.white.withValues(alpha: 0.15),
          child: Padding(
            // Marge réduite (8 → 4) pour que les 3 lignes d'icônes
            // agrandies tiennent dans le cadre
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                entry.icon,
                const SizedBox(height: 2),
                Text(
                  entry.label,
                  textAlign: TextAlign.center,
                  style: _whiteText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

//////////////////////////////////////////////////////
//                 BOUTON « + »                     //
//////////////////////////////////////////////////////

/// Un choix de la fenêtre « Ajouter » : la valeur renvoyée, son icône
/// (blanche, de taille [addIconSize]), son texte.
typedef AddChoice<T> = ({T value, Widget icon, String label});

/// Taille des icônes de la fenêtre « Ajouter ».
const double addIconSize = 80;

/// Largeur d'une case de la fenêtre « Ajouter » (icône + nom).
const double _addTileWidth = 120;

// ---------- Mesures relevées sur add_menu_home.png (1012 × 1144) ----------

/// Taille de l'image add_menu_home.png, en pixels (pour garder ses
/// proportions à l'écran).
const Size _addHomeImage = Size(1012, 1144);

/// Zone où l'on place le contenu (titre + choix) dans add_menu_home.png,
/// en FRACTIONS de l'image (0 = bord gauche / haut, 1 = bord droit / bas) :
/// le fond sombre, sans les petits carrés dorés des coins (ils avancent
/// jusqu'à x ≈ 120 et y ≈ 115 px).
const Rect _addHomeArea = Rect.fromLTRB(0.13, 0.11, 0.87, 0.89);

/// Largeur maximale de la fenêtre avec image de fond, en px.
const double _addHomeMaxWidth = 420;

/// Fenêtre « Ajouter », au milieu de l'écran (bouton + de l'accueil et
/// des dossiers).
/// - en haut : le titre « Ajouter », souligné ;
/// - dessous : les choix en grille (grosse icône, nom en blanc dessous),
///   chaque case de la même largeur.
/// [rowLengths] : nombre de choix sur chaque ligne (ex. [2, 3] : 2 sur
/// la 1re ligne, 3 sur la 2e) ; null = 2 par ligne. Chaque ligne est
/// centrée.
/// [background] : nom d'une image du thème (ex. 'add_menu_home.png',
/// voir themedAsset) qui sert de fenêtre ; le contenu est placé dans son
/// cadre (zone [_addHomeArea]). null = le cadre des menus (bord doré,
/// fond sombre, voir MenuFrame), à la taille du contenu.
/// Retourne la valeur du choix cliqué (null si fermée sans choix, en
/// cliquant à côté).
Future<T?> showAddDialog<T>(
  BuildContext context,
  List<AddChoice<T>> choices, {
  List<int>? rowLengths,
  String? background,
}) {
  // Les choix, découpés en lignes ([rowLengths], ou 2 par ligne)
  final List<List<AddChoice<T>>> rows = [];
  int start = 0;
  int line = 0;
  while (start < choices.length) {
    final int length = (rowLengths != null && line < rowLengths.length) ? rowLengths[line] : 2;
    final int end = start + length > choices.length ? choices.length : start + length;
    rows.add(choices.sublist(start, end));
    start = end;
    line++;
  }

  return showDialog<T>(
    context: context,
    builder: (dialogContext) {
      // Le contenu : titre + choix (le même avec ou sans image de fond)
      final Widget content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Le titre « Ajouter », souligné comme « Paramètres »
          const _UnderlinedTitle('Ajouter'),
          // Les choix, ligne par ligne (cases de largeur fixe)
          for (final List<AddChoice<T>> row in rows)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final AddChoice<T> choice in row)
                  SizedBox(
                    width: _addTileWidth,
                    child: _AddTile(
                      choice: choice,
                      onTap: () => Navigator.pop(dialogContext, choice.value),
                    ),
                  ),
              ],
            ),
        ],
      );

      // Pas d'image : le cadre des menus, à la taille du contenu
      if (background == null) {
        return FramedDialog.custom(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: content,
          ),
        );
      }

      // Avec image : la fenêtre a les proportions de l'image
      return _ImageAddDialog(background: background, child: content);
    },
  );
}

/// Fenêtre « Ajouter » dessinée par une image (ex. add_menu_home.png,
/// cadre doré déjà dessiné) : l'image en fond, [child] centré dans son
/// cadre (zone [_addHomeArea]).
class _ImageAddDialog extends StatelessWidget {
  /// Nom de l'image dans le dossier du thème (voir themedAsset).
  final String background;

  /// Le contenu (titre + choix).
  final Widget child;

  const _ImageAddDialog({required this.background, required this.child});

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = context.read<SettingsProvider>().appTheme;

    // Largeur : 420 px au plus, sans dépasser l'écran (90 % de sa
    // largeur, et de sa hauteur une fois convertie en largeur)
    final Size screen = MediaQuery.sizeOf(context);
    final double ratio = _addHomeImage.width / _addHomeImage.height;
    double width = _addHomeMaxWidth;
    if (width > screen.width * 0.9) width = screen.width * 0.9;
    if (width > screen.height * 0.9 * ratio) width = screen.height * 0.9 * ratio;
    final double height = width / ratio;

    return Dialog(
      // Pas de fond ni d'ombre : c'est l'image qui fait la fenêtre
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            // ── Le fond : l'image entière ──
            Positioned.fill(
              child: Image.asset(
                themedAsset(background, theme),
                fit: BoxFit.fill,
                // Décodée à la taille affichée (voir decodeWidth)
                cacheWidth: decodeWidth(context, width),
              ),
            ),
            // ── Le contenu, centré dans le cadre ──
            Positioned(
              left: _addHomeArea.left * width,
              top: _addHomeArea.top * height,
              width: _addHomeArea.width * width,
              height: _addHomeArea.height * height,
              // Rétréci si la fenêtre est petite (petit écran), jamais agrandi
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une tuile de la fenêtre « Ajouter » : l'icône blanche, le nom en
/// blanc dessous. Au survol : curseur main et fond blanc très léger.
class _AddTile<T> extends StatelessWidget {
  final AddChoice<T> choice;
  final VoidCallback onTap;

  const _AddTile({required this.choice, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          hoverColor: Colors.white.withValues(alpha: 0.08),
          splashColor: Colors.white.withValues(alpha: 0.15),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                choice.icon,
                const SizedBox(height: 8),
                Text(
                  choice.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
