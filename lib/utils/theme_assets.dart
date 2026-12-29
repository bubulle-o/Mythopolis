import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/enum.dart';


//////////////////////////////////////////////////////
//               COULEURS DU DESIGN                 //
//////////////////////////////////////////////////////

/// Les couleurs du design, selon le thème. Définies UNE fois ici, pour
/// que tout l'écran change ensemble quand on change de thème.
///
/// POUR L'INSTANT, les deux thèmes ont exactement les mêmes couleurs
/// (celles du sombre). Pour donner au clair ses propres couleurs plus
/// tard : changer la valeur « clair » dans chaque fonction ci-dessous.
///
/// |              | sombre             | clair (= sombre)   |
/// |--------------|--------------------|--------------------|
/// | bandes       | violet  #303474    | violet  #303474    |
/// | « jaune »    | jaune   #FDC005    | jaune   #FDC005    |
/// | texte bandes | jaune   #FDC005    | jaune   #FDC005    |
/// | grilles      | blanc              | blanc              |
/// | bulles fond  | gris    #292A35    | gris    #292A35    |
/// | bulles texte | blanc              | blanc              |
class AppColors {
  AppColors._();

  /// Bandes du haut et du bas, fond des dossiers et de l'accueil.
  static Color band(AppTheme theme) =>
      theme == AppTheme.dark ? const Color(0xFF303474) : const Color(0xFF303474);

  /// « Jaune » : flèches retour, boutons des bandes, titres et trait des
  /// dossiers.
  static Color accent(AppTheme theme) =>
      theme == AppTheme.dark ? const Color(0xFFFDC005) : const Color(0xFFFDC005);

  /// Texte posé sur une bande (titre d'une note, d'une template…) : le
  /// « jaune » du thème, comme le titre de l'accueil et des dossiers.
  static Color bandText(AppTheme theme) => accent(theme);

  /// Icônes et noms dans les grilles des dossiers et de l'accueil (blanc
  /// sur le fond étoilé).
  static Color content(AppTheme theme) =>
      theme == AppTheme.dark ? Colors.white : Colors.white;

  /// Fond des barres d'outils dessinées ; aussi le fond derrière les
  /// pages des fiches et des templates.
  static const Color toolbarFill = Color(0xFF292A35);

  /// Liens et mots du dictionnaire dans les textes, en thème sombre : gris
  /// lavande très clair. Quill prend la couleur `secondary` du thème pour
  /// ses liens, mais dans l'ancien Material : voir withLightLinks (main.dart).
  static const Color darkLink = Color(0xFFEDE7F6);

  /// Liens sur les pages des fiches et des templates (blanches) : foncés,
  /// quel que soit le thème de l'appli.
  static const Color pageLink = Color(0xFF625B71);

  /// Jauges des rubriques : le dégradé, de gauche (couleur du ruban le
  /// plus clair, le dernier) à droite (couleur du ruban le plus foncé, le
  /// premier). Voir FramedDesign.tabColor.
  static const Color gaugeStart = Color(0xFFCBC5E5); // lavande
  static const Color gaugeEnd = Color(0xFFA330A4);   // violet

  /// Fond des bulles descriptives (tooltips) : le gris de l'appli.
  static Color tooltipFill(AppTheme theme) =>
      theme == AppTheme.dark ? toolbarFill : toolbarFill;

  /// Texte des bulles descriptives (tooltips).
  static Color tooltipText(AppTheme theme) =>
      theme == AppTheme.dark ? Colors.white : Colors.white;
}


//////////////////////////////////////////////////////
//            BULLES DESCRIPTIVES (TOOLTIPS)        //
//////////////////////////////////////////////////////

