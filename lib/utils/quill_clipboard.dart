// Les réglages du presse-papier sont marqués « expérimentaux » par
// flutter_quill (ils pourraient changer dans une future version) :
// on accepte ce risque, d'où cette ligne qui coupe l'avertissement.
// ignore_for_file: experimental_member_use

import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';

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
