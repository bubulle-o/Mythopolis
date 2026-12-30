import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/map_pin.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
import 'package:mythopolis/screens/widgets/tag_pill.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';

export 'package:mythopolis/utils/icon_catalog.dart' show ObjectKind;


//////////////////////////////////////////////////////
//          ICÔNES COLORIÉES DES OBJETS             //
//////////////////////////////////////////////////////

// Les images sont dans lib/graphism/icon_objets/ ; les designs et leurs
// couches sont trouvés d'après le nom des images (voir IconCatalog).
//
// Les images à colorier sont en blanc / gris. Elles sont coloriées par
// MULTIPLICATION (BlendMode.modulate), comme les jauges à colorier :
// le blanc devient exactement la couleur choisie, les gris des nuances
// plus foncées de cette couleur, la transparence est gardée.
//
// Toutes les images d'une icône ont la même taille (carrée) : elles se
// superposent exactement.

/// Dossier des images des icônes.
const String _folder = IconCatalog.folder;

/// Les rubriques sont dessinées un peu plus petites que les autres icônes
/// (88 % de leur case, centrées) : leur dessin remplit plus l'image.
const double _rubricScale = 0.88;

/// Les couches d'une rubrique, réduites et centrées dans leur case [size].
Widget _rubricIcon(double size, List<Widget> Function(double layerSize) layers) {
  return SizedBox(
    width: size,
    height: size,
    child: Center(
      child: SizedBox.square(
        dimension: size * _rubricScale,
        child: Stack(children: layers(size * _rubricScale)),
      ),
    ),
  );
}

/// Le timbre d'une template de rubrique occupe 90 % de la hauteur de sa
/// case (comme le chevalet des templates de fiche) : l'image, elle, est
/// rognée au plus près (448 × 499 px).
const double _stampScale = 0.9;

/// Un rond qui accueille une icône globale : son centre et son rayon
/// (l'intérieur de l'anneau gris), en fractions de la case de l'image.
typedef _Disc = ({double x, double y, double radius});

/// Le rond du sceau par défaut (mesuré sur rubric_sceau_default.png).
const _Disc _sealDisc = (x: 0.5352, y: 0.4609, radius: 0.0742);

/// Le rond du timbre (mesuré sur template_rubric.png).
const _Disc _stampDisc = (x: 0.5, y: 0.502, radius: 0.2114);

/// Assombrissement de l'icône posée sur un sceau : c'est le gris EXACT du
/// cercle dans rubric_sceau_default.png (176, 176, 176). L'icône et le
/// cercle, multipliés par la couleur (ou la texture) du sceau, ont donc
/// toujours la même teinte.
const Color _sealIconShade = Color(0xFFB0B0B0);

/// Taille d'une icône globale dans son rond : son plus long côté, en
/// nombre de rayons. Un peu plus grande sur le sceau, tout petit dans la
/// grille (au-delà de 1,5, le manche de la hache touche le cercle).
const double _stampIconScale = 1.35;
const double _sealIconScale = 1.48;

/// Les icônes globales agrandies dans leur rond (sceau et timbre), par
/// design : 1.3 = 30 % plus grande. Le pentagramme est rond : il peut
/// remplir presque tout le rond sans toucher le cercle.
const Map<String, double> _iconZooms = {
  '${IconCatalog.globalPrefix}pentagramme': 1.3,
};

/// Pins : taille d'une icône globale posée sur un fond, en fraction du pin.
const double _pinIconScale = 0.65;

/// Épaississement des traits de l'icône sur le sceau, en pixels : dans la
/// grille elle ne fait que 11 px, et ses traits fins ne se verraient pas.
/// (En pixels, et non en proportion : l'icône affichée en grand, dans
/// « Design… », garde presque ses traits d'origine. Au-delà de 0,3, elle
/// devient une tache.)
const double _sealIconBold = 0.25;

