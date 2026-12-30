import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/dictionary.dart';


//////////////////////////////////////////////////////
//          EN-TÊTE D'UNE ENTRÉE DE DICTIONNAIRE    //
//////////////////////////////////////////////////////

/// La ligne d'en-tête d'un mot, comme dans un vrai dictionnaire :
///
///   **elfe** [ɛlf] *nom m.*
///
/// - le mot en gras (suivi, s'il a plusieurs définitions, du numéro de
///   celle-ci en indice) ;
/// - la prononciation entre crochets (si elle est remplie) ;
/// - le type et le genre abrégé en italique (s'ils sont remplis).
///
/// Prend le style de texte autour (DefaultTextStyle) : la même ligne sert
/// dans la liste du dictionnaire et en titre de la petite fenêtre.
/// [nameSize] : taille du mot (null = celle du texte autour) ; le reste est
/// un peu plus petit que le mot.
/// [showName] : false = seulement la prononciation, le type et le genre
/// (page du dictionnaire : le mot est déjà écrit au-dessus de ses
/// définitions).
class WordHeading extends StatelessWidget {
  final DictionaryWord word;
  final double? nameSize;
  final bool showName;

  const WordHeading({super.key, required this.word, this.nameSize, this.showName = true});

  @override
  Widget build(BuildContext context) {
    final TextStyle base = DefaultTextStyle.of(context).style;
    final double size = nameSize ?? base.fontSize ?? 14;
    // Détails (prononciation, type) : 85 % de la taille du mot
    final double detailSize = size * 0.85;

    final String? pronunciation = word.pronunciation;
    final String typeAndGender = word.typeAndGender;

    return Text.rich(
      TextSpan(
        style: base.copyWith(fontSize: size),
        children: [
          if (showName) ...[
            // Le mot, en gras
            TextSpan(text: word.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            // Le numéro de la définition, en indice (vide s'il n'y en a qu'une)
            TextSpan(text: word.definitionMark),
          ],
          // [prononciation] (deux espaces avant, sauf en début de ligne)
          if (pronunciation != null)
            TextSpan(
              text: '${showName ? '  ' : ''}[$pronunciation]',
              style: TextStyle(fontSize: detailSize, fontWeight: FontWeight.normal),
            ),
          // type et genre, en italique
          if (typeAndGender.isNotEmpty)
            TextSpan(
              text: '${showName || pronunciation != null ? '  ' : ''}$typeAndGender',
              style: TextStyle(
                fontSize: detailSize,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.normal,
              ),
            ),
        ],
      ),
    );
  }
}
