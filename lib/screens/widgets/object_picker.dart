import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/providers/folder_provider.dart';
import 'package:mythopolis/providers/note_provider.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/services/rubric_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/sheet_service.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//        TOUS LES OBJETS RANGÉS DANS L'APPLI       //
//////////////////////////////////////////////////////

/// Un objet de l'arborescence : son ID, son nom, sa profondeur (0 = à
/// l'accueil), les dossiers où il est rangé ([path] : « Monde ›
/// Personnages », vide à l'accueil), et l'objet lui-même ([item] : Note,
/// Folder, Sheet…), pour son icône.
typedef ObjectNode = ({String id, String name, int depth, String path, Object item});

/// Tous les dossiers, notes, fiches, rubriques et cartes, dans l'ordre de
/// l'arborescence : le contenu d'un dossier est juste après lui.
/// [withScenes] : aussi les scènes (liens dans les textes).
Future<List<ObjectNode>> loadObjectTree(BuildContext context, {bool withScenes = false}) async {
  // Providers lus AVANT les attentes (le contexte peut changer pendant)
  final folderProvider = context.read<FolderProvider>();
  final noteProvider = context.read<NoteProvider>();

  final List<Folder> folders = await folderProvider.getAllFolders();
  final List<Note> notes = await noteProvider.getAllNotes();
  final List<Sheet> sheets = await SheetService().getAllSheets();
  final List<MapModel> maps = await MapService().getAllMaps();
  final List<Rubric> rubrics = await RubricService().getAllRubrics();
  final List<Scene> scenes = withScenes ? await SceneService().getAllScenes() : const [];

  final List<ObjectNode> result = [];

  /// Ajoute le contenu du dossier [parentId] (null = l'accueil), puis celui
  /// de ses sous-dossiers. [path] : le chemin de ce dossier.
  void addContentOf(String? parentId, int depth, String path) {
    void add(String id, String name, Object item) =>
        result.add((id: id, name: name, depth: depth, path: path, item: item));

    for (final Note note in notes) {
      if (note.parentFolder == parentId) add(note.id, note.name, note);
    }
    for (final Sheet sheet in sheets) {
      if (sheet.parentFolder == parentId) add(sheet.id, sheet.name, sheet);
    }
    for (final Rubric rubric in rubrics) {
      if (rubric.parentFolder == parentId) add(rubric.id, rubric.name, rubric);
    }
    for (final MapModel map in maps) {
      if (map.parentFolder == parentId) add(map.id, map.name, map);
    }
    for (final Scene scene in scenes) {
      if (scene.parentFolder == parentId) add(scene.id, scene.name, scene);
    }
    for (final Folder folder in folders) {
      if (folder.parentFolder == parentId) {
        add(folder.id, folder.name, folder);
        addContentOf(folder.id, depth + 1, pathInside(path, folder.name));
      }
    }
  }

  addContentOf(null, 0, '');
  return result;
}

/// Le chemin de ce qui est rangé dans le dossier [name], lui-même rangé
/// dans [path] : « Monde » + « Personnages » → « Monde › Personnages ».
String pathInside(String path, String name) => path.isEmpty ? name : '$path › $name';

/// La liste cliquable de l'arborescence, avec une barre de recherche :
/// - sans recherche : icône et nom, décalés selon la profondeur ;
/// - avec : seulement les noms trouvés (majuscules et accents ignorés),
///   sans décalage, et le chemin de chacun en petit dessous.
///
/// [selectedId] : l'objet choisi (vide = aucun). [header] : une ligne en
/// plus, toujours en haut de la liste (ex. « Accueil »).
class ObjectTreeList extends StatefulWidget {
  final List<ObjectNode> tree;
  final String selectedId;
  final ValueChanged<ObjectNode> onTap;
  final Widget? header;

  const ObjectTreeList({
    super.key,
    required this.tree,
    required this.selectedId,
    required this.onTap,
    this.header,
  });

  @override
  State<ObjectTreeList> createState() => _ObjectTreeListState();
}

class _ObjectTreeListState extends State<ObjectTreeList> {
  /// Le texte de la recherche.
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final bool searching = _query.trim().isNotEmpty;
    return Column(
      children: [
        TextField(
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Rechercher',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (text) => setState(() => _query = text),
        ),
        Expanded(
          child: ListView(
            children: [
              ?widget.header,
              for (final ObjectNode node in widget.tree)
                if (matchesSearch(node.name, _query)) // (recherche vide : tous)
                  ListTile(
                    contentPadding: EdgeInsets.only(left: searching ? 16 : 16.0 + node.depth * 20),
                    // Dossiers, fiches, cartes : leur icône coloriée
                    leading: objectIconOf(node.item),
                    title: Text(node.name),
                    subtitle: searching && node.path.isNotEmpty ? Text(node.path) : null,
                    selected: widget.selectedId == node.id,
                    onTap: () => widget.onTap(node),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//            FENÊTRE « CHOISIR UN OBJET »          //
//////////////////////////////////////////////////////

/// Fenêtre pour choisir un objet de [tree], avec une barre de recherche
/// (voir ObjectTreeList) ; un clic le choisit et ferme.
/// Retourne null si on annule. (Sans les objets du tutoriel s'il est masqué.)
Future<ObjectNode?> showObjectPicker(
  BuildContext context, {
  required String title,
  required List<ObjectNode> tree,
}) {
  tree = tree.where((node) => isOffered(node.id)).toList();
  return showDialog<ObjectNode>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: Text(title),
      content: SizedBox(
        width: 300,
        height: 400,
        child: tree.isEmpty
            ? const Center(child: Text("Aucun objet pour l'instant."))
            : ObjectTreeList(
                tree: tree,
                selectedId: '',
                onTap: (node) => Navigator.pop(dialogContext, node),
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


//////////////////////////////////////////////////////
//                OBJET EN PASTILLE                 //
//////////////////////////////////////////////////////

/// Un objet en petit : son icône et son nom, dans une pastille. Un clic
/// appelle [onTap] ; la croix (si [onRemove] est donné) l'enlève.
/// [ObjectPill.text] : la même pastille pour un simple texte, sans objet.
class ObjectPill extends StatelessWidget {
  final ObjectNode? node;
  final String text;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  ObjectPill({super.key, required ObjectNode this.node, this.onTap, this.onRemove})
      : text = node.name;

  const ObjectPill.text(this.text, {super.key, this.onRemove})
      : node = null,
        onTap = null;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MenuLook.text(context).withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (node case final ObjectNode node) ...[
                objectIconOf(node.item, size: 20),
                const SizedBox(width: 6),
              ],
              Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (onRemove != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: InkWell(
                    onTap: onRemove,
                    customBorder: const CircleBorder(),
                    child: const Tooltip(
                      message: 'Enlever',
                      child: Icon(Icons.close, size: 16),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