/// L'icône globale [asset], de la couleur [color], au milieu du rond
/// [disc] d'une image affichée dans une case de [size].
/// [scale] : sa taille, en nombre de rayons du rond ;
/// [shade] : gris par lequel la couleur est assombrie (null = non) ;
/// [bold] : épaississement des traits, en pixels (0 = aucun).
Widget _iconInDisc(String asset, _Disc disc, double size, int color,
    {required double scale, Color? shade, double bold = 0}) {
  final double side = disc.radius * scale * size;
  final Widget image = _Layer(asset, side, color, null, shade: shade);
  // Traits épaissis : la même image, dessinée 5 fois, au milieu et un peu
  // décalée vers chaque coin. La teinte ne change pas, les traits trop
  // fins (donc presque transparents) redeviennent pleins.
  final Widget icon = bold == 0
      ? image
      : Stack(clipBehavior: Clip.none, children: [
          image,
          for (final double dx in [-bold, bold])
            for (final double dy in [-bold, bold])
              Transform.translate(offset: Offset(dx, dy), child: image),
        ]);
  return Positioned(
    left: disc.x * size - side / 2,
    top: disc.y * size - side / 2,
    child: icon,
  );
}

/// L'icône Flutter des calendriers, pour les petits menus. (Dans la grille :
/// un dessin, voir [_calendarLayers].)
const IconData calendarIcon = Icons.calendar_month;

/// Le « nom » de l'icône des frises, pour les menus et les boutons. Elle
/// n'est jamais montrée telle quelle : [SmallIcon] dessine frise.png à sa
/// place.
const IconData timelineIcon = Icons.timeline;

/// L'image des frises : un rond et une flèche, blancs, rognés au plus près
/// (480 × 177 px : en largeur, pas carrée).
const String _timelineImage = '$_folder/frise.png';

/// Dans la grille, la frise occupe 90 % de la largeur de sa case.
const double _timelineScale = 0.9;

/// Une petite icône de menu ou de bouton : l'icône Flutter [icon], sauf
/// pour les frises ([timelineIcon]), qui ont leur image.
/// [size] et [color] : si absents, ceux du bouton autour, comme pour Icon.
class SmallIcon extends StatelessWidget {
  final IconData icon;
  final double? size;
  final Color? color;

  const SmallIcon(this.icon, {super.key, this.size, this.color});

  @override
  Widget build(BuildContext context) {
    if (icon != timelineIcon) return Icon(icon, size: size, color: color);
    // Taille et couleur que le bouton donne à ses icônes
    final IconThemeData theme = IconTheme.of(context);
    final Color tint = color ?? theme.color ?? Colors.white;
    return _layer(_timelineImage, size ?? theme.size ?? 24, tint.toARGB32());
  }
}

/// Le carré vide au milieu de la pellicule (scene.png) : son début, à gauche
/// et en haut, et son côté, en fractions de la case. (Mesuré sur l'image, et
/// agrandi d'un rien : l'image de la scène passe sous le bord.)
const double _filmHoleStart = 0.2;
const double _filmHoleSide = 0.6;

/// Les couches d'une scène : son image [image] (null = aucune) dans le carré
/// de la pellicule, puis la pellicule, coloriée de [color].
List<Widget> _sceneLayers(double size, int color, String? image) => [
      if (image != null)
        Positioned(
          left: size * _filmHoleStart,
          top: size * _filmHoleStart,
          child: _layer(image, size * _filmHoleSide),
        ),
      _layer('$_folder/scene.png', size, color),
    ];

/// Les 2 couches d'un calendrier, du fond vers l'avant : la bande du haut
/// (coloriée de [bandColor]), puis le calendrier et ses anneaux (toujours
/// blancs).
List<Widget> _calendarLayers(double size, int bandColor) => [
      _layer('$_folder/calendar_up.png', size, bandColor),
      _layer('$_folder/calendar.png', size), // pas de couleur
    ];

/// Les 2 couches d'un dictionnaire, du fond vers l'avant : l'encrier
/// (jamais colorié), puis la plume (coloriée de [quillColor]).
/// Les images ne sont pas carrées (rognées au plus près, 390 × 670 px) :
/// dans la case carrée, elles prennent toute la hauteur (BoxFit.contain
/// de _Layer) et sont centrées en largeur. Une marge est déjà dans les
/// images pour que le dessin occupe 90 % de la hauteur, comme le
/// chevalet des templates.
List<Widget> _dictionaryLayers(double size, int quillColor) => [
      _layer('$_folder/dictionary_ink.png', size), // pas de couleur
      _layer('$_folder/dictionary_quill.png', size, quillColor),
    ];


