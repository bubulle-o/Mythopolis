import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_line.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_textures.dart';


// Dessins communs à la rubrique (rubric_screen.dart) et à l'éditeur de
// template (modify_rubric_template_screen.dart) : ainsi le template
// montre exactement à quoi ressemblera la rubrique.


//////////////////////////////////////////////////////
//                CARTE DE CATÉGORIE                //
//////////////////////////////////////////////////////

/// Le cadre d'une catégorie : fond en marbre sombre (dark_theme/back.jpg),
/// coins arrondis, fin bord gris.
class RubricCardBox extends StatelessWidget {
  final Widget child;

  const RubricCardBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // Couleur unie du marbre, le temps que l'image se charge
        color: Color(IconTextures.darkMarble.plain),
        image: DecorationImage(
          // Décodée à 1024 px de large (assez pour une carte, moins de
          // mémoire) ; couvre toute la carte, le surplus est coupé
          image: ResizeImage(AssetImage(IconTextures.darkMarble.asset), width: 1024),
          fit: BoxFit.cover,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade700),
      ),
      child: child,
    );
  }
}

/// La barre jaune sous le nom d'une catégorie (toute la largeur).
class RubricCategoryBar extends StatelessWidget {
  const RubricCategoryBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 2,
      margin: const EdgeInsets.only(top: 2, bottom: 6),
      color: Colors.amber,
    );
  }
}


//////////////////////////////////////////////////////
//                    TUILES                        //
//////////////////////////////////////////////////////

/// Une tuile nombre (taille fixe) : libellé en haut, valeur en grand juste
/// dessous, et la petite valeur dans un rond à cheval sur le bord du bas
/// (pas de rond si [small] est null).
/// [value] et [small] : ce qui est écrit (voir valueText / smallText), ou
/// les cases où l'on tape.
class RubricTile extends StatelessWidget {
  /// Côté de la tuile.
  static const double size = 96;

  /// Hauteur (et largeur minimale) du rond de la petite valeur : un petit
  /// rond, qui s'allonge en ovale si la valeur est plus longue (24 px,
  /// pour loger la petite valeur en 15 px).
  static const double bubble = 24;

  /// Taille du texte de la petite valeur (écrite, ou case où l'on tape).
  static const double smallFontSize = 15;

  final String label;
  final Widget value;
  final Widget? small;

  const RubricTile({super.key, required this.label, required this.value, this.small});

  /// La valeur écrite en grand (28 px ; réduite si elle est trop longue
  /// pour tenir).
  static Widget valueText(String text) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
      );

  /// La petite valeur écrite dans le rond (smallFontSize, 15 px).
  static Widget smallText(String text) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: smallFontSize, fontWeight: FontWeight.bold),
      );

  @override
  Widget build(BuildContext context) {
    final Widget? small = this.small;

    // La tuile (carré) ; s'il y a une petite valeur, elle est dans un
    // rond posé à cheval sur le bord du bas (voir plus bas)
    final Widget box = Container(
      width: size,
      height: size,
      // En bas : de la place pour la moitié du rond, qui mord sur la tuile
      padding: EdgeInsets.fromLTRB(6, 6, 6, small == null ? 6 : bubble / 2 + 2),
      // Coins coupés en biais (pans de 14 px), comme une plaque
      decoration: ShapeDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        shape: BeveledRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.grey),
        ),
      ),
      child: Column(
        // Libellé et valeur groupés au centre de la tuile (rapprochés)
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Libellé (15 px)
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          // Petit écart entre le libellé et la valeur
          const SizedBox(height: 2),
          value,
        ],
      ),
    );
    if (small == null) return box; // pas de petite valeur : pas de rond

    // Petite valeur : dans un rond (s'élargit en pilule si elle est
    // longue), centré sur le bord du bas de la tuile. Son fond est opaque
    // (le gris du marbre sombre) pour cacher le bord de la tuile dessous.
    final Widget round = Container(
      height: bubble,
      constraints: const BoxConstraints(minWidth: bubble, maxWidth: size - 8),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: Color(IconTextures.darkMarble.plain),
        borderRadius: BorderRadius.circular(bubble / 2),
        border: Border.all(color: Colors.grey),
      ),
      // Center(widthFactor: 1) : centré en hauteur, mais aussi large que
      // son texte seulement (sinon le rond s'étale sur toute la tuile)
      child: Center(widthFactor: 1, child: small),
    );

    // La tuile, plus le bas du rond qui dépasse (moitié de sa hauteur)
    return SizedBox(
      width: size,
      height: size + bubble / 2,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          box,
          // Centre du rond = bord du bas de la tuile
          Positioned(top: size - bubble / 2, child: round),
        ],
      ),
    );
  }
}

