import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart' show TextureSwatch;
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/tag_pill.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//            GESTION DES ÉTIQUETTES                //
//////////////////////////////////////////////////////

/// Fenêtre « Gérer : Étiquettes » (Paramètres → Gestion des designs) :
/// - 1re case « + Nouvelle étiquette » : nom + couleur ;
/// - puis toutes les étiquettes, en pastilles. Un clic sur l'une propose
///   Modifier (nom et couleur) ou Supprimer (alerte avec le nombre
///   d'objets qui la portent).
Future<void> showTagManager(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _TagManagerDialog(),
  );
}

/// Fenêtre « Nouvelle étiquette » (nom + couleur). Retourne l'étiquette
/// créée, ou null si on annule. Sert ici, et dans « Ajouter une étiquette »
/// (menu du clic gauche, voir object_info_menu.dart).
Future<Tag?> showCreateTagDialog(BuildContext context) async {
  Tag? created;
  await showDialog<void>(
    context: context,
    barrierDismissible: false, // un clic à côté ne perd pas la saisie
    builder: (_) => _TagEditDialog(
      title: 'Nouvelle étiquette',
      confirm: 'Créer',
      initialName: '',
      initialColor: Tag.defaultColor,
      onSubmit: (name, color) async => created = await TagService().createTag(name, color),
    ),
  );
  return created;
}

class _TagManagerDialog extends StatefulWidget {
  const _TagManagerDialog();

  @override
  State<_TagManagerDialog> createState() => _TagManagerDialogState();
}

class _TagManagerDialogState extends State<_TagManagerDialog> {
  /// Toutes les étiquettes, relues après chaque changement.
  late Future<List<Tag>> _tags = TagService().getAllTags();

  /// Relit la liste.
  void _reload() {
    // Accolades obligatoires : avec « => », setState recevrait le Future en
    // retour, le refuserait (erreur) et ne redessinerait pas
    if (mounted) setState(() { _tags = TagService().getAllTags(); });
  }

  /// « + Nouvelle étiquette » : fenêtre nom + couleur.
  Future<void> _create() async {
    await showCreateTagDialog(context);
    _reload();
  }

  /// Clic sur une étiquette : petite fenêtre Modifier / Supprimer.
  Future<void> _askAction(Tag tag) async {
    final String? choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text(tag.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MenuRow(
              icon: Icons.edit,
              label: 'Modifier',
              onTap: () => Navigator.pop(dialogContext, 'edit'),
            ),
            MenuRow(
              icon: Icons.delete,
              label: 'Supprimer',
              onTap: () => Navigator.pop(dialogContext, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'edit': await _edit(tag);
      case 'delete': await _delete(tag);
    }
  }

  /// « Modifier » : même fenêtre que la création, préremplie.
  Future<void> _edit(Tag tag) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (_) => _TagEditDialog(
        title: "Modifier l'étiquette",
        confirm: 'Enregistrer',
        initialName: tag.name,
        initialColor: tag.color,
        onSubmit: (name, color) => TagService().updateTag(tag.id, name, color),
      ),
    );
    _reload();
  }

  /// « Supprimer » : alerte avec le nombre d'objets qui la portent.
  Future<void> _delete(Tag tag) async {
    final int uses = await TagService().countUses(tag.id);
    if (!mounted) return;
    // Anti double-clic : on ne répond qu'une fois
    bool answered = false;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: const Text('Supprimer ?'),
        content: Text(
          uses == 0
              ? 'Supprimer « ${tag.name} » ? Elle n\'est utilisée par aucun objet.'
              : 'Supprimer « ${tag.name} » ?\n'
                  'Elle est utilisée $uses fois : elle sera retirée de '
                  '${uses == 1 ? 'cet objet' : 'tous ces objets'}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (answered) return; // 2e clic : ignoré
              answered = true;
              Navigator.pop(dialogContext, true);
            },
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await TagService().deleteTag(tag.id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Gérer : Étiquettes'),
      content: SizedBox(
        width: 520,
        height: 400,
        child: FutureBuilder<List<Tag>>(
          future: _tags,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Center(child: Text('Erreur : ${snapshot.error}'));
            final List<Tag> tags = snapshot.data ?? const [];
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1re ligne : « + Nouvelle étiquette »
                  Align(
                    alignment: Alignment.centerLeft,
                    child: MenuRow(icon: Icons.add, label: 'Nouvelle étiquette', onTap: _create),
                  ),
                  const SizedBox(height: 8),
                  // Puis toutes les étiquettes, en pastilles cliquables
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final Tag tag in tags)
                        TagPill.of(tag, onTap: () => _askAction(tag)),
                    ],
                  ),
                ],
              ),
            );
          },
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