/// Ouvre la fenêtre de choix de couleur (la même que pour le texte) pour
/// une couleur d'icône. Retourne la couleur choisie en ARGB (entier,
/// comme en base), ou null si annulé.
/// Les textures (doré, marbres : voir IconTextures) sont aussi proposées ;
/// avec [allowTransparent], « transparent » aussi (rond gris barré, voir
/// IconCatalog.canBeTransparent).
Future<int?> pickIconColor(BuildContext context, {
  required String title,
  required int current,
  bool allowTransparent = false,
}) async {
  // Couche texturée : la fenêtre part de la couleur unie la plus proche
  final int start = IconTextures.of(current)?.plain ?? current;
  final Color? color = await ColorChoiceDialog.show(context,
      title: title,
      initial: Color(start),
      allowTextures: true,
      allowTransparent: allowTransparent);
  return color?.toARGB32();
}


/// Un rond de couleur d'icône (menus des couleurs) : rempli de la
/// texture si la couleur est une texture (doré, marbre), sinon de la
/// couleur. Transparent ([kNoColor]) : un rond gris barré.
class IconColorDot extends StatelessWidget {
  final int color;
  final double size;

  const IconColorDot({super.key, required this.color, this.size = 30});

  @override
  Widget build(BuildContext context) {
    if (color == kNoColor.toARGB32()) return TransparentDot(size: size);
    final Color border = Theme.of(context).colorScheme.outline;
    final IconTexture? texture = IconTextures.of(color);
    if (texture != null) {
      return TextureSwatch(texture: texture, size: size, borderColor: border);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color(color),
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
      ),
    );
  }
}


/// Une couche d'icône : une image, coloriée par [color] si non null
/// (multiplication, ou [blend] si donné).
Widget _layer(String asset, double size, [int? color, BlendMode? blend]) =>
    _Layer(asset, size, color, blend);

/// Une couche d'icône, nette :
/// les images font 768 à 1280 px, affichées vers 110 px. Réduites d'un
/// coup au dessin, elles paraissent pixélisées (bords en escalier). On
/// les fait donc DÉCODER directement à la taille d'affichage (cacheWidth,
/// en pixels réels de l'écran), avec un filtre de qualité : l'image est
/// ensuite dessinée quasiment pixel pour pixel.
class _Layer extends StatelessWidget {
  final String asset;
  final double size;
  final int? color;
  final BlendMode? blend;

  /// Gris par lequel la couleur (ou la texture) est assombrie (null = non).
  /// Ne PAS le remplacer par un widget ColorFiltered autour de l'image :
  /// sous Windows, il n'a plus d'effet dès qu'une texture (ShaderMask) est
  /// à l'écran, et l'icône devient invisible sur son sceau.
  final Color? shade;

  const _Layer(this.asset, this.size, this.color, this.blend, {this.shade});

