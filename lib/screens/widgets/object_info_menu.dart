import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/object_menu.dart';
import 'package:mythopolis/screens/widgets/tag_manager.dart';
import 'package:mythopolis/screens/widgets/tag_pill.dart';
import 'package:mythopolis/services/backlink_service.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//              MENU DU CLIC GAUCHE                 //
//////////////////////////////////////////////////////

/// Menu du clic gauche sur un dossier, une note, une fiche ou une carte.
/// Même présentation que le menu du clic droit (écran assombri, icône
/// éclairée, cadre doré à côté de l'icône : voir showObjectMenu).
///
/// Contenu, de haut en bas :
/// - « Étiquettes : » : les étiquettes POSÉES sur l'objet, en pastilles
///   (× pour en retirer une) ;
/// - « + Ajouter une étiquette » : choisir parmi les étiquettes existantes,
///   ou en créer une (elles se modifient et se suppriment dans les
///   Paramètres → Gestion des designs → Étiquettes, voir tag_manager.dart) ;
/// - « Cité par : » : les objets qui ont un lien vers celui-ci
///   (« Fiche : nom »…), cliquables.
///
/// [onChanged] est appelé à la fermeture si des étiquettes ont changé, ou
/// au retour d'un objet ouvert depuis « Cité par » (l'écran recharge alors
/// sa liste).
///
/// Clic sur l'icône éclairée : le menu se ferme et la fonction répond
/// true → c'est l'écran qui ouvre l'objet (comme au double clic, voir
/// GridItem). Sinon elle répond false.
Future<bool> showObjectInfoMenu(
  BuildContext context,
  Object item,
  Rect iconRect, {
  VoidCallback? onChanged,
}) async {
  bool changed = false; // des étiquettes ont-elles changé ?
  // Ce que le menu renvoie en se fermant :
  // - l'ID de l'objet lui-même : clic sur son icône éclairée ;
  // - l'ID d'un autre objet : rétrolien cliqué (ouvert APRÈS la fermeture) ;
  // - null : fermé sans rien choisir.
  final String ownId = idOf(item);
  final String? openedId = await showGeneralDialog<String>(
    context: context,
    barrierDismissible: true, // clic à côté = fermer
    barrierLabel: 'Fermer le menu',
    barrierColor: Colors.black.withValues(alpha: 0.6), // l'écran assombri
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (dialogContext, _, _) => _InfoMenu(
      item: item,
      iconRect: iconRect,
      onTagsChanged: () => changed = true,
    ),
  );

  // Clic sur l'icône éclairée : l'écran ouvre l'objet lui-même
  // (étiquettes changées : la liste sera de toute façon relue au retour)
  if (openedId == ownId) {
    if (changed) onChanged?.call();
    return true;
  }
  if (openedId != null && context.mounted) {
    await openObject(context, openedId); // attend le retour
    changed = true; // l'objet ouvert a pu être modifié
  }
  if (changed) onChanged?.call();
  return false;
}

class _InfoMenu extends StatefulWidget {
  final Object item;
  final Rect iconRect;
  final VoidCallback onTagsChanged;

  const _InfoMenu({
    required this.item,
    required this.iconRect,
    required this.onTagsChanged,
  });

  @override
  State<_InfoMenu> createState() => _InfoMenuState();
}

class _InfoMenuState extends State<_InfoMenu> {
  /// ID de l'objet (« note_00012 »…).
  late final String _id = idOf(widget.item);

  /// Objet du tutoriel : ses étiquettes ne se changent pas.
  bool get _isLocked => isTutorialId(_id);

  /// Les étiquettes posées sur l'objet.
  List<Tag> _tags = const [];

  /// Les objets qui le citent (null = en cours de lecture).
  List<Backlink>? _backlinks;

  @override
  void initState() {
    super.initState();
    _reloadTags();
    BacklinkService().citing(_id).then((links) {
      if (mounted) setState(() => _backlinks = links);
    });
  }

  /// Relit les étiquettes de l'objet.
  Future<void> _reloadTags() async {
    final List<Tag> tags = await TagService().tagsOf(_id);
    if (mounted) setState(() => _tags = tags);
  }

  /// Après un changement d'étiquettes : on relit, et on prévient l'écran.
  Future<void> _afterTagChange() async {
    widget.onTagsChanged();
    await _reloadTags();
  }


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// × sur une étiquette : retirée de cet objet (elle reste dans la liste).
  Future<void> _remove(Tag tag) async {
    await TagService().removeTagFrom(_id, tag.id);
    await _afterTagChange();
  }