//////////////////////////////////////////////////////
//         FENÊTRE NOM + COULEUR                    //
//////////////////////////////////////////////////////

/// Fenêtre de création / modification d'une étiquette :
/// - le nom (la touche Entrée fait comme le bouton [confirm]) ;
/// - la couleur : un rond, qui ouvre la fenêtre de couleur (toutes les
///   couleurs, plus le doré et les marbres) ;
/// - l'aperçu de la pastille, qui change en direct.
/// [onSubmit] reçoit le nom et la couleur ; une erreur (nom vide, ou déjà
/// pris avec la même couleur) est affichée et la fenêtre reste ouverte.
class _TagEditDialog extends StatefulWidget {
  final String title;
  final String confirm;
  final String initialName;
  final int initialColor;
  final Future<void> Function(String name, int color) onSubmit;

  const _TagEditDialog({
    required this.title,
    required this.confirm,
    required this.initialName,
    required this.initialColor,
    required this.onSubmit,
  });

  @override
  State<_TagEditDialog> createState() => _TagEditDialogState();
}

class _TagEditDialogState extends State<_TagEditDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);

  /// Couleur choisie (ARGB, ou nombre d'une texture).
  late int _color = widget.initialColor;

  /// Message d'erreur affiché sous le champ (null = aucun).
  String? _error;

  /// Anti double-clic : bouton bloqué 0,5 s après un clic.
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Rond de couleur : fenêtre de couleur (avec les textures).
  Future<void> _pickColor() async {
    final int? color = await pickIconColor(context, title: 'Couleur', current: _color);
    if (color == null || !mounted) return;
    setState(() {
      _color = color;
      _error = null; // l'erreur venait peut-être de la couleur
    });
  }

  /// Bouton [confirm] (ou Entrée) : enregistre, ou affiche l'erreur.
  Future<void> _submit() async {
    if (_controller.text.trim().isEmpty) return;
    try {
      await widget.onSubmit(_controller.text, _color);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final IconTexture? texture = IconTextures.of(_color);
    final Color border = MenuLook.accent(context);
    return FramedDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Le nom ──
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(hintText: "Nom de l'étiquette", errorText: _error),
              onChanged: (_) => setState(() => _error = null), // aperçu + erreur effacée
              onSubmitted: (_) => _cooldown.run(_submit), // touche Entrée
            ),
            const SizedBox(height: 16),
            // ── La couleur (rond cliquable) et l'aperçu ──
            Row(
              children: [
                const Text('Couleur :'),
                const SizedBox(width: 12),
                Tooltip(
                  message: 'Choisir la couleur',
                  child: InkWell(
                    onTap: _pickColor,
                    customBorder: const CircleBorder(),
                    child: texture != null
                        ? TextureSwatch(texture: texture, size: 30, borderColor: border)
                        : Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Color(_color),
                              shape: BoxShape.circle,
                              border: Border.all(color: border, width: 1.5),
                            ),
                          ),
                  ),
                ),
                const Spacer(),
                // Aperçu de la pastille (nom tapé, couleur choisie)
                Flexible(
                  child: TagPill(
                    name: _controller.text.trim().isEmpty ? 'Aperçu' : _controller.text.trim(),
                    color: _color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        // Grisé pendant le blocage anti double-clic
        ListenableBuilder(
          listenable: _cooldown,
          builder: (context, _) => TextButton(
            onPressed: _cooldown.isBlocked ? null : () => _cooldown.run(_submit),
            child: Text(widget.confirm),
          ),
        ),
      ],
    );
  }
}