  /// La couleur [base], assombrie par [shade] (multiplication, comme les
  /// gris des images : blanc = inchangé).
  Color _shaded(Color base) {
    final Color? gray = shade;
    if (gray == null) return base;
    return Color.from(
      alpha: base.a,
      red: base.r * gray.r,
      green: base.g * gray.g,
      blue: base.b * gray.b,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Pixels réels : taille × densité de l'écran (ex. 1,5 sur Windows à 150 %)
    final int pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();

    // Couche TEXTURÉE (doré, marbre) : l'image sans couleur, puis la
    // texture posée dessus par multiplication (comme une couleur : les
    // gris du dessin deviennent une texture plus foncée, la transparence
    // est gardée)
    final IconTexture? texture = color == null ? null : IconTextures.of(color!);
    if (texture != null) {
      if (!IconTextures.isLoaded(texture)) {
        // Image pas (encore) chargée : la couleur unie la plus proche
        return _Layer(asset, size, texture.plain, blend, shade: shade);
      }
      return ShaderMask(
        blendMode: BlendMode.modulate,
        shaderCallback: (bounds) => IconTextures.shaderFor(texture, bounds)!,
        // (assombrie : l'image blanche devient d'abord grise)
        child: _image(pixels, shade, shade == null ? null : BlendMode.modulate),
      );
    }

    return _image(
      pixels,
      color == null ? null : _shaded(Color(color!)),
      color == null ? null : (blend ?? BlendMode.modulate),
    );
  }

  /// L'image de la couche : asset (image de l'appli, « lib/… ») ou
  /// fichier (image ajoutée par l'utilisateur, voir UserGraphism).
  Widget _image(int pixels, Color? tint, BlendMode? tintMode) {
    if (UserGraphism.isUserFile(asset)) {
      return Image.file(
        File(asset),
        width: size,
        height: size,
        fit: BoxFit.contain,
        cacheWidth: pixels > 0 ? pixels : null,
        filterQuality: FilterQuality.high,
        color: tint,
        colorBlendMode: tintMode,
        // Image supprimée entre-temps : image « introuvable » (pas
        // coloriée), à la taille de l'icône
        errorBuilder: (context, error, stackTrace) => ImageNotFound(width: size, height: size),
      );
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      cacheWidth: pixels > 0 ? pixels : null,
      filterQuality: FilterQuality.high,
      color: tint,
      colorBlendMode: tintMode,
    );
  }
}


//////////////////////////////////////////////////////
//                COULEURS PAR DÉFAUT               //
//////////////////////////////////////////////////////

// Les couleurs par défaut (blanc, puis dégradé, selon le thème) sont
// définies dans utils/default_icon_colors.dart.

/// Les couleurs réellement utilisées pour une icône : celles enregistrées,
/// complétées par les couleurs par défaut du thème actif s'il en manque
/// (ex. liste vide). « Transparent » ne vaut que pour un fond qui a le droit
/// de l'être (ex. jamais le pied d'une carte) : sinon, couleur par défaut.
List<int> resolvedColors(ObjectKind kind, IconStyle style) {
  final int count = IconCatalog.colorCount(kind, style.design);
  final List<int> defaults = newIconColors(kind, style.design);

  /// La couleur enregistrée numéro [i] est-elle utilisable ?
  bool isUsable(int i) =>
      i < style.colors.length &&
      (style.colors[i] != kNoColor.toARGB32() ||
          IconCatalog.canBeTransparent(kind, style.design, i));

  return [
    for (int i = 0; i < count; i++) isUsable(i) ? style.colors[i] : defaults[i],
  ];
}

/// Nouvelle apparence quand on change de design : les couleurs actuelles
/// sont gardées si le nouveau design a autant de couches ; sinon,
/// couleurs par défaut du thème actif.
IconStyle styleForDesign(ObjectKind kind, IconStyle current, String design) {
  final List<int> colors = resolvedColors(kind, current);
  return colors.length == IconCatalog.colorCount(kind, design)
      // (Relues pour le nouveau design : il n'a peut-être pas de fond
      // transparent, voir resolvedColors)
      ? IconStyle(design, resolvedColors(kind, IconStyle(design, colors)))
      : IconStyle(design, newIconColors(kind, design));
}

/// Le design d'un NOUVEL objet de type [kind] (null pour la template, qui
/// n'a pas de design). (Carte : le globe Europe et Afrique.)
String? defaultDesignOf(ObjectKind kind) => switch (kind) {
      ObjectKind.folder => Folder.defaultIconDesign,
      ObjectKind.note => Note.defaultIconDesign,
      ObjectKind.sheet => Sheet.defaultIconDesign,
      ObjectKind.map => MapModel.defaultIconDesign,
      ObjectKind.rubric => Rubric.defaultIconDesign,
      ObjectKind.rubricTemplate => RubricTemplate.defaultIconDesign,
      ObjectKind.pin => MapPin.defaultIconDesign,
      ObjectKind.sheetTemplate ||
      ObjectKind.dictionary ||
      ObjectKind.calendar ||
      ObjectKind.timeline ||
      ObjectKind.scene => null,
    };

/// L'apparence d'un NOUVEL objet de type [kind] : son design par défaut
/// et les couleurs par défaut du thème actif (null pour la template).
IconStyle? newObjectStyle(ObjectKind kind) {
  final String? design = defaultDesignOf(kind);
  return design == null ? null : IconStyle(design, newIconColors(kind, design));
}


//////////////////////////////////////////////////////
//                 ICÔNE D'UN OBJET                 //
//////////////////////////////////////////////////////

/// Le type d'icône d'un objet (null si inconnu).
ObjectKind? kindOf(Object item) => switch (item) {
      Folder() => ObjectKind.folder,
      Note() => ObjectKind.note,
      Sheet() => ObjectKind.sheet,
      MapModel() => ObjectKind.map,
      Rubric() => ObjectKind.rubric,
      SheetTemplate() => ObjectKind.sheetTemplate,
      RubricTemplate() => ObjectKind.rubricTemplate,
      Dictionary() => ObjectKind.dictionary,
      Calendar() => ObjectKind.calendar,
      Timeline() => ObjectKind.timeline,
      Scene() => ObjectKind.scene,
      _ => null,
    };

/// L'apparence de l'icône d'un objet (null si inconnu).
/// Template : pas de design, une couleur (le canva).
IconStyle? styleOf(Object item) => switch (item) {
      final Folder f => f.iconStyle,
      final Note n => n.iconStyle,
      final Sheet s => s.iconStyle,
      final MapModel m => m.iconStyle,
      final Rubric r => r.iconStyle,
      final SheetTemplate t => IconStyle('', [t.canvasColor]),
      // Template de rubrique : icône au centre + couleur du timbre
      final RubricTemplate t => t.iconStyle,
      // Dictionnaire : une couleur, celle de la plume (aucune = celle par
      // défaut du thème, voir resolvedColors)
      final Dictionary d => IconStyle('', d.color == null ? [] : [d.color!]),
      // Calendrier : une couleur, celle de l'icône (même règle)
      final Calendar c => IconStyle('', c.color == null ? [] : [c.color!]),
      // Frise, scène : pareil
      final Timeline t => IconStyle('', t.color == null ? [] : [t.color!]),
      final Scene s => IconStyle('', s.color == null ? [] : [s.color!]),
      _ => null,
    };

/// L'icône d'un objet (dossier, note, fiche, rubrique, carte, template),
/// de taille [size]. ([noteColor] : n'est plus utilisé, les notes ont
/// maintenant leur icône dessinée ; objet inconnu → icône Material
/// « note ».)
Widget objectIconOf(Object item, {double size = 24, Color? noteColor}) {
  final ObjectKind? kind = kindOf(item);
  final IconStyle? style = styleOf(item);
  if (kind == null || style == null) {
    return Icon(Icons.note, size: size, color: noteColor);
  }
  return ObjectIcon(
    kind: kind,
    style: style,
    size: size,
    image: item is Scene ? item.timelineImagePath : null,
  );
}

/// Icône d'un objet : ses couches empilées, chacune coloriée.
/// - dossier, fiche : les couches du design, chacune de sa couleur (sauf
///   les couches non coloriables, dessinées telles quelles) ;
/// - rubrique : rouleau colorié, ruban colorié, puis le sceau du design
///   (colorié s'il est coloriable) ;
/// - carte : pareil (le pied, puis le fond et le globe du design s'il y en
///   a ; un fond transparent ne se voit pas) ;
/// - frise : le rond et la flèche (frise.png), de sa couleur ;
/// - scène : son image, puis la pellicule coloriée ;
/// - calendrier : la bande du haut coloriée, puis le calendrier blanc ;
/// - template : chevalet (jamais colorié), puis le canva colorié ;
/// - template de rubrique : le timbre colorié, puis l'icône globale
///   choisie, en noir ou en blanc, dans son rond.
class ObjectIcon extends StatelessWidget {
  final ObjectKind kind;
  final IconStyle style;
  final double size;

