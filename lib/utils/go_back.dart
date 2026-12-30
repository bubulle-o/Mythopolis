import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Revient en arrière, page par page, jusqu'à [target] (null : jusqu'à
/// l'accueil, qui est toujours la première page).
///
/// Chaque page est quittée comme avec le bouton Retour, et non fermée d'un
/// coup : une page en édition a donc le temps d'enregistrer. Si elle ne se
/// ferme pas (l'enregistrement a échoué, et elle demande quoi faire), on
/// s'arrête sur elle.
Future<void> goBackTo(NavigatorState navigator, {Route<dynamic>? target}) async {
  while (navigator.mounted) {
    // La page du dessus (popUntil qui s'arrête tout de suite : il ne ferme
    // rien, il sert juste à la lire)
    late Route<dynamic> top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    if (top.isFirst || top == target) return; // arrivé

    // On la quitte, et on attend qu'elle soit vraiment fermée. Au bout de
    // 2 secondes, on abandonne : elle a une question à poser
    final Future<bool> closed = top.popped
        .then((_) => true)
        .timeout(const Duration(seconds: 2), onTimeout: () => false);
    unawaited(navigator.maybePop());
    if (!await closed) return;
  }
}
