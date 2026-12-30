import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/icon_textures.dart';


//////////////////////////////////////////////////////
//        COULEURS PAR DÉFAUT DES ICÔNES            //
//////////////////////////////////////////////////////

// Les couleurs d'une icône toute neuve (dossier, note, fiche, carte, pin),
// couche par couche, du fond (couche 1) vers l'avant :
//   - les premières couches prennent les couleurs FIXES
//     [IconThemeColors.fixed], dans l'ordre (couche 1 : blanc, couche 2 :
//     marbre sombre) ;
//   - les couches suivantes suivent un DÉGRADÉ, de
//     [IconThemeColors.gradientStart] (1re couche après les fixes) à
//     [IconThemeColors.gradientEnd] (dernière couche).
//
// Une « couleur » peut aussi être une TEXTURE (doré, marbres) : c'est un
// nombre spécial, voir IconTextures.
//
// Exemples (thème sombre) :
//   1 couche  → blanc
//   2 couches → blanc, marbre sombre
//   3 couches → blanc, marbre sombre, A330A4
//   4 couches → blanc, marbre sombre, A330A4, CBC5E5
//   5 couches → blanc, marbre sombre, A330A4, (violet entre les deux), CBC5E5
//
// Cartes ([defaultMapColors]) : le dessin commence par le doré, puis suit le
// même dégradé. Le pied est blanc, le fond rond toujours en marbre sombre :
//   pied, fond, dessin             → blanc, marbre sombre, doré
//   pied, dessin (globe sans fond) → blanc, doré
//   icône complète, 2 couches      → doré, A330A4
//
// Les couleurs dépendent du THÈME actif au moment de la création, et
// sont ENREGISTRÉES dans l'objet : changer de thème ensuite ne change
// pas les icônes déjà créées.

/// Les couleurs qui définissent le jeu par défaut d'un thème.
class IconThemeColors {
  /// Couleurs des premières couches, dans l'ordre (couche 1, couche 2…).
  final List<int> fixed;

  /// Cartes : le pied, le fond rond du globe, la 1re couche du dessin.
  final int mapStand;
  final int mapBack;
  final int mapDrawing;

  /// Début du dégradé (1re couche après les couleurs fixes).
  final int gradientStart;

  /// Fin du dégradé (dernière couche).
  final int gradientEnd;

  const IconThemeColors({
    required this.fixed,
    required this.mapStand,
    required this.mapBack,
    required this.mapDrawing,
    required this.gradientStart,
    required this.gradientEnd,
  });
}

/// Les couleurs par défaut de chaque thème.
/// Pour l'instant les deux thèmes ont les MÊMES couleurs : celles du
/// thème clair changeront plus tard (il suffira de modifier ici).
final Map<AppTheme, IconThemeColors> kIconColorsByTheme = {
  AppTheme.dark: IconThemeColors(
    fixed: [0xFFFFFFFF, IconTextures.darkMarble.value], // blanc, marbre sombre
    mapStand: 0xFFFFFFFF, // blanc
    mapBack: IconTextures.darkMarble.value,
    mapDrawing: IconTextures.gold.value,
    gradientStart: 0xFFA330A4, // violet foncé
    gradientEnd: 0xFFCBC5E5, // violet clair
  ),
  AppTheme.light: IconThemeColors(
    fixed: [0xFFFFFFFF, IconTextures.darkMarble.value], // blanc, marbre sombre
    mapStand: 0xFFFFFFFF, // blanc
    mapBack: IconTextures.darkMarble.value,
    mapDrawing: IconTextures.gold.value,
    gradientStart: 0xFFA330A4, // violet foncé
    gradientEnd: 0xFFCBC5E5, // violet clair
  ),
};

/// Les [count] couleurs par défaut d'une icône, pour le thème [theme]
/// (par défaut : le thème actif, voir [SettingsProvider.currentTheme]).
List<int> defaultIconColors(int count, {AppTheme? theme}) {
  final IconThemeColors c = kIconColorsByTheme[theme ?? SettingsProvider.currentTheme]!;
  return _fixedThenGradient(count, c.fixed, c);
}

/// Pareil pour une CARTE : le dessin commence toujours par le doré, puis
/// vient le dégradé. Dessous, s'ils sont là :
/// [hasStand] : le pied, blanc ;
/// [hasBack] : le fond rond du globe, toujours en marbre sombre.
List<int> defaultMapColors(int count, {required bool hasStand, required bool hasBack}) {
  final IconThemeColors c = kIconColorsByTheme[SettingsProvider.currentTheme]!;
  return _fixedThenGradient(
      count, [if (hasStand) c.mapStand, if (hasBack) c.mapBack, c.mapDrawing], c);
}

/// [count] couleurs : d'abord [fixed], puis le dégradé du thème [c].
List<int> _fixedThenGradient(int count, List<int> fixed, IconThemeColors c) {
  if (count <= 0) return const [];

  // Peu de couches : seulement (une partie) des couleurs fixes
  if (count <= fixed.length) return fixed.sublist(0, count);

  // Nombre de couches dans le dégradé (après les couleurs fixes)
  final int steps = count - fixed.length;
  return [
    ...fixed,
    for (int i = 0; i < steps; i++)
      _lerpColor(
        c.gradientStart,
        c.gradientEnd,
        // Position dans le dégradé : 0 pour la 1re couche du dégradé, 1
        // pour la dernière (une seule couche de dégradé : son début)
        steps == 1 ? 0 : i / (steps - 1),
      ),
  ];
}

/// Les couleurs à ENREGISTRER pour un nouvel objet de type [kind] avec
/// le design [design] : une couleur par couche coloriable, selon le
/// thème actif.
/// (Les cartes ont leurs propres couleurs : voir [defaultMapColors].)
List<int> newIconColors(ObjectKind kind, String design) {
  // Calendrier : sa bande du haut, dorée (blanche, elle cacherait les anneaux)
  if (kind == ObjectKind.calendar) return [IconTextures.gold.value];
  final int count = IconCatalog.colorCount(kind, design);
  if (kind != ObjectKind.map) return defaultIconColors(count);
  return defaultMapColors(count,
      hasStand: IconCatalog.hasMapStand(design),
      // (Le fond rond : juste après le pied, il peut être transparent)
      hasBack: IconCatalog.canBeTransparent(kind, design, 1));
}

/// Couleur entre [a] (t = 0) et [b] (t = 1), canal par canal
/// (opacité, rouge, vert, bleu), au format ARGB entier.
int _lerpColor(int a, int b, double t) {
  int channel(int shift) {
    final int from = (a >> shift) & 0xFF;
    final int to = (b >> shift) & 0xFF;
    return (from + (to - from) * t).round() & 0xFF;
  }

  return (channel(24) << 24) | (channel(16) << 16) | (channel(8) << 8) | channel(0);
}
