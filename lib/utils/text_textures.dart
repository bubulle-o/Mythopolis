import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:mythopolis/utils/icon_textures.dart';


//////////////////////////////////////////////////////
//          TEXTURES DANS LE TEXTE (QUILL)          //
//////////////////////////////////////////////////////

/// À donner à `customStyleBuilder` de chaque QuillEditorConfig.
///
/// Quill appelle cette fonction pour chaque mise en forme d'un morceau de
/// texte. Si c'est une couleur (texte ou fond) qui vaut le code d'une
/// texture (ex. « #01d4af37 » = doré, voir IconTextures.textCode), on
/// renvoie un style qui peint avec l'image au lieu d'une couleur unie :
/// - couleur du texte → `foreground` (les lettres) ;
/// - couleur de fond → `background` (le surlignage).
///
/// Elle enlève aussi le soulignement du texte en indice : c'est le cas du
/// repère ✦ des mots du dictionnaire (voir DictionaryLinks), que Quill
/// soulignerait comme tous les liens. Quill ne nous donne pas le texte
/// lui-même, seulement sa mise en forme : la règle vaut donc pour TOUT
/// texte en indice.
///
/// Sinon on ne change rien (style vide).
TextStyle textTextureStyle(Attribute attribute) {
  // Indice (repère ✦) : pas de trait dessous
  if (attribute.key == Attribute.subscript.key &&
      attribute.value == Attribute.subscript.value) {
    return const TextStyle(decoration: TextDecoration.none);
  }

  // Sinon, seules les couleurs nous intéressent
  final bool isText = attribute.key == Attribute.color.key;
  final bool isBackground = attribute.key == Attribute.background.key;
  if (!isText && !isBackground) return const TextStyle();

  // Le code est-il celui d'une texture ?
  final IconTexture? texture = IconTextures.ofTextCode(attribute.value);
  if (texture == null) return const TextStyle();

  // Pinceau de la texture (null si l'image n'est pas chargée : on garde
  // alors la couleur unie la plus proche)
  final ui.Paint? paint = IconTextures.textPaint(texture);
  if (paint == null) {
    return isText
        ? TextStyle(color: Color(texture.plain))
        : TextStyle(backgroundColor: Color(texture.plain));
  }
  // Flutter enlève tout seul la couleur unie quand on donne un pinceau
  return isText ? TextStyle(foreground: paint) : TextStyle(background: paint);
}