  /// « + Ajouter une étiquette » : en choisir ou en créer une, posée
  /// aussitôt sur l'objet.
  Future<void> _addTag() async {
    final Tag? tag = await _pickTag(context, exclude: _tags);
    if (tag == null) return; // fermée sans choix
    await TagService().addTagTo(_id, tag.id);
    await _afterTagChange();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final Rect rect = widget.iconRect;
    return Stack(
      children: [
        // ── L'icône, redessinée par-dessus l'ombre (donc éclairée).
        //    Un clic dessus ferme le menu en renvoyant l'ID de l'objet :
        //    il sera ouvert (voir showObjectInfoMenu) ──
        Positioned.fromRect(
          rect: rect,
          child: MouseRegion(
            cursor: SystemMouseCursors.click, // main, comme dans la grille
            child: GestureDetector(
              behavior: HitTestBehavior.opaque, // toute la case, pas que le dessin
              onTap: () => Navigator.pop(context, _id),
              child: objectIconOf(widget.item, size: rect.shortestSide),
            ),
          ),
        ),

        // ── Le menu, à côté de l'icône (même placement que le clic droit) ──
        CustomSingleChildLayout(
          delegate: SideMenuLayout(rect),
          child: SizedBox(
            width: _menuWidth,
            child: MenuFrame(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              // Défile si le menu est plus haut que l'écran (beaucoup de
              // rétroliens)
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._buildTagSection(),
                    const MenuDivider(),
                    ..._buildBacklinkSection(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Largeur du menu du clic gauche.
  static const double _menuWidth = 260;

  /// Titre d'une partie du menu (« Étiquettes : », « Cité par : »), en or.
  Widget _buildHeader(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        child: Text(
          text,
          style: TextStyle(
            color: MenuLook.accent(context),
            fontSize: 18,
            fontFamily: MenuLook.titleFont,
          ),
        ),
      );

  /// Texte grisé quand une partie est vide (« Aucune étiquette »…).
  Widget _buildEmpty(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Text(
          text,
          style: TextStyle(
            color: MenuLook.text(context).withValues(alpha: 0.6),
            fontStyle: FontStyle.italic,
          ),
        ),
      );

  /// Partie « Étiquettes » : les étiquettes posées, puis le « + ».
  List<Widget> _buildTagSection() => [
        _buildHeader('Étiquettes :'),
        if (_tags.isEmpty)
          _buildEmpty('Aucune étiquette')
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final Tag tag in _tags)
                  TagPill.of(tag, onRemove: _isLocked ? null : () => _remove(tag)),
              ],
            ),
          ),
        if (!_isLocked)
          MenuRow(icon: Icons.add, label: 'Ajouter une étiquette', onTap: _addTag),
      ];

  /// Partie « Cité par » : un objet par ligne, « Type : nom ». Un clic
  /// ferme le menu et ouvre l'objet (voir showObjectInfoMenu).
  List<Widget> _buildBacklinkSection() {
    final List<Backlink>? links = _backlinks;
    return [
      _buildHeader('Cité par :'),
      if (links == null)
        _buildEmpty('Recherche…')
      else if (links.isEmpty)
        _buildEmpty('Aucun objet')
      else
        for (final Backlink link in links)
          MenuRow(
            icon: null,
            label: '${link.kind} : ${link.name}',
            onTap: () => Navigator.pop(context, link.id),
          ),
    ];
  }
}


//////////////////////////////////////////////////////
//         CHOIX (OU CRÉATION) D'UNE ÉTIQUETTE      //
//////////////////////////////////////////////////////

/// Fenêtre « Ajouter une étiquette » : « + Nouvelle étiquette », puis les
/// étiquettes qui ne sont pas encore sur l'objet ([exclude]), en pastilles.
/// Une étiquette créée, ou cliquée, est choisie (fenêtre fermée). Retourne
/// l'étiquette choisie (null si fermée sans choix).
Future<Tag?> _pickTag(BuildContext context, {required List<Tag> exclude}) async {
  final Set<String> excluded = exclude.map((tag) => tag.id).toSet();
  // Les étiquettes proposées : toutes, sauf celles déjà posées
  final List<Tag> tags = (await TagService().getAllTags())
      .where((tag) => !excluded.contains(tag.id))
      .toList();
  if (!context.mounted) return null;

  return showDialog<Tag>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Ajouter une étiquette'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Créer : fenêtre nom + couleur (la même que dans les
              // Paramètres) ; l'étiquette créée est aussitôt choisie
              MenuRow(
                icon: Icons.add,
                label: 'Nouvelle étiquette',
                onTap: () async {
                  final Tag? created = await showCreateTagDialog(dialogContext);
                  if (created != null && dialogContext.mounted) {
                    Navigator.pop(dialogContext, created);
                  }
                },
              ),
              const SizedBox(height: 8),
              // Les étiquettes existantes
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final Tag tag in tags)
                    TagPill.of(tag, onTap: () => Navigator.pop(dialogContext, tag)),
                ],
              ),
            ],
          ),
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

