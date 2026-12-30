// Les réglages du presse-papier sont marqués « expérimentaux » par
// flutter_quill (ils pourraient changer dans une future version) :
// on accepte ce risque, d'où cette ligne qui coupe l'avertissement.
// ignore_for_file: experimental_member_use

import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart'; // Delta, Operation

//////////////////////////////////////////////////////
//              COPIER-COLLER (QUILL)               //
//////////////////////////////////////////////////////

// Pourquoi ce fichier :
// au collage (Ctrl+V), flutter_quill essaie d'abord de lire le presse-papier
// au format HTML (pour garder gras, couleurs… du texte copié AILLEURS :
// navigateur, Word…). Sous Windows, cette lecture plante dans le paquet
// quill_native_bridge_windows (« Failed to lock global memory ») et le
// plantage annule TOUT le collage : rien n'est collé.
//
// Solution : on coupe ce « collage enrichi externe ». Quill passe alors
// directement au texte simple du presse-papier, qui marche.
// - texte copié hors de l'appli : collé sans sa mise en forme ;
// - texte copié DANS l'appli : Quill garde sa propre copie avec le style,
//   il est donc recollé avec sa mise en forme.

/// Réglages communs à tous les QuillController modifiables de l'appli
/// (à donner au paramètre `config:` de QuillController).
const QuillControllerConfig appQuillControllerConfig = QuillControllerConfig(
  clipboardConfig: QuillClipboardConfig(
    // Pas de lecture HTML du presse-papier (voir plus haut)
    enableExternalRichPaste: false,
  ),
);


//////////////////////////////////////////////////////
//              TEXTES SANS IMAGE                   //
//////////////////////////////////////////////////////

// Pourquoi ce controller :
// seules les notes et les scènes savent afficher une image DANS un texte.
// Un passage copié dans une note emporte ses images : collé dans une
// rubrique, une fiche, une épingle…, il ferait planter l'éditeur.

/// Un QuillController qui n'accepte que du texte (mis en forme) : au
/// collage, les images sont retirées et le texte reste. À utiliser partout,
/// sauf dans les notes et les scènes.
class TextOnlyQuillController extends QuillController {
  TextOnlyQuillController({
    required super.document,
    required super.selection,
    super.onReplaceText,
    super.readOnly,
  }) : super(config: appQuillControllerConfig); // copier-coller sous Windows

  /// Le caractère invisible qui tient la place d'une image dans un texte.
  static const String _imageMark = '\uFFFC';

  /// Tout ce qui est tapé ou collé passe par ici : [data] est du texte
  /// simple, du texte mis en forme (Delta) ou une image seule (Embeddable).
  @override
  void replaceText(
    int index,
    int len,
    Object? data,
    TextSelection? textSelection, {
    bool ignoreFocus = false,
    bool shouldNotifyListeners = true,
  }) {
    if (data is Embeddable) return; // une image seule : rien à coller

    Object? kept = data;
    TextSelection? cursor = textSelection;

    if (data is Delta) {
      // Texte mis en forme : on ne recopie que les morceaux de texte
      final Delta textOnly = Delta();
      for (final Operation part in data.toList()) {
        if (part.data is String) textOnly.insert(part.data, part.attributes);
      }
      if (textOnly.isEmpty) return; // il n'y avait que des images
      kept = textOnly;
    } else if (data is String && data.contains(_imageMark)) {
      // Texte simple : on enlève les marques, et on recule le curseur
      // d'autant (il était prévu après le texte entier)
      final String text = data.replaceAll(_imageMark, '');
      if (text.isEmpty) return;
      final int removed = data.length - text.length;
      cursor = textSelection?.copyWith(
        baseOffset: textSelection.baseOffset - removed,
        extentOffset: textSelection.extentOffset - removed,
      );
      kept = text;
    }

    super.replaceText(
      index,
      len,
      kept,
      cursor,
      ignoreFocus: ignoreFocus,
      shouldNotifyListeners: shouldNotifyListeners,
    );
  }
}


//////////////////////////////////////////////////////
//            COPIER UN TEXTE EN LECTURE            //
//////////////////////////////////////////////////////

// Pourquoi ce widget :
// Ctrl+C et Ctrl+A ne vont qu'à l'éditeur qui a le FOCUS clavier. En
// édition, l'éditeur l'a déjà (on y écrit). En lecture, personne ne le
// lui donne : quand on sélectionne en glissant la souris, Quill ne le
// prend pas tout seul → Ctrl+C part ailleurs et rien n'est copié.
//
// Solution : dès qu'on appuie sur un bouton de la souris (ou du doigt)
// sur le texte, on donne le focus à l'éditeur. Le glisser qui suit
// sélectionne le texte, et Ctrl+C / Ctrl+A marchent.

/// Enveloppe un QuillEditor EN LECTURE : appuyer dessus lui donne le
/// focus clavier, pour que Ctrl+C (copier) et Ctrl+A (tout sélectionner)
/// fonctionnent. [focusNode] doit être celui donné au QuillEditor.
class FocusOnPointerDown extends StatelessWidget {
  final FocusNode focusNode;
  final Widget child;

  const FocusOnPointerDown({
    super.key,
    required this.focusNode,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    // Listener (et non GestureDetector) : il voit l'appui SANS le
    // « consommer », donc la sélection et les liens de Quill marchent
    // toujours normalement.
    return Listener(
      onPointerDown: (_) => focusNode.requestFocus(),
      child: child,
    );
  }
}
