import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/word_heading.dart';
import 'package:mythopolis/services/dictionary_service.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/text_textures.dart';


//////////////////////////////////////////////////////
//          FENÊTRE DE DÉFINITION D'UN MOT          //
//////////////////////////////////////////////////////

/// Ouvre la petite fenêtre de la définition du mot [wordId] : le mot en
/// titre, le nom de son dictionnaire en petit, puis la définition.
///
/// Appelée au clic sur un mot du dictionnaire (ou son ✦) dans un texte en
/// lecture (voir openLink), et au clic sur un mot dans un dictionnaire.
/// Les liens de la définition marchent aussi : un autre mot du
/// dictionnaire ouvre SA fenêtre par-dessus, une note s'ouvre…
///
/// Mot supprimé entre-temps : petit message en bas de l'écran.
Future<void> showWordDefinition(BuildContext context, String wordId) async {
  // Lecture du mot et de son dictionnaire AVANT d'ouvrir la fenêtre
  final DictionaryWord word;
  final Dictionary dictionary;
  try {
    word = await DictionaryService().loadWord(wordId);
    dictionary = await DictionaryService().loadDictionary(word.parentDictionary);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Ce mot n'existe plus.")));
    }
    return;
  }
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (dialogContext) => _WordDefinitionDialog(word: word, dictionary: dictionary),
  );
}

/// La fenêtre elle-même (voir showWordDefinition).
class _WordDefinitionDialog extends StatefulWidget {
  final DictionaryWord word;
  final Dictionary dictionary;

  const _WordDefinitionDialog({required this.word, required this.dictionary});

  @override
  State<_WordDefinitionDialog> createState() => _WordDefinitionDialogState();
}

class _WordDefinitionDialogState extends State<_WordDefinitionDialog> {
  /// La définition, en lecture seule (null : pas de définition).
  QuillController? _controller;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final String definition = widget.word.definition;
    if (definition.isNotEmpty) {
      _controller = QuillController(
        document: Document.fromJson(jsonDecode(definition)),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: true,
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final QuillController? controller = _controller;
    final Size screen = MediaQuery.sizeOf(context);

    return FramedDialog(
      // « elfe [ɛlf] nom m. » (voir WordHeading)
      title: WordHeading(word: widget.word),
      content: SizedBox(
        // Petite fenêtre : 420 px de large au plus, sans dépasser l'écran
        width: math.min(420, screen.width * 0.9),
        child: ConstrainedBox(
          // Longue définition : elle défile dans la fenêtre
          constraints: BoxConstraints(maxHeight: screen.height * 0.5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Le dictionnaire du mot, en petit et en italique
              Text(
                widget.dictionary.name,
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: MenuLook.text(context).withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              if (controller == null)
                // Pas de définition
                Text(
                  'Pas encore de définition.',
                  style: TextStyle(color: MenuLook.text(context).withValues(alpha: 0.7)),
                )
              else
                // Flexible : la définition prend la place restante et défile
                Flexible(
                  child: Scrollbar(
                    controller: _scrollController,
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      child: QuillEditor.basic(
                        controller: controller,
                        config: QuillEditorConfig(
                          scrollable: false, // c'est la fenêtre qui défile
                          showCursor: false,
                          // Couleurs texturées (doré, marbres) du texte
                          customStyleBuilder: textTextureStyle,
                          // Liens de la définition : autre mot, note, web…
                          onLaunchUrl: (url) => openLink(context, url),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
