import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/tag_pill.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';


// L'apparence d'un mois, commune à la vue mois (calendar_screen.dart) et à
// la vue année (calendar_year_view.dart).


//////////////////////////////////////////////////////
//                COULEURS D'UN MOIS                //
//////////////////////////////////////////////////////

/// Toutes les couleurs d'un mois, calculées à partir de la sienne.
class MonthLook {
  /// La couleur du mois (doré s'il n'en a pas choisi).
  final Color color;

  MonthLook(CalendarMonth month)
      : color = month.color == null ? defaultColor : Color(month.color!);

  /// Doré : la couleur d'un mois au départ.
  static final Color defaultColor = AppColors.accent(AppTheme.dark);

  /// Les traits de la grille de la vue mois : discrets, mais visibles aussi
  /// par-dessus les bandes des évènements.
  static final BorderSide line = BorderSide(color: Colors.white.withValues(alpha: 0.16));

  /// Le marbre derrière les jours (celui du thème : noir pour le sombre).
  static final BoxDecoration marble = BoxDecoration(
    // Couleur unie, le temps que l'image se charge
    color: Color(IconTextures.darkMarble.plain),
    image: DecorationImage(
      image: AssetImage(themedAsset('back.jpg', AppTheme.dark)),
      fit: BoxFit.cover,
    ),
  );

  /// Texte écrit sur [color] : noir ou blanc, comme les étiquettes.
  Color get textColor => TagPill.textColorOn(color.toARGB32());

  /// Fond des noms des jours et des semaines (vue mois) : la couleur, un peu
  /// plus claire (un tiers de blanc).
  Color get headerColor => Color.lerp(color, Colors.white, 0.33)!;

  /// Texte écrit sur [headerColor] : noir ou blanc, comme les étiquettes.
  Color get headerTextColor => TagPill.textColorOn(headerColor.toARGB32());
}


//////////////////////////////////////////////////////
//                  IMAGE D'UN MOIS                 //
//////////////////////////////////////////////////////

/// L'image [path] d'un mois, coins arrondis. Elle garde ses proportions ;
/// ce qui dépasse de la place disponible est rogné.
class MonthImage extends StatelessWidget {
  final String path;

  const MonthImage(this.path, {super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        File(path),
        fit: BoxFit.cover,
        gaplessPlayback: true, // pas de clignotement d'un mois à l'autre
        errorBuilder: imageNotFoundBuilder,
      ),
    );
  }
}
