// ── LIENS VERS LES MOTS DU DICTIONNAIRE ── (pas de bandeau « ////// » en
// tout début de fichier : Dart le prendrait pour la doc de la bibliothèque)

/// Ce qu'il faut savoir sur un mot du dictionnaire placé dans un texte.
///
/// Dans le texte Quill (Delta JSON), un mot du dictionnaire, c'est :
/// - le mot (ex. « elfes »), avec le lien `https://word_00012` ;
/// - juste après, le repère [marker] (✦), en indice, avec le même lien.
/// Un clic sur l'un ou l'autre, en lecture, montre la définition.
class DictionaryLinks {
  DictionaryLinks._();

  /// Le repère ajouté après un mot du dictionnaire. Une seule constante :
  /// pour changer de repère, il suffit de la modifier ici.
  static const String marker = '✦';

  /// Début de l'ID d'un mot (« word_00012 »).
  static const String wordPrefix = 'word_';

  /// Vrai si [id] est l'ID d'un mot du dictionnaire.
  static bool isWordId(String id) => RegExp(r'^word_(tuto_)?\d+$').hasMatch(id);

  /// Vrai si l'opération Quill [op] est un repère ✦ seul (son texte est
  /// exactement le repère). Sert à retirer le repère quand le lien de son
  /// mot disparaît (mot supprimé, ou pas importé).
  static bool isMarkerOp(Map op) => op['insert'] == marker;
}