  /// Rubrique : ne dessiner QUE le sceau (le design), sans rouleau ni
  /// ruban (fenêtre de choix du design).
  final bool sealOnly;

  /// Scène : son image personnelle, dans la pellicule (null = aucune).
  final String? image;

  const ObjectIcon({
    super.key,
    required this.kind,
    required this.style,
    this.size = 24,
    this.sealOnly = false,
    this.image,
  });

  /// Les couches du design, de taille [layerSize] : chaque couche
  /// COLORIABLE prend la couleur suivante de [colors] (la 1re couleur pour
  /// la 1re couche coloriable…) ; les autres sont dessinées telles quelles.
  List<Widget> _designLayers(List<int> colors, double layerSize) {
    int next = 0; // prochaine couleur à utiliser
    return [
      for (final IconLayer layer in IconCatalog.layers(kind, style.design))
        layer.colorable && next < colors.length
            ? _layer(layer.path, layerSize, colors[next++])
            : _layer(layer.path, layerSize),
    ];
  }

  /// Pin : les couches du design. Une icône globale posée sur un fond
  /// visible est plus petite, au milieu, pour que le fond se voie autour.
  List<Widget> _pinLayers(List<int> colors) {
    final List<Widget> layers = _designLayers(colors, size);
    final String? icon = IconCatalog.globalIcon(style.design);
    // Une seule couche = pas de fond
    if (icon == null || layers.length < 2 || colors.first == kNoColor.toARGB32()) return layers;
    final double side = size * _pinIconScale;
    return [
      layers.first, // le fond
      Positioned(
        left: (size - side) / 2,
        top: (size - side) / 2,
        child: _layer(icon, side, colors.last),
      ),
    ];
  }

