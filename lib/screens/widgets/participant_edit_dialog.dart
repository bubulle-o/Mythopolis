import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/screens/calendar_screen.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/screens/widgets/pick_image.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//          PARTICIPANT D'UNE SCÈNE, EN ÉDITION     //
//////////////////////////////////////////////////////

/// Fenêtre pour modifier un participant : nom, image, rôle, âge, effet et
/// liens. Seul le nom est obligatoire.
///
/// L'âge s'écrit à la main, ou se calcule : « Choisir sa naissance » ouvre
/// le calendrier de la frise ; un clic sur un jour suffit. L'âge écrit passe
/// avant l'âge calculé.
class ParticipantEditDialog extends StatefulWidget {
  final Scene scene;
  final SceneParticipant initial;

  /// Le calendrier où choisir la naissance (null : la scène n'en a pas, on
  /// ne peut qu'écrire l'âge).
  final Calendar? calendar;

  const ParticipantEditDialog({
    super.key,
    required this.scene,
    required this.initial,
    required this.calendar,
  });

  @override
  State<ParticipantEditDialog> createState() => _ParticipantEditDialogState();
}

class _ParticipantEditDialogState extends State<ParticipantEditDialog> {
  SceneParticipant get _initial => widget.initial;

  late final TextEditingController _name = TextEditingController(text: _initial.name);
  late final TextEditingController _role = TextEditingController(text: _initial.role);
  late final TextEditingController _age = TextEditingController(text: _initial.typedAge);
  late String? _image = _initial.imagePath;
  late final List<String> _links = [..._initial.links];

  /// Sa naissance (null = aucune), et ce qu'on en sait : son texte et l'âge
  /// calculé (null : pas encore lue).
  late ParticipantBirth? _chosenBirth = _initial.birth;
  ({String label, String? age})? _birth;

  late final QuillController _effect;
  // Créés UNE fois (sinon l'éditeur perd son focus, voir WordEditDialog)
  final FocusNode _editorFocus = FocusNode();
  final ScrollController _editorScroll = ScrollController();

  /// Tous les objets de l'appli (null : pas encore lus).
  List<ObjectNode>? _tree;

  /// true pendant l'enregistrement (bouton grisé : pas de double clic).
  bool _saving = false;


