import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

//////////////////////////////////////////////////////
//          TAILLE DE DÉCODAGE DES IMAGES           //
//////////////////////////////////////////////////////

/// Largeur (en pixels réels) à laquelle DÉCODER une image affichée sur
/// [logicalWidth] (en pixels Flutter) : inutile de garder en mémoire une
/// image de 3840 px si elle est affichée sur 1500 px.
///
/// Mémoire d'une image décodée = largeur × hauteur × 4 octets : une image
/// 3840 × 2160 prend environ 33 Mo, la même décodée à 1536 px environ 5 Mo.
///
/// - On tient compte de la densité de l'écran (ex. Windows à 150 % : une
///   image affichée sur 1000 px en occupe réellement 1500).
/// - Arrondi au multiple de 256 au-dessus : en redimensionnant la
///   fenêtre, l'image n'est pas redécodée à chaque pixel, seulement tous
///   les 256 px.
/// - Jamais plus que [maxWidth] (la largeur du fichier : on n'agrandit pas).
int decodeWidth(BuildContext context, double logicalWidth, {int maxWidth = 3840}) {
  final double pixels = logicalWidth * MediaQuery.devicePixelRatioOf(context);
  final int rounded = ((pixels / 256).ceil() * 256);
  return math.max(256, math.min(rounded, maxWidth));
}
