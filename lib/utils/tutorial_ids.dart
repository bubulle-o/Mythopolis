// ── IDS DU TUTORIEL ── (pas de bandeau « ////// » en tout début de
// fichier : Dart le prendrait pour la doc de la bibliothèque)

/// Les objets du tutoriel ont un ID à part : le type, puis « _tuto_ »
/// (« note_tuto_000001 », « map_tuto_000001 »…). Le type reste au début :
/// l'appli s'en sert pour savoir quel écran ouvrir.
///
/// Ces objets sont en LECTURE SEULE : les écrans et les menus cachent tout ce
/// qui modifie quand [isTutorialId] répond vrai. On peut les dupliquer : la
/// copie a un ID normal, elle se modifie donc comme le reste.
const String tutorialMark = '_tuto_';

/// Vrai si [id] est celui d'un objet du tutoriel (donc verrouillé).
bool isTutorialId(String? id) => id != null && id.contains(tutorialMark);

/// Le tutoriel est-il masqué (Paramètres) ? COPIE du réglage, lisible partout
/// sans `context`. Tenue à jour par SettingsProvider.
bool isTutorialHidden = false;

/// Peut-on proposer l'objet [id] dans une liste de choix (template d'une
/// fiche, calendrier d'une frise…) ? Ceux du tutoriel : seulement s'il n'est
/// pas masqué. [current] : le choix déjà fait, toujours proposé.
bool isOffered(String id, {String? current}) =>
    id == current || !isTutorialHidden || !isTutorialId(id);

/// À ajouter aux requêtes SQL qui cherchent le plus grand ID d'une table
/// (pour créer le suivant) : les ids du tutoriel ne comptent pas.
const String notTutorial = "WHERE instr(id, '$tutorialMark') = 0";