/// Style de TOUTES les bulles descriptives de l'appli (le petit texte qui
/// apparaît au survol d'un bouton) : fond gris de l'appli, texte blanc.
/// Sans ce réglage, Flutter les met en blanc avec le texte noir en thème
/// sombre.
/// Utilisé par le thème de l'appli ([_themeFor]) ET celui des menus
/// (MenuLook, menu_frame.dart).
///
/// Seules les COULEURS changent : on garde la forme de Flutter (coins
/// arrondis de 4 px) et sa taille de texte (12 px sur ordinateur, 14 px
/// sur téléphone / tablette).
TooltipThemeData appTooltipTheme(AppTheme theme) {
  // Ordinateur (Windows, Mac, Linux) ou mobile ?
  final bool desktop = switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
    _ => false,
  };
  return TooltipThemeData(
    decoration: BoxDecoration(
      color: AppColors.tooltipFill(theme),
      borderRadius: const BorderRadius.all(Radius.circular(4)),
    ),
    textStyle: TextStyle(
      color: AppColors.tooltipText(theme),
      fontSize: desktop ? 12 : 14,
    ),
  );
}


//////////////////////////////////////////////////////
//              POLICE DES GRANDS TITRES            //
//////////////////////////////////////////////////////

/// Police des grands titres : CAT Altenglisch (écriture gothique, déjà
/// épaisse : jamais de gras). Définie UNE fois ici, utilisée par :
/// - les menus (MenuLook.titleFont), « Paramètres », « Ajouter » ;
/// - le nom de l'accueil et des dossiers (FramedPage) ;
/// - le nom dans la bande du haut des notes, cartes, fiches, templates ;
/// - les titres des fenêtres de recadrage.
const String kTitleFont = 'CATAltenglisch';


//////////////////////////////////////////////////////
//            THÈMES (COULEURS STANDARD)            //
//////////////////////////////////////////////////////

/// Couleurs standard de l'appli (listes, menus, fenêtres…), en clair et
/// en sombre. Définies UNE fois ici : main.dart les utilise pour toute
/// l'appli, et la page des fiches / templates force [kLightThemeData]
/// (son contenu ne dépend jamais du thème choisi).
///
/// Les barres du haut (AppBar) et du bas (BottomAppBar) de tous les
/// écrans prennent les couleurs des bandes : fond violet (ou crème),
/// titre centré ; titre, flèche retour et boutons jaunes (ou bleu-verts).
final ThemeData kLightThemeData = _themeFor(AppTheme.light);
final ThemeData kDarkThemeData = _themeFor(AppTheme.dark);

ThemeData _themeFor(AppTheme theme) {
  final Color band = AppColors.band(theme);
  final Color accent = AppColors.accent(theme);
  final ThemeData base = ThemeData(
    brightness: theme == AppTheme.dark ? Brightness.dark : Brightness.light,
    appBarTheme: AppBarThemeData(
      backgroundColor: band,
      foregroundColor: AppColors.bandText(theme), // titre
      centerTitle: true, // titre au milieu (sinon à gauche sur Windows)
      // Nom de la note / carte / fiche : police des grands titres, 25 px
      // (22 px par défaut, ×1,15 : les lettres gothiques paraissent petites)
      titleTextStyle: TextStyle(
        color: AppColors.bandText(theme),
        fontSize: 25,
        fontFamily: kTitleFont,
      ),
      iconTheme: IconThemeData(color: accent),        // flèche retour
      actionsIconTheme: IconThemeData(color: accent), // boutons à droite
    ),
    bottomAppBarTheme: BottomAppBarThemeData(color: band),
    tooltipTheme: appTooltipTheme(theme), // bulles : fond gris, texte blanc
  );

  // Thème sombre : liens des textes plus clairs (le clair ne change pas)
  if (theme != AppTheme.dark) return base;
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(secondary: AppColors.darkLink),
  );
}


//////////////////////////////////////////////////////
//                 IMAGES DU THÈME                  //
//////////////////////////////////////////////////////

/// Chemin d'une image de thème.
///
/// Les images des thèmes portent le MÊME nom dans les deux dossiers
/// (ex. background.jpg), mais ce sont des images différentes :
///   lib/graphism/light_theme/background.jpg  (thème clair)
///   lib/graphism/dark_theme/background.jpg   (thème sombre)
/// Il suffit donc de choisir le dossier selon le thème actif.
String themedAsset(String fileName, AppTheme theme) {
  final String folder = theme == AppTheme.dark ? 'dark_theme' : 'light_theme';
  return 'lib/graphism/$folder/$fileName';
}
