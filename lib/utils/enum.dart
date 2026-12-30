import 'package:flutter/widgets.dart';

// Thèmes de l'application
enum AppTheme {
  light,
  dark
}


// Tri du contenu des dossiers (et des dossiers de l'accueil).
// Le nom (category, alphabetical…) est ce qui est mémorisé.
enum SortMode {
  // Dossiers, puis notes, fiches, cartes ; chaque groupe de A à Z
  category('Par catégorie'),
  // Tout mélangé, de A à Z
  alphabetical('Ordre alphabétique'),
  // Tout mélangé, le plus récemment ouvert / créé en premier
  lastModified('Dernière modification');

  const SortMode(this.label);
  final String label;
}


// Allignement de la banière des notes
enum BannerAlignment {
  topLeft, topCenter, topRight,
  centerLeft, center, centerRight,
  bottomLeft, bottomCenter, bottomRight,
}

extension BannerAlignmentExtension on BannerAlignment {
  Alignment toFlutterAlignment() {
    switch (this) {
      case BannerAlignment.topLeft: return Alignment.topLeft;
      case BannerAlignment.topCenter: return Alignment.topCenter;
      case BannerAlignment.topRight: return Alignment.topRight;
      case BannerAlignment.centerLeft: return Alignment.centerLeft;
      case BannerAlignment. center: return Alignment. center;
      case BannerAlignment.centerRight: return Alignment.centerRight;
      case BannerAlignment.bottomLeft: return Alignment.topLeft;
      case BannerAlignment.bottomCenter: return Alignment.bottomCenter;
      case BannerAlignment.bottomRight: return Alignment.bottomRight;
    }
  }
}

// Tailles de canvas prédéfinies, exprimées en portrait.
// L'orientation paysage s'obtient en permutant width et height.
enum CanvasFormat {
  a4(1240, 1754, 'A4'),
  a5(874, 1240, 'A5'),
  cardTCG(750, 1050, 'Carte TCG'),
  card(651, 995, 'Carte classique'),
  tarot(825, 1425, 'Carte Tarot'),
  tq_2k(1536, 2048, '3:4'),
  ns_2K( 1080, 1920, '9:16'),
  square(1240, 1240, 'Carré'),
  square_2k(2048, 2048, 'Carré');


  const CanvasFormat(this.width, this.height, this.label);
  final int width;
  final int height;
  final String label;
}


// Type d'un champ de rubrique (ce qu'on y écrit). Le nom (text, number)
// est ce qui est stocké en base ; label = nom affiché.
// (Les anciens « shortText » et « longText » sont devenus « text » :
// voir la migration v22 de DatabaseHelper.)
enum RubricFieldType {
  // Du texte mis en forme : la case fait une ligne de haut au départ,
  // puis grandit avec le texte (le reste descend)
  text('Texte'),
  // Un nombre (entier ou à virgule, négatif possible), avec une unité
  // facultative (ex. « ans », « kg »)
  number('Nombre'),
  // Texte simple sur une ligne, sans mise en forme. Seulement pour la
  // « petite valeur » d'une tuile (pas proposé pour un champ normal)
  plainText('Texte simple'),
  // Une photo, découpée dans une forme (comme les zones photo des
  // fiches) ; forme et largeur réglées dans la template. Valeur = chemin
  // du fichier (stockage partagé, voir FileStore)
  photo('Photo'),
  // Un choix parmi ceux de la template (chacun : un texte et/ou une
  // image, voir RubricChoice). Valeur = id du choix ; vide par défaut
  choice('Menu déroulant'),
  // Une jauge « x/y » : y (le maximum, entier) réglé dans la template,
  // x (entier, libre) dans la rubrique ; x = y tant qu'on n'y a pas
  // touché. Valeur = x
  gauge('Jauge'),
  // Une date d'un des calendriers ; le calendrier est choisi dans la
  // template, la date dans la rubrique. Valeur = « année;mois;jour »
  // (voir RubricDateService)
  date('Date');