  /// Rubrique : les couches du sceau, puis l'icône globale dans son rond
  /// (s'il y en a une), de la même teinte que le cercle du sceau.
  List<Widget> _sealLayers(List<int> sealColors, double layerSize) {
    final String? icon = IconCatalog.globalIcon(style.design);
    return [
      ..._designLayers(sealColors, layerSize),
      if (icon != null)
        _iconInDisc(icon, _sealDisc, layerSize, sealColors.first,
            scale: _sealIconScale * (_iconZooms[style.design] ?? 1), shade: _sealIconShade, bold: _sealIconBold),
    ];
  }

  /// Template de rubrique : le timbre, puis l'icône globale dans son rond
  /// (s'il y en a une), en noir ou en blanc selon la couleur du timbre.
  Widget _buildStamp(int stampColor) {
    final String? icon = IconCatalog.globalIcon(style.design);
    final double stampSize = size * _stampScale;
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: SizedBox.square(
          dimension: stampSize,
          child: Stack(children: [
            _layer(IconCatalog.rubricTemplateStamp, stampSize, stampColor),
            // Noir ou blanc : même règle que le texte des étiquettes
            if (icon != null)
              _iconInDisc(icon, _stampDisc, stampSize, TagPill.textColorOn(stampColor).toARGB32(),
                  scale: _stampIconScale * (_iconZooms[style.design] ?? 1)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<int> colors = resolvedColors(kind, style);
    // Template de rubrique : le timbre
    if (kind == ObjectKind.rubricTemplate) return _buildStamp(colors.first);
    // Frise : son image coloriée, centrée dans la case
    if (kind == ObjectKind.timeline) {
      return SizedBox.square(
        dimension: size,
        child: Center(child: _layer(_timelineImage, size * _timelineScale, colors.first)),
      );
    }
    // Rubrique : un peu plus petite ; rouleau (1re couleur), ruban (2e
    // couleur), puis le sceau (les couleurs suivantes). Icône complète
    // (design de l'utilisateur) : ses couches seules.
    if (kind == ObjectKind.rubric) {
      final bool scroll = IconCatalog.hasScrollAndRibbon(style.design);
      final List<int> sealColors = scroll ? colors.sublist(2) : colors;
      if (sealOnly) {
        // Le sceau seul (ou l'icône complète), AGRANDI : les marges
        // transparentes des images sont rognées
        return _CroppedLayers(
          assets: [
            for (final IconLayer layer in IconCatalog.layers(kind, style.design)) layer.path,
          ],
          size: size,
          layers: (s) => _sealLayers(sealColors, s),
        );
      }
      return _rubricIcon(size, (s) => [
            if (scroll) _layer(IconCatalog.rubricScroll, s, colors[0]),
            if (scroll) _layer(IconCatalog.rubricRibbon, s, colors[1]),
            ..._sealLayers(sealColors, s),
          ]);
    }
    // Stack : la 1re couche est dessous, la dernière dessus
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: switch (kind) {
          ObjectKind.folder ||
          ObjectKind.note ||
          ObjectKind.sheet ||
          ObjectKind.map =>
            _designLayers(colors, size),
          ObjectKind.pin => _pinLayers(colors),
          // (traités plus haut)
          ObjectKind.rubric ||
          ObjectKind.rubricTemplate ||
          ObjectKind.timeline => const [],
          ObjectKind.calendar => _calendarLayers(size, colors.first),
          ObjectKind.scene => _sceneLayers(size, colors.first, image),
          ObjectKind.sheetTemplate => [
              _layer('$_folder/template_back.png', size), // pas de couleur
              _layer('$_folder/template_canva.png', size, colors.first),
            ],
          ObjectKind.dictionary => _dictionaryLayers(size, colors.first),
        },
      ),
    );
  }
}


//////////////////////////////////////////////////////
//        COUCHES ROGNÉES (SCEAU EN GRAND)          //
//////////////////////////////////////////////////////

/// Zones « utiles » déjà calculées, par liste d'images (clé : les chemins
/// mis bout à bout). Une zone = rectangle en FRACTIONS de l'image
/// (0 → 1), qui contient tous les pixels non transparents.
final Map<String, Future<Rect>> _usefulAreas = {};

/// Le rectangle (en fractions 0 → 1) qui contient tous les pixels visibles
/// de [assets] (les couches d'un design, superposées). Calculé une seule
/// fois par design.
Future<Rect> _usefulArea(List<String> assets) {
  return _usefulAreas.putIfAbsent(assets.join('|'), () async {
    // Image analysée en petit (256 px) : bien assez précis, et rapide
    const int analysis = 256;
    double left = 1, top = 1, right = 0, bottom = 0;
    for (final String asset in assets) {
      // Image de l'utilisateur supprimée entre-temps : ignorée (sinon le
      // calcul échouerait ; l'icône affiche alors l'image « introuvable »)
      if (UserGraphism.isUserFile(asset) && !await File(asset).exists()) continue;
      // Image de l'appli (asset) ou de l'utilisateur (fichier)
      final Uint8List data = UserGraphism.isUserFile(asset)
          ? await File(asset).readAsBytes()
          : (await rootBundle.load(asset)).buffer.asUint8List();
      final ui.Codec codec = await ui.instantiateImageCodec(data,
          targetWidth: analysis, targetHeight: analysis);
      final ui.Image image = (await codec.getNextFrame()).image;
      final ByteData? pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) continue;
      // Chaque pixel = 4 octets (rouge, vert, bleu, opacité) : on cherche
      // les pixels assez opaques les plus à gauche / haut / droite / bas
      for (int y = 0; y < image.height; y++) {
        for (int x = 0; x < image.width; x++) {
          final int alpha = pixels.getUint8((y * image.width + x) * 4 + 3);
          if (alpha < 10) continue; // (quasi) transparent : ignoré
          final double fx = x / image.width, fy = y / image.height;
          if (fx < left) left = fx;
          if (fy < top) top = fy;
          if (fx + 1 / image.width > right) right = fx + 1 / image.width;
          if (fy + 1 / image.height > bottom) bottom = fy + 1 / image.height;
        }
      }
      image.dispose();
    }
    // Rien de visible : toute l'image
    if (right <= left || bottom <= top) return const Rect.fromLTRB(0, 0, 1, 1);
    return Rect.fromLTRB(left, top, right, bottom);
  });
}

/// Des couches d'icône affichées EN GRAND dans une case [size] : leurs
/// marges transparentes sont coupées, la partie dessinée est agrandie
/// pour remplir la case (proportions gardées, centrée).
/// [layers] construit les couches à une taille donnée ; [assets] sont
/// leurs images (pour trouver la partie dessinée).
class _CroppedLayers extends StatelessWidget {
  final List<String> assets;
  final double size;
  final List<Widget> Function(double layerSize) layers;

