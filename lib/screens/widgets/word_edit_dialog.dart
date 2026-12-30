import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//          FENÊTRE D'UNE ENTRÉE (MOT)              //
//////////////////////////////////////////////////////

/// Fenêtre pour créer ou modifier une entrée de dictionnaire :
/// - obligatoires : le mot et la définition ;
/// - facultatifs : la prononciation, le type (texte libre : nom, verbe…)
///   et le genre (menu, pour un nom).
///
/// La définition a la barre de mise en forme des pins (liens internes,
/// liens web, et mots du dictionnaire : une définition peut citer
/// d'autres mots).
///
/// « Valider » appelle [onSubmit] avec ce qui est rempli ; il répond true
/// si le mot est enregistré. S'il répond false (le mot existe déjà, et on a
/// renoncé à lui ajouter une définition) ou échoue (le message s'affiche),
/// la fenêtre reste ouverte.
class WordEditDialog extends StatefulWidget {
  final String title;
  /// Le mot à modifier (null : nouvelle entrée, champs vides).
  final DictionaryWord? initial;
  /// « Ajouter une définition » : le mot qui la reçoit, déjà écrit et pas
  /// modifiable (null : le mot s'écrit librement).
  final String? fixedName;
  final Future<bool> Function(WordDraft draft) onSubmit;

  const WordEditDialog({
    super.key,
    required this.title,
    this.initial,
    this.fixedName,
    required this.onSubmit,
  });

  /// Ouvre la fenêtre ; se termine quand elle est fermée.
  static Future<void> show(
    BuildContext context, {
    required String title,
    DictionaryWord? initial,
    String? fixedName,
    required Future<bool> Function(WordDraft draft) onSubmit,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) => WordEditDialog(
        title: title,
        initial: initial,
        fixedName: fixedName,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  State<WordEditDialog> createState() => _WordEditDialogState();
}

class _WordEditDialogState extends State<WordEditDialog> {
  // Champs simples, préremplis avec le mot modifié (s'il y en a un)
  late final TextEditingController _nameController =
      TextEditingController(text: widget.fixedName ?? widget.initial?.name ?? '');
  late final TextEditingController _pronunciationController =
      TextEditingController(text: widget.initial?.pronunciation ?? '');
  late final TextEditingController _typeController =
      TextEditingController(text: widget.initial?.wordType ?? '');
  late WordGender? _gender = widget.initial?.gender;

  // La définition (texte mis en forme)
  late final QuillController _definitionController;

  // Focus et défilement de l'éditeur, créés UNE fois (voir PinTextDialog :
  // sinon l'éditeur perd son focus à chaque lettre tapée dans un champ)
  final FocusNode _editorFocus = FocusNode();
  final ScrollController _editorScroll = ScrollController();

  /// true pendant l'enregistrement (bouton grisé : pas de double clic).
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final String definition = widget.initial?.definition ?? '';
    // Copier-coller sous Windows, sans les images (voir quill_clipboard.dart)
    _definitionController = TextOnlyQuillController(
      document: definition.isNotEmpty ? Document.fromJson(jsonDecode(definition)) : Document(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    // Pour (dés)activer « Valider » selon que le mot et la définition
    // sont remplis
    _nameController.addListener(_refresh);
    _definitionController.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pronunciationController.dispose();
    _typeController.dispose();
    _definitionController.dispose();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  /// La définition est-elle remplie ? (Espaces seuls = vide.)
  bool get _hasDefinition =>
      _definitionController.document.toPlainText().trim().isNotEmpty;

  /// « Valider » possible : mot et définition remplis, pas déjà en cours.
  bool get _canSubmit =>
      !_saving && _nameController.text.trim().isNotEmpty && _hasDefinition;

  /// Texte d'un champ facultatif : null s'il est vide.
  String? _optional(TextEditingController controller) {
    final String text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  /// Valide : enregistre (onSubmit), puis ferme. Erreur → message, la
  /// fenêtre reste ouverte.
  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _saving = true);
    final WordDraft draft = (
      name: _nameController.text.trim(),
      definition: jsonEncode(_definitionController.document.toDelta().toJson()),
      pronunciation: _optional(_pronunciationController),
      wordType: _optional(_typeController),
      gender: _gender,
    );
    try {
      final bool isSaved = await widget.onSubmit(draft);
      if (!mounted) return;
      if (isSaved) {
        Navigator.pop(context);
      } else {
        setState(() => _saving = false); // on peut corriger le mot
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }

  /// Clic sur la barre d'outils alors que le curseur est dans un champ
  /// simple : on donne d'abord le focus à l'éditeur, pour que le style
  /// choisi s'applique bien à la définition (comme PinTextDialog).
  void _focusEditorFromToolbar(PointerDownEvent _) {
    if (!_editorFocus.hasFocus) _editorFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    // Fenêtre libre, dans le cadre des menus (bord doré, fond sombre)
    return FramedDialog.custom(
      child: SizedBox(
        // Assez large pour la barre d'outils, sans dépasser l'écran
        width: math.min(1200, MediaQuery.sizeOf(context).width * 0.9),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Titre en or, puis le trait doré
              Text(widget.title, style: MenuLook.title(context), textAlign: TextAlign.center),
              const MenuDivider(),

              // ── Ligne 1 : le mot (obligatoire) et sa prononciation ──
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _nameController,
                      enabled: widget.fixedName == null, // grisé s'il est imposé
                      autofocus: widget.fixedName == null,
                      decoration: const InputDecoration(labelText: 'Mot *'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _pronunciationController,
                      autofocus: widget.fixedName != null, // 1er champ à remplir
                      decoration: const InputDecoration(
                        labelText: 'Prononciation',
                        hintText: 'ex. ɛlf',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // ── Ligne 2 : type (texte libre) et genre (menu) ──
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _typeController,
                      decoration: const InputDecoration(
                        labelText: 'Type',
                        hintText: 'ex. nom, verbe, adjectif…',
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: DropdownButtonFormField<WordGender?>(
                      initialValue: _gender,
                      decoration: const InputDecoration(labelText: 'Genre (si nom)'),
                      items: [
                        // 1er choix : pas de genre
                        const DropdownMenuItem(value: null, child: Text('—')),
                        for (final WordGender gender in WordGender.values)
                          DropdownMenuItem(value: gender, child: Text(gender.label)),
                      ],
                      onChanged: (gender) => setState(() => _gender = gender),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── La définition (obligatoire), avec sa barre d'outils ──
              const Text('Définition *'),
              const SizedBox(height: 4),
              Listener(
                onPointerDown: _focusEditorFromToolbar,
                child: QuillToolbar(
                  controller: _definitionController,
                  kind: TextToolbarKind.pinText,
                ),
              ),
              Container(
                height: 240,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  // Bordure discrète, de la couleur du texte des menus
                  border: Border.all(color: MenuLook.text(context).withValues(alpha: 0.25)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: QuillEditor.basic(
                  controller: _definitionController,
                  focusNode: _editorFocus,
                  scrollController: _editorScroll,
                  config: const QuillEditorConfig(
                    // Clic n'importe où dans le cadre : le curseur y va
                    expands: true,
                    // Couleurs texturées (doré, marbres) du texte
                    customStyleBuilder: textTextureStyle,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler'),
                  ),
                  TextButton(
                    // Grisé tant que le mot ou la définition manque
                    onPressed: _canSubmit ? _submit : null,
                    child: const Text('Valider'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
