import 'package:material_ui/material_ui.dart';

//////////////////////////////////////////////////////
//              ANTI DOUBLE-CLIC                    //
//////////////////////////////////////////////////////

/// Empêche de lancer deux fois de suite la même action (ex. double-clic
/// sur « Créer », ou clic + touche Entrée) : deux créations en même temps
/// calculeraient le même ID, et la seconde échouerait.
///
/// Après un clic, l'action est bloquée pendant AU MOINS [delay] (0,5 s),
/// et tant qu'elle n'est pas terminée (une création longue, ex. une fiche
/// qui copie ses pages, n'est jamais lancée deux fois).
///
/// Utilisation dans une fenêtre :
/// ```dart
/// final ClickCooldown cooldown = ClickCooldown();
/// // Bouton : grisé pendant le blocage
/// ListenableBuilder(
///   listenable: cooldown,
///   builder: (context, _) => TextButton(
///     onPressed: cooldown.isBlocked ? null : () => cooldown.run(submit),
///     child: const Text('Créer'),
///   ),
/// );
/// // Touche Entrée : même blocage
/// TextField(onSubmitted: (_) => cooldown.run(submit));
/// ```
class ClickCooldown extends ChangeNotifier {
  ClickCooldown({this.delay = const Duration(milliseconds: 500)});

  /// Durée minimale du blocage après un clic.
  final Duration delay;

  /// true : un clic vient d'avoir lieu, le bouton est inutilisable.
  bool isBlocked = false;

  /// true quand la fenêtre propriétaire a été fermée (voir dispose).
  bool _disposed = false;

  /// Lance [action], sauf si un clic vient déjà d'avoir lieu (ignoré).
  /// Le blocage dure le temps de l'action, et au moins [delay].
  Future<void> run(Future<void> Function() action) async {
    if (isBlocked || _disposed) return;
    isBlocked = true;
    notifyListeners(); // bouton grisé
    try {
      // On attend les DEUX : l'action, et le délai minimum
      await Future.wait([action(), Future<void>.delayed(delay)]);
    } finally {
      // Même si l'action a échoué (nom déjà pris…) : bouton réutilisable.
      // Si la fenêtre s'est fermée entre-temps (création réussie), il n'y a
      // plus de bouton à prévenir : on ne fait rien.
      isBlocked = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