  //////////////////////////////////////////////////////
  //              OUVERTURE, ENREGISTREMENT           //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    final String? effect = _initial.effect;
    // Copier-coller sous Windows, sans les images (voir quill_clipboard.dart)
    _effect = TextOnlyQuillController(
      document: effect == null ? Document() : Document.fromJson(jsonDecode(effect)),
      selection: const TextSelection.collapsed(offset: 0),
    );
    loadObjectTree(context, withScenes: true).then((tree) {
      if (mounted) setState(() => _tree = tree);
    });
    _loadBirth();
  }

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _age.dispose();
    _effect.dispose();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  /// Lit la naissance choisie et calcule l'âge.
  Future<void> _loadBirth() async {
    final ParticipantBirth? chosen = _chosenBirth;
    final birth = chosen == null
        ? null
        : await SceneParticipantService().loadBirth(widget.scene, chosen);
    if (mounted) setState(() => _birth = birth);
  }

  /// « Choisir sa naissance » : un jour du calendrier, ou une naissance qui y
  /// est déjà notée.
  Future<void> _pickBirth(Calendar calendar) async {
    final ParticipantBirth? chosen = await Navigator.push<ParticipantBirth>(
      context,
      MaterialPageRoute(builder: (_) => CalendarScreen(calendar: calendar, pickBirth: true)),
    );
    if (chosen == null) return; // retour sans choisir
    _chosenBirth = chosen;
    await _loadBirth();
  }

  Future<void> _pickImage() async {
    final String? path = await pickAndCropImage(context);
    if (path != null && mounted) setState(() => _image = path);
  }

  /// Ajoute un lien vers un objet de l'appli.
  Future<void> _addLink(List<ObjectNode> tree) async {
    final ObjectNode? node = await showObjectPicker(
      context,
      title: 'Ajouter un lien',
      // Sans ceux qui y sont déjà, ni la scène elle-même
      tree: [
        for (final ObjectNode node in tree)
          if (!_links.contains(node.id) && node.id != widget.scene.id) node,
      ],
    );
    if (node != null && mounted) setState(() => _links.add(node.id));
  }

  /// Le texte de [field], null s'il est vide.
  String? _textOf(TextEditingController field) {
    final String text = field.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    final bool hasEffect = _effect.document.toPlainText().trim().isNotEmpty;
    try {
      await SceneParticipantService().save(
        widget.scene.id,
        SceneParticipant(
          id: _initial.id,
          name: _name.text.trim(),
          imagePath: _image,
          role: _textOf(_role),
          effect: hasEffect ? jsonEncode(_effect.document.toDelta().toJson()) : null,
          typedAge: _textOf(_age),
          birth: _chosenBirth,
          links: _links,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final List<ObjectNode>? tree = _tree;
    return FramedDialog.custom(
      child: SizedBox(
        // Assez large pour la barre d'outils, sans dépasser l'écran
        width: math.min(1000, MediaQuery.sizeOf(context).width * 0.9),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Modifier le participant',
                style: MenuLook.title(context),
                textAlign: TextAlign.center,
              ),
              const MenuDivider(),
              // Le milieu défile si l'écran est petit
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTop(),
                      const SizedBox(height: 16),
                      const Text('Effet de la scène sur ce participant'),
                      const SizedBox(height: 4),
                      ..._buildEffect(),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Liens'),
                          IconButton(
                            onPressed: tree == null ? null : () => _addLink(tree),
                            icon: const Icon(Icons.add, size: 18),
                            tooltip: 'Ajouter un lien',
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final ObjectNode node in _linkNodes)
                            ObjectPill(
                              node: node,
                              onRemove: () => setState(() => _links.remove(node.id)),
                            ),
                        ],
                      ),
                    ],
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
                    // Grisé tant que le nom manque
                    onPressed: _saving || _name.text.trim().isEmpty ? null : _submit,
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

  /// Les objets des liens, dans l'ordre d'ajout.
  List<ObjectNode> get _linkNodes => [
        for (final String id in _links)
          ...?_tree?.where((node) => node.id == id),
      ];

  /// L'image à gauche ; le nom, le rôle et l'âge à droite.
  Widget _buildTop() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildImage(),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nom *'),
                onChanged: (_) => setState(() {}), // (dés)active « Valider »
              ),
              TextField(
                controller: _role,
                decoration: const InputDecoration(labelText: 'Rôle dans la scène'),
              ),
              TextField(
                controller: _age,
                decoration: InputDecoration(
                  labelText: 'Âge',
                  // Champ vide : l'âge calculé, en gris
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  hintStyle: const TextStyle(color: Colors.grey),
                  hintText: switch (_birth?.age) {
                    final String age => '$age (calculé)',
                    null => 'À écrire à la main',
                  },
                ),
              ),
              const SizedBox(height: 4),
              ..._buildBirth(),
            ],
          ),
        ),
      ],
    );
  }

  /// La naissance choisie et sa croix, ou le bouton pour la choisir (s'il y
  /// a un calendrier).
  List<Widget> _buildBirth() {
    final birth = _birth;
    if (_chosenBirth == null) {
      return [
        if (widget.calendar case final Calendar calendar)
          TextButton.icon(
            onPressed: () => _pickBirth(calendar),
            icon: const Icon(Icons.cake_outlined, size: 18),
            label: const Text("Choisir sa naissance pour calculer l'âge"),
          ),
      ];
    }
    return [
      Row(
        children: [
          const Icon(Icons.cake_outlined, size: 18),
          const SizedBox(width: 8),
          Flexible(child: Text(birth == null ? '' : 'Naissance : ${birth.label}')),
          IconButton(
            tooltip: 'Enlever',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() {
              _chosenBirth = null;
              _birth = null;
            }),
          ),
        ],
      ),
      if (birth != null && birth.age == null)
        const Text(
          "Pas d'âge calculé : la scène n'a pas de date, se passe avant la naissance, ou "
          "leurs calendriers ne sont pas associés.",
          style: TextStyle(fontSize: 12),
        ),
    ];
  }

  /// L'image avec une croix, ou un cadre vide ; un clic en choisit une.
  Widget _buildImage() {
    const double size = 120;
    final String? path = _image;
    return Stack(
      children: [
        Tooltip(
          message: "Choisir l'image",
          child: InkWell(
            onTap: _pickImage,
            child: path == null
                ? Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      border: Border.all(color: MenuLook.accent(context)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Icon(Icons.add_photo_alternate_outlined),
                  )
                : Image.file(
                    File(path),
                    width: size,
                    cacheWidth: size.toInt() * 2, // décodée petite : moins de mémoire
                    errorBuilder: (_, _, _) => const ImageNotFound(width: size, height: size),
                  ),
          ),
        ),
        if (path != null)
          Positioned(
            top: 2,
            right: 2,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: () => setState(() => _image = null),
                customBorder: const CircleBorder(),
                child: const Tooltip(
                  message: 'Enlever',
                  child: Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// L'effet : barre d'outils et éditeur (comme la description d'un
  /// évènement).
  List<Widget> _buildEffect() => [
        Listener(
          // Clic sur la barre alors que le curseur est dans un autre champ :
          // l'éditeur prend d'abord le focus
          onPointerDown: (_) {
            if (!_editorFocus.hasFocus) _editorFocus.requestFocus();
          },
          child: QuillToolbar(controller: _effect, kind: TextToolbarKind.pinText),
        ),
        Container(
          height: 160,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            border: Border.all(color: MenuLook.text(context).withValues(alpha: 0.25)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: QuillEditor.basic(
            controller: _effect,
            focusNode: _editorFocus,
            scrollController: _editorScroll,
            config: const QuillEditorConfig(
              expands: true, // clic n'importe où dans le cadre
              customStyleBuilder: textTextureStyle,
            ),
          ),
        ),
      ];
}


//////////////////////////////////////////////////////
//            REPRENDRE D'UNE AUTRE SCÈNE           //
//////////////////////////////////////////////////////

/// Fenêtre pour choisir un participant à reprendre parmi [choices] : son
/// nom, et la scène d'où il vient. Retourne null si on annule.
Future<SceneParticipant?> showReuseParticipantDialog(
    BuildContext context, List<ReusableParticipant> choices) {
  return showDialog<SceneParticipant>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Reprendre un participant'),
      content: SizedBox(
        width: 300,
        height: 400,
        child: choices.isEmpty
            ? const Center(
                child: Text(
                  'Aucun participant à reprendre dans les autres scènes de ses frises.',
                  textAlign: TextAlign.center,
                ),
              )
            : ListView(
                children: [
                  for (final ReusableParticipant choice in choices)
                    ListTile(
                      title: Text(choice.participant.name),
                      subtitle: Text(choice.sceneName),
                      onTap: () => Navigator.pop(dialogContext, choice.participant),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Annuler'),
        ),
      ],
    ),
  );
}
