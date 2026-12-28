import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/decode_size.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//        FLÈCHE RETOUR DES BANDES DU HAUT          //
//////////////////////////////////////////////////////

/// Flèche retour d'une barre du haut (AppBar, `leading:`), SANS
/// infobulle au survol. Même flèche et même couleur que la flèche
/// automatique de Flutter, qui, elle, affiche « Retour ».
class QuietBackButton extends StatelessWidget {
  const QuietBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    // TooltipVisibility(visible: false) : les infobulles en dessous ne
    // s'affichent jamais
    return const TooltipVisibility(visible: false, child: BackButton());
  }
}


//////////////////////////////////////////////////////
//          FOND DES DOSSIERS ET DES BANDES         //
//////////////////////////////////////////////////////

/// Le fond « des bandes » : derrière les dossiers et l'accueil, et dans
/// toutes les bandes de couleur (barres du haut et du bas des écrans).
///
/// L'image background.jpg du thème (light_theme/ ou dark_theme/),
/// comme le fond parchemin des notes :
/// - mise à la LARGEUR de la fenêtre, jamais étirée (proportions
///   gardées) ;
/// - [fromTop] = true : on voit le HAUT de l'image (bandes du haut, fond
///   des dossiers) ; false : on voit son BAS (bandes du bas) ;
/// - [repeat] : si la place est plus haute que l'image, elle est répétée
///   vers le bas, bout à bout (fond des dossiers sur une fenêtre très
///   haute).
/// Ainsi, une bande ressemble à un morceau du fond des dossiers.
/// (Même règle pour les deux thèmes : seule l'image change.)
class BandBackground extends StatelessWidget {
  final bool fromTop;
  final bool repeat;

  const BandBackground({super.key, this.fromTop = true, this.repeat = false});

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = context.watch<SettingsProvider>().appTheme;

    // L'image du thème, à la largeur de la place, calée en haut ou en bas
    return SizedBox.expand(
      // LayoutBuilder : donne la largeur de la place, pour décoder l'image
      // à cette taille (voir decodeWidth) au lieu de ses 3840 px
      child: LayoutBuilder(
        builder: (context, constraints) => DecoratedBox(
          decoration: BoxDecoration(
            // Couleur des bandes dessous (le temps que l'image se charge)
            color: AppColors.band(theme),
            image: DecorationImage(
              // Décodée à la largeur affichée : ~5 Mo de mémoire au lieu de
              // ~33 Mo (largeur seule donnée : les proportions sont gardées)
              image: ResizeImage(
                AssetImage(themedAsset('background.jpg', theme)),
                width: decodeWidth(context, constraints.maxWidth),
              ),
              fit: BoxFit.fitWidth, // largeur de la fenêtre, sans déformer
              alignment: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
              repeat: repeat ? ImageRepeat.repeatY : ImageRepeat.noRepeat,
            ),
          ),
        ),
      ),
    );
  }
}

/// Barre du bas (BottomAppBar) posée sur le BAS de l'image des bandes,
/// au lieu de sa couleur unie. [height] : hauteur de la barre.
class BandBottomBar extends StatelessWidget {
  final double height;
  final Widget child;

  const BandBottomBar({super.key, required this.height, required this.child});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          // Le bas de l'image, dessous
          const Positioned.fill(child: BandBackground(fromTop: false)),
          // La barre elle-même, transparente (sans ombre ni teinte)
          BottomAppBar(
            height: height,
            color: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            child: child,
          ),
        ],
      ),
    );
  }
}
