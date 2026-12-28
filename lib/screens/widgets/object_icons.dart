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
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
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

/// Assombrissement de l'icône posée sur un sceau : elle a la couleur (ou
/// la texture) du sceau, multipliée par ce gris (60 % de la lumière).
const Color _sealIconShade = Color(0xFF999999);

/// L'icône globale [asset], de la couleur [color], au milieu du rond
/// [disc] d'une image affichée dans une case de [size].
/// [shade] : gris par lequel la couleur est assombrie (null = non).
Widget _iconInDisc(String asset, _Disc disc, double size, int color, {Color? shade}) {
  // Côté de l'icône : 1,35 × le rayon → ses coins restent dans le rond
  final double side = disc.radius * 1.35 * size;
  final Widget icon = _layer(asset, side, color);
  return Positioned(
    left: disc.x * size - side / 2,
    top: disc.y * size - side / 2,
    child: shade == null
        ? icon
        : ColorFiltered(colorFilter: ColorFilter.mode(shade, BlendMode.modulate), child: icon),
  );
}

/// L'icône Flutter des cartes : une boussole.
const IconData mapIcon = Icons.explore;

/// L'icône Flutter des calendriers (aussi celle de leur onglet).
const IconData calendarIcon = Icons.calendar_month;

/// Une icône Flutter [icon] de taille [size], de la couleur [color] (ARGB)
/// ou TEXTURÉE (doré, marbre) si c'est une texture : la texture est
/// alors posée dans la forme de l'icône.
class _FlutterIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final int color;

  const _FlutterIcon(this.icon, this.size, this.color);

  @override
  Widget build(BuildContext context) {
    final IconTexture? texture = IconTextures.of(color);
    if (texture == null) return Icon(icon, size: size, color: Color(color));
    // Texture pas (encore) chargée : la couleur unie la plus proche
    if (!IconTextures.isLoaded(texture)) return Icon(icon, size: size, color: Color(texture.plain));
    // srcIn : la texture, seulement là où l'icône (blanche) est dessinée
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => IconTextures.shaderFor(texture, bounds)!,
      child: Icon(icon, size: size, color: Colors.white),
    );
  }
}

/// Jaune du chevalet des templates dans la fenêtre « Ajouter ».
const Color _addTemplateBackColor = Color(0xFFFDC005);

/// Les 2 couches d'un dictionnaire, du fond vers l'avant : l'encrier
/// (jamais colorié), puis la plume (coloriée de [quillColor]).
/// Les images ne sont pas carrées (rognées au plus près, 359 × 644 px) :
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
/// Les textures (doré, marbres : voir IconTextures) sont aussi proposées.
Future<int?> pickIconColor(BuildContext context, {
  required String title,
  required int current,
}) async {
  // Couche texturée : la fenêtre part de la couleur unie la plus proche
  final int start = IconTextures.of(current)?.plain ?? current;
  final Color? color = await ColorChoiceDialog.show(context,
      title: title, initial: Color(start), allowTextures: true);
  return color?.toARGB32();
}


/// Un rond de couleur d'icône (menus des couleurs) : rempli de la
/// texture si la couleur est une texture (doré, marbre), sinon de la
/// couleur.
class IconColorDot extends StatelessWidget {
  final int color;
  final double size;

  const IconColorDot({super.key, required this.color, this.size = 30});

