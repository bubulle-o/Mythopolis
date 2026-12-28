import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';


//////////////////////////////////////////////////////
//         « COULEURS » TEXTURÉES DES ICÔNES        //
//////////////////////////////////////////////////////

/// Une « couleur » texturée : pas une couleur unie mais une image.
/// - [value] : le nombre qui la représente dans une liste de couleurs ;
/// - [plain] : la couleur unie la plus proche (si l'image n'est pas
///   chargée, et comme point de départ de la fenêtre de couleur) ;
/// - [asset] : l'image ;
/// - [label] : son nom (affiché au survol).
typedef IconTexture = ({int value, int plain, String asset, String label});

/// Les textures proposées pour les couches des icônes (dossiers, fiches,
/// cartes) : doré, marbre clair, marbre sombre.
///
/// Les couleurs des icônes sont enregistrées comme des nombres (ARGB).
/// Chaque texture a donc son propre nombre, qu'aucune vraie couleur
/// choisie n'aura jamais (opacité quasi nulle, « 01 » : les couleurs
/// choisies sont toujours opaques, « FF »). Quand une couche a ce nombre,
/// elle est peinte avec l'image au lieu d'une couleur (voir _Layer dans
/// object_icons.dart).
class IconTextures {
  IconTextures._();

  /// Doré : la texture du bord des menus.
  static const IconTexture gold = (
    value: 0x01D4AF37,
    plain: 0xFFD4AF37,
    asset: 'lib/graphism/gold.jpg',
    label: 'Doré',
  );

  /// Marbre clair : le fond des menus du thème clair.
  static const IconTexture lightMarble = (
    value: 0x01D4C8B8,
    plain: 0xFFD4C8B8,
    asset: 'lib/graphism/light_theme/back.jpg',
    label: 'Marbre clair',
  );

  /// Marbre sombre : le fond des menus du thème sombre.
  static const IconTexture darkMarble = (
    value: 0x01252632,
    plain: 0xFF252632,
    asset: 'lib/graphism/dark_theme/back.jpg',
    label: 'Marbre sombre',
  );

  /// Toutes les textures, dans l'ordre de la fenêtre de couleur.
  static const List<IconTexture> all = [gold, lightMarble, darkMarble];

  /// Les images chargées en mémoire par [load], par numéro de texture.
  static final Map<int, ui.Image> _images = {};

  /// La texture que représente [color], ou null si c'est une vraie
  /// couleur.
  static IconTexture? of(int color) {
    for (final IconTexture texture in all) {
      if (texture.value == color) return texture;
    }
    return null;
  }

  /// Charge les textures (à appeler une fois, avant runApp). Elles sont
  /// réduites à 1024 px de large : les icônes font au plus ~170 px réels,
  /// pas besoin de garder les 1920 (ou 3840) px des images.
  static Future<void> load() async {
    for (final IconTexture texture in all) {
      final ByteData data = await rootBundle.load(texture.asset);
      final ui.Codec codec =
          await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 1024);
      _images[texture.value] = (await codec.getNextFrame()).image;
    }
  }

  /// Un « pinceau » qui peint [texture] sur tout le rectangle [bounds]
  /// (réduite pour le couvrir, centrée, le surplus coupé). Null si
  /// l'image n'est pas chargée.
  static ui.Shader? shaderFor(IconTexture texture, ui.Rect bounds) {
    final ui.Image? image = _images[texture.value];
    if (image == null) return null;
    // Échelle qui couvre le rectangle, puis décalage pour centrer
    final double scaleX = bounds.width / image.width;
    final double scaleY = bounds.height / image.height;
    final double scale = scaleX > scaleY ? scaleX : scaleY;
    final double dx = bounds.left + (bounds.width - image.width * scale) / 2;
    final double dy = bounds.top + (bounds.height - image.height * scale) / 2;
    // Matrice 4×4 (par colonnes) : agrandissement puis déplacement
    final Float64List matrix = Float64List.fromList([
      scale, 0, 0, 0,
      0, scale, 0, 0,
      0, 0, 1, 0,
      dx, dy, 0, 1,
    ]);
    return ui.ImageShader(image, ui.TileMode.clamp, ui.TileMode.clamp, matrix,
        filterQuality: ui.FilterQuality.medium);
  }

  /// L'image de [texture] est-elle chargée ?
  static bool isLoaded(IconTexture texture) => _images.containsKey(texture.value);


  // ---------- Textures dans le texte (notes, épingles, zones) ----------

  /// Code d'une texture dans le texte : la couleur du texte est enregistrée
  /// en texte « #aarrggbb » ; une texture y est donc « #01d4af37 » (son
  /// nombre en 8 chiffres). Quill lit ce code comme une couleur presque
  /// transparente, puis textTextureStyle (text_textures.dart) peint la
  /// texture par-dessus.
  static String textCode(IconTexture texture) =>
      '#${texture.value.toRadixString(16).padLeft(8, '0')}';

  /// La texture d'un code de couleur du texte (« #01d4af37 »), ou null si
  /// c'est une vraie couleur (ou pas de couleur).
  static IconTexture? ofTextCode(Object? code) {
    if (code is! String) return null;
    for (final IconTexture texture in all) {
      if (textCode(texture) == code.toLowerCase()) return texture;
    }
    return null;
  }

  /// Les « pinceaux » du texte déjà créés (un par texture), pour ne pas
  /// en recréer un à chaque mot affiché.
  static final Map<int, ui.Paint> _textPaints = {};

  /// Le pinceau qui peint des lettres avec [texture] : l'image (réduite à
  /// 40 %) répétée en miroir sur tout le texte, pour que chaque lettre
  /// ait ses reflets. Null si l'image n'est pas chargée.
  static ui.Paint? textPaint(IconTexture texture) {
    final ui.Image? image = _images[texture.value];
    if (image == null) return null;
    return _textPaints.putIfAbsent(texture.value, () {
      const double scale = 0.4;
      final Float64List matrix = Float64List.fromList([
        scale, 0, 0, 0,
        0, scale, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ]);
      return ui.Paint()
        ..shader = ui.ImageShader(image, ui.TileMode.mirror, ui.TileMode.mirror, matrix,
            filterQuality: ui.FilterQuality.medium);
    });
  }
}