  const RubricFieldType(this.label);
  final String label;

  /// Les types proposés pour un champ normal (liste de la fenêtre champ).
  static const List<RubricFieldType> mainTypes = [text, number, photo, choice, gauge, date];

  /// Les types possibles pour la petite valeur d'une tuile.
  static const List<RubricFieldType> smallTypes = [number, plainText];

  /// Ce type peut-il s'afficher en tuile ? Seulement les types « courts »
  /// (nombre, menu déroulant).
  bool get canBeTile => this == number || this == choice;

  /// Ce type peut-il avoir une petite valeur (sous sa tuile, ou entre
  /// parenthèses) ? Seulement le nombre.
  bool get canHaveSmall => this == number;
}


// Style d'un champ de rubrique, choisi dans sa fenêtre (les catégories
// n'ont plus de présentation par défaut). Seul un type court (voir
// RubricFieldType.canBeTile) peut être en tuile.
// Le nom (line, tile) est ce qui est stocké en base.
enum RubricFieldStyle {
  // Libellé à gauche, valeur à droite
  line('Ligne'),
  // Une boîte : libellé, grande valeur
  tile('Tuile');

  const RubricFieldStyle(this.label);
  final String label;

  /// Le style d'un nouveau champ de type [type] : tuile pour un nombre,
  /// ligne pour tout le reste.
  static RubricFieldStyle defaultFor(RubricFieldType type) =>
      type == RubricFieldType.number ? tile : line;
}


// Largeur de la carte d'une catégorie dans une rubrique. La ligne est
// coupée en 6 parts : [parts] = nombre de parts prises par la carte.
// Le nom (third, half…) est ce qui est stocké en base ; label = affiché.
enum RubricCardWidth {
  third(2, '1/3'),
  half(3, '1/2'),
  twoThirds(4, '2/3'),
  full(6, 'Pleine');

  const RubricCardWidth(this.parts, this.label);
  final int parts;
  final String label;

  /// Nombre de parts d'une ligne entière.
  static const int totalParts = 6;
}


// Taille d'un pin de carte, en pixels à l'écran (la même quel que soit
// le zoom). Le nom (normal, large) est ce qui est stocké en base.
enum PinSize {
  normal(32, 'Normale'),
  large(48, 'Grande');

  const PinSize(this.pixels, this.label);
  final double pixels;
  final String label;
}

// Taille du texte dans les zones de texte et textes fixes des templates
// (et des fiches) quand aucune taille n'est choisie, en pixels de la page
// (une page A4 fait 1240 px de large). C'est aussi le choix « Défaut ».
const double kCanvasDefaultFontSize = 34;

// Image d'une carte : plus grand côté du fichier enregistré (assez grand
// pour rester nette quand on zoome).
const int kMapImageMaxSide = 4096;


// Bannière des notes : proportions fixes largeur / hauteur (8:1).
// Elle prend toute la largeur de la fenêtre, sa hauteur suit.
const double kNoteBannerRatio = 8;

// Taille du fichier de bannière enregistré (assez grand pour rester net
// sur un grand écran) : 2400 × 300 px, soit 8:1.
const int kNoteBannerFileWidth = 2400;
const int kNoteBannerFileHeight = 300;

// Image d'origine d'une bannière, gardée pour « Recadrer » : plus grand
// côté du fichier enregistré.
const int kBannerOriginalMaxSide = 4096;

// Images ajoutées par l'utilisateur (icônes, jauges, formes) : plus grand
// côté du fichier enregistré, comme les plus grandes icônes de l'appli.
const int kUserGraphismMaxSide = 1280;

// Images insérées dans les notes : plus grand côté du fichier enregistré.
const int kNoteImageMaxSide = 1600;

// Images insérées dans les notes : largeur minimale à l'écran quand on
// les redimensionne avec les poignées.
const double kNoteImageMinWidth = 50;