  const _CroppedLayers({required this.assets, required this.size, required this.layers});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: FutureBuilder<Rect>(
        future: _usefulArea(assets),
        builder: (context, snapshot) {
          // Pas encore calculé : l'image entière (sans rognage)
          final Rect area = snapshot.data ?? const Rect.fromLTRB(0, 0, 1, 1);
          // Agrandissement : le côté le plus long de la partie dessinée
          // remplit la case
          final double longest = area.width > area.height ? area.width : area.height;
          final double big = size / longest; // taille de l'image entière
          // Décalage pour centrer la partie dessinée dans la case
          final double dx = (size - area.width * big) / 2 - area.left * big;
          final double dy = (size - area.height * big) / 2 - area.top * big;
          return ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: dx,
                  top: dy,
                  width: big,
                  height: big,
                  child: Stack(children: layers(big)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}


//////////////////////////////////////////////////////
//         ICÔNES BLANCHES (FENÊTRE AJOUTER)        //
//////////////////////////////////////////////////////

/// Icône d'un type d'objet dans la fenêtre « Ajouter » :
/// - dossier, note, fiche, rubrique, carte (et pin, au cas où) : EXACTEMENT
///   l'icône d'un nouvel objet dans la grille (design « Par défaut » avec
///   ses couleurs par défaut) ;
/// - template de fiche, dictionnaire, calendrier, frise, scène (pas de
///   design) : pareil, avec leur couleur par défaut.
/// (Le nom « white » vient de l'époque où ces icônes étaient blanches.)
Widget whiteObjectIcon(ObjectKind kind, {double size = 24}) => ObjectIcon(
      kind: kind,
      // Pas de design : style vide = la couleur par défaut
      style: newObjectStyle(kind) ?? const IconStyle('', []),
      size: size,
    );
