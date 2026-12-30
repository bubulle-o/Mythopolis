import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/dictionary_service.dart';
import 'package:mythopolis/utils/plain_text.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//      CHOISIR UN MOT PARMI LES DICTIONNAIRES      //
//////////////////////////////////////////////////////

/// Fenêtre avec tous les mots de tous les dictionnaires (de A à Z, le
/// dictionnaire de chacun en petit dessous) et une barre de recherche. Un
/// mot à plusieurs définitions a une ligne pour chacune (elfe₁, elfe₂), avec
/// le début de la définition pour choisir la bonne.
///
/// Sert à placer un mot dans un texte (voir QuillToolbar) et à relier une
/// saison à une entrée (voir CalendarSettingsScreen).
///
/// [confirmLabel] : le bouton qui valide (« Insérer », « Relier »).
/// [currentWordId] : le mot déjà relié, s'il y en a un ; il est sélectionné
/// au départ, et un bouton « Retirer le lien » apparaît.
///
/// Retourne null si on annule ; sinon le mot choisi, ou un mot null si on a
/// cliqué sur « Retirer le lien ».
Future<({DictionaryWord? word})?> showWordPicker(
  BuildContext context, {
  required String confirmLabel,
  String? currentWordId,
}) async {
  // (Tutoriel masqué : ses mots ne sont pas proposés, sauf celui déjà relié)
  final List<DictionaryWord> words = [
    for (final DictionaryWord word in await DictionaryService().getAllWords())
      if (word.id == currentWordId || isOffered(word.parentDictionary)) word,
  ];
  final List<Dictionary> dictionaries = await DictionaryService().getAllDictionaries();
  if (!context.mounted) return null;
  // ID d'un dictionnaire → son nom (affiché sous chaque mot)
  final Map<String, String> dictionaryNames = {
    for (final Dictionary d in dictionaries) d.id: d.name,
  };
  // Mots à plusieurs définitions : ID → sa définition, sur une seule ligne
  final Map<String, String> definitions = {
    for (final DictionaryWord word in words)
      if (word.definitionNumber != null)
        word.id: plainTextOf(word.definition).replaceAll('\n', ' '),
  };

  String query = ''; // texte de la recherche
  // Mot choisi (null = aucun)
  DictionaryWord? selected = words.where((w) => w.id == currentWordId).firstOrNull;

  return showDialog<({DictionaryWord? word})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        // Mots qui correspondent à la recherche (sans accents ni majuscules)
        final List<DictionaryWord> shown =
            words.where((w) => matchesSearch(w.name, query)).toList();

        return FramedDialog(
          title: const Text('Mot du dictionnaire'),
          content: SizedBox(
            width: 300,
            height: 400,
            child: words.isEmpty
                // Aucun mot nulle part : on explique où en ajouter
                ? const Center(
                    child: Text(
                      "Aucun mot pour l'instant.\nAjoute des mots dans l'onglet "
                      "« Dictionnaires » de l'accueil.",
                      textAlign: TextAlign.center,
                    ),
                  )
                : Column(
                    children: [
                      TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'Rechercher un mot',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (text) => setState(() => query = text),
                      ),
                      Expanded(
                        child: ListView(
                          children: [
                            for (final DictionaryWord word in shown)
                              ListTile(
                                title: Text(word.displayName), // « elfe₂ »
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Le début de la définition, coupé par « … »
                                    if (definitions[word.id] case final String definition)
                                      Text(
                                        definition,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontStyle: FontStyle.italic),
                                      ),
                                    Text(dictionaryNames[word.parentDictionary] ?? ''),
                                  ],
                                ),
                                selected: selected?.id == word.id,
                                onTap: () => setState(() => selected = word),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          actions: [
            // Seulement s'il y a déjà un lien
            if (currentWordId != null)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, (word: null)),
                child: const Text('Retirer le lien'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            TextButton(
              // Grisé tant qu'aucun mot n'est choisi
              onPressed:
                  selected == null ? null : () => Navigator.pop(dialogContext, (word: selected)),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    ),
  );
}