  @override
  Widget build(BuildContext context) {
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

  const _Layer(this.asset, this.size, this.color, this.blend);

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
        return _Layer(asset, size, texture.plain, blend);
      }
      return ShaderMask(
        blendMode: BlendMode.modulate,
        shaderCallback: (bounds) => IconTextures.shaderFor(texture, bounds)!,
        child: _image(pixels, null, null),
      );
    }

    return _image(
      pixels,
      color == null ? null : Color(color!),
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
/// (ex. liste vide).
List<int> resolvedColors(ObjectKind kind, IconStyle style) {
  final int count = IconCatalog.colorCount(kind, style.design);
  final List<int> defaults = defaultIconColors(count);
  return [
    for (int i = 0; i < count; i++) i < style.colors.length ? style.colors[i] : defaults[i],
  ];
}

/// Nouvelle apparence quand on change de design : les couleurs actuelles
/// sont gardées si le nouveau design a autant de couches ; sinon,
/// couleurs par défaut du thème actif.
IconStyle styleForDesign(ObjectKind kind, IconStyle current, String design) {
  final List<int> colors = resolvedColors(kind, current);
  return colors.length == IconCatalog.colorCount(kind, design)
      ? IconStyle(design, colors)
      : IconStyle(design, newIconColors(kind, design));
}

/// Le design d'un NOUVEL objet de type [kind] (null pour la template, qui
/// n'a pas de design). (Carte : pas de vrai design, son nom ne sert pas.)
String? defaultDesignOf(ObjectKind kind) => switch (kind) {
      ObjectKind.folder => Folder.defaultIconDesign,
      ObjectKind.note => Note.defaultIconDesign,
      ObjectKind.sheet => Sheet.defaultIconDesign,
      ObjectKind.map => MapModel.defaultIconDesign,
      ObjectKind.rubric => Rubric.defaultIconDesign,
      ObjectKind.rubricTemplate => RubricTemplate.defaultIconDesign,
      ObjectKind.pin => MapPin.defaultIconDesign,
      ObjectKind.sheetTemplate || ObjectKind.dictionary || ObjectKind.calendar => null,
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
      _ => null,
    };

/// L'apparence de l'icône d'un objet (null si inconnu).
/// Template : pas de design, une couleur (le canva).
IconStyle? styleOf(Object item) => switch (item) {
      final Folder f => f.iconStyle,
      final Note n => n.iconStyle,
      final Sheet s => s.iconStyle,
      // Carte : une seule couleur, celle de la boussole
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
  return ObjectIcon(kind: kind, style: style, size: size);
}

/// Icône d'un objet : ses couches empilées, chacune coloriée.
/// - dossier, fiche : les couches du design, chacune de sa couleur (sauf
///   les couches non coloriables, dessinées telles quelles) ;
/// - rubrique : rouleau colorié, ruban colorié, puis le sceau du design
///   (colorié s'il est coloriable) ;
/// - carte : la boussole (icône Flutter), de sa couleur ;
/// - template : chevalet (jamais colorié), puis le canva colorié ;
/// - template de rubrique : le timbre colorié, puis l'icône globale
///   choisie, en noir, dans son rond.
class ObjectIcon extends StatelessWidget {
  final ObjectKind kind;
  final IconStyle style;
  final double size;

  /// Rubrique : ne dessiner QUE le sceau (le design), sans rouleau ni
  /// ruban (fenêtre de choix du design).
  final bool sealOnly;

  const ObjectIcon({
    super.key,
    required this.kind,
    required this.style,
    this.size = 24,
    this.sealOnly = false,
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

  /// Rubrique : les couches du sceau, puis l'icône globale dans son rond
  /// (s'il y en a une), de la couleur du sceau en plus foncé.
  List<Widget> _sealLayers(List<int> sealColors, double layerSize) {
    final String? icon = IconCatalog.globalIcon(style.design);
    return [
      ..._designLayers(sealColors, layerSize),
      if (icon != null)
        _iconInDisc(icon, _sealDisc, layerSize, sealColors.first, shade: _sealIconShade),
    ];
  }

  /// Template de rubrique : le timbre, puis l'icône globale en noir dans
  /// son rond (s'il y en a une).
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
            if (icon != null) _iconInDisc(icon, _stampDisc, stampSize, 0xFF000000), // noir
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
    // Carte : la boussole Flutter, de sa seule couleur
    if (kind == ObjectKind.map) return _FlutterIcon(mapIcon, size, colors.first);
    // Calendrier : pareil, avec l'icône calendrier
    if (kind == ObjectKind.calendar) return _FlutterIcon(calendarIcon, size, colors.first);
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
          ObjectKind.folder || ObjectKind.note || ObjectKind.sheet || ObjectKind.pin =>
            _designLayers(colors, size),
          // (traités plus haut)
          ObjectKind.map ||
          ObjectKind.rubric ||
          ObjectKind.rubricTemplate ||
          ObjectKind.calendar => const [],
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
/// - template : le chevalet en JAUNE, puis le canva blanc dessus.
/// (Le nom « white » vient de l'époque où ces icônes étaient blanches.)
Widget whiteObjectIcon(ObjectKind kind, {double size = 24}) {
  // Style d'un NOUVEL objet de chaque sorte (null pour la template, qui
  // est dessinée à part plus bas)
  final IconStyle? defaultStyle = newObjectStyle(kind);

  // Objet « normal » : même dessin que dans les grilles
  if (defaultStyle != null) {
    return ObjectIcon(kind: kind, style: defaultStyle, size: size);
  }

  // Dictionnaire, calendrier : comme dans la grille, couleur par défaut
  if (kind == ObjectKind.dictionary || kind == ObjectKind.calendar) {
    return ObjectIcon(kind: kind, style: const IconStyle('', []), size: size);
  }

  // Template : le chevalet est dessiné en orange ; on ne peut pas le
  // multiplier, on remplace sa couleur par du jaune (srcIn : même forme,
  // couleur unie), puis le canva blanc par-dessus
  return SizedBox(
    width: size,
    height: size,
    child: Stack(children: [
      _layer('$_folder/template_back.png', size, _addTemplateBackColor.toARGB32(),
          BlendMode.srcIn),
      _layer('$_folder/template_canva.png', size),
    ]),
  );
}
