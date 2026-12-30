import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart' show DatabaseException;

// ── MESSAGES D'ERREUR ── (pas de bandeau « ////// » en tout début de
// fichier : Dart le prendrait pour la doc de la bibliothèque)

/// Une erreur, écrite pour être comprise par tout le monde.
///
/// - Les erreurs prévues par l'appli (`throw Exception('Le nom est
///   obligatoire.')`) ont déjà un message clair : on le montre, sans le
///   « Exception: » que Dart ajoute devant.
/// - Les autres (fichier bloqué, base de données…) ont un message technique,
///   en anglais : on le remplace par une phrase simple. Le vrai message reste
///   visible dans la console, pour chercher la cause.
/// - Un simple texte (String) est déjà un message : il est montré tel quel.
String errorMessage(Object error) {
  if (error is String) return error;
  const String prefix = 'Exception: ';
  final String text = error.toString();
  if (text.startsWith(prefix)) return text.substring(prefix.length);

  debugPrint('Erreur : $text');
  if (error is FileSystemException) {
    return "Un fichier n'a pas pu être lu ou écrit. Vérifie qu'il n'est pas ouvert "
        "ailleurs, et qu'il reste de la place sur le disque.";
  }
  if (error is DatabaseException) {
    return "Les données n'ont pas pu être lues ou enregistrées. Vérifie qu'il reste "
        'de la place sur le disque, puis réessaie.';
  }
  return "Quelque chose n'a pas marché. Réessaie ; si ça continue, relance l'appli.";
}

/// Montre l'erreur [error] en bas de l'écran.
void showErrorMessage(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessage(error))));
}
