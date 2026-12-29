// ── IDS DU TUTORIEL ── (pas de bandeau « ////// » en tout début de
// fichier : Dart le prendrait pour la doc de la bibliothèque)

/// Les objets du tutoriel ont un ID à part : le type, puis « _tuto_ »
/// (« note_tuto_000001 », « map_tuto_000001 »…). Le type reste au début :
/// l'appli s'en sert pour savoir quel écran ouvrir.
///
/// Pour l'instant, ces objets se modifient comme les autres (voir
/// TutorialService). Ils seront bloqués plus tard, grâce à leur ID.
const String tutorialMark = '_tuto_';

/// Vrai si [id] est celui d'un objet du tutoriel.
bool isTutorialId(String? id) => id != null && id.contains(tutorialMark);

/// À ajouter aux requêtes SQL qui cherchent le plus grand ID d'une table
/// (pour créer le suivant) : les ids du tutoriel ne comptent pas.
const String notTutorial = "WHERE instr(id, '$tutorialMark') = 0";