/// Une tuile menu déroulant (taille fixe) : libellé en petit en haut, le
/// choix [child] au centre, réduit pour tenir. Pas de petite valeur.
class RubricChoiceTile extends StatelessWidget {
  final String label;
  final Widget child;

  const RubricChoiceTile({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: RubricTile.size,
      height: RubricTile.size,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          Expanded(
            child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)),
          ),
        ],
      ),
    );
  }
}


//////////////////////////////////////////////////////
//        ALIGNEMENT DES RÉPONSES (EN LIGNE)        //
//////////////////////////////////////////////////////

// Petite marge entre le libellé le plus long et les réponses
const double _answerMargin = 12;

/// Le libellé tel qu'il est écrit devant la réponse : « Libellé : » pour
/// un texte ou une date, « Libellé » pour un menu déroulant.
String rubricLineLabel(RubricField field) =>
    field.type == RubricFieldType.choice ? field.label : '${field.label} :';

/// Largeur (en px) du libellé de [field], écrit en gras.
double _labelTextWidth(BuildContext context, RubricField field) {
  final TextPainter painter = TextPainter(
    text: TextSpan(
      text: rubricLineLabel(field),
      style: DefaultTextStyle.of(context).style.merge(const TextStyle(fontWeight: FontWeight.bold)),
    ),
    textScaler: MediaQuery.textScalerOf(context),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  return painter.width;
}

/// Où commencent les réponses des textes, menus déroulants et dates seuls sur
/// leur ligne, parmi les lignes [lines] d'une catégorie, dans une carte
/// large de [cardWidth] : id du champ → position de la réponse (depuis la
/// gauche).
///
/// Règle :
/// - on suit les lignes de la catégorie dans l'ordre, TOUTES (même
///   celles cachées en lecture : la position est la même en lecture et
///   en édition) ;
/// - des textes / menus qui se suivent forment une série ; leurs
///   réponses commencent toutes après le libellé le plus long de la
///   série, plus une petite marge ;
/// - la position ne dépasse jamais 40 % de la carte : une ligne dont le
///   libellé est trop long pour ça ne peut pas suivre l'alignement ;
/// - toute ligne qui ne peut pas suivre l'alignement (libellé trop
///   long, nombre, photo, jauge, tuile, tableau) coupe la série ; une
///   nouvelle série commence à la ligne suivante qui le peut.
/// Une ligne au libellé trop long : réponse à 40 % de la carte, son
/// libellé passe à la ligne.
Map<String, double> rubricAnswerColumns(BuildContext context, List<RubricLine> lines, double cardWidth) {
  final double maxColumn = cardWidth * 0.4;
  final Map<String, double> columns = {};
  // Série en cours : ses champs et sa position (libellé le plus long)
  final List<RubricField> run = [];
  double runColumn = 0;

  // Fin de la série : tous ses champs reçoivent sa position
  void closeRun() {
    for (final RubricField field in run) {
      columns[field.id] = runColumn;
    }
    run.clear();
    runColumn = 0;
  }

  for (final RubricLine line in lines) {
    final RubricField? field = line is RubricFieldLine ? line.field : null;
    final bool aligned = field != null &&
        !field.isTile &&
        (field.type == RubricFieldType.text ||
            field.type == RubricFieldType.choice ||
            field.type == RubricFieldType.date);
    if (!aligned) {
      closeRun(); // nombre, photo, jauge, tuile, tableau : coupe la série
      continue;
    }
    final double column = _labelTextWidth(context, field) + _answerMargin;
    if (column > maxColumn) {
      // Libellé trop long : coupe la série, réponse à 40 %
      closeRun();
      columns[field.id] = maxColumn;
      continue;
    }
    run.add(field);
    if (column > runColumn) runColumn = column;
  }
  closeRun();
  return columns;
}
