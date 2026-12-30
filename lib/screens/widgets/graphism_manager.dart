import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/rating.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/screens/widgets/empty_photo_shape.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/services/rating_service.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:mythopolis/utils/error_message.dart';


//////////////////////////////////////////////////////
//         GESTION DES IMAGES DE L'UTILISATEUR      //
//////////////////////////////////////////////////////
//
// Une fenêtre de gestion par sorte d'image : designs des dossiers, des
// notes, des fiches, des rubriques, des cartes, des pins, jauges, formes
// des zones photo.
// - Depuis les PARAMÈTRES : 1re case « + » (création), puis les images
//   ajoutées par l'utilisateur ; un clic sur l'une propose de la
//   RENOMMER ou de la SUPPRIMER (seulement ici).
// - Depuis l'utilisation des objets (choix du design, de la jauge, de la
//   forme) : la 1re case de leur fenêtre est aussi un « + », qui ouvre
//   directement la création (fonctions show…Creator ci-dessous).
// Les images sont enregistrées par UserGraphism, avec les règles de nom
// de graphism.md.

/// Les sortes d'images gérables.
enum ManagedGraphism {
  folder('Dossiers'),
  note('Notes'),
  sheet('Fiches'),
  rubric('Rubriques'),
  map('Cartes'),
  pin('Épingles'),
  rating('Jauges'),
  photoZone('Zones photo');

  final String label;
  const ManagedGraphism(this.label);
}

/// Une case de la fenêtre de gestion : un aperçu, un nom, et comment le
/// supprimer (avec le nombre d'objets qui l'utilisent) ou le renommer.
typedef _ManagedItem = ({
  Widget preview,
  String label,
  Future<int> Function() countUses,
  Future<void> Function() delete,
  /// Nom proposé dans la fenêtre « Renommer » (les « _ » en espaces).
  String editName,
  /// Vérifie le nom tapé puis renomme ; lève une exception avec le
  /// message à afficher si le nom ne va pas.
  Future<void> Function(String typed) rename,
});

/// Ouvre la fenêtre de gestion de [what] (depuis les paramètres).
Future<void> showGraphismManager(BuildContext context, ManagedGraphism what) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ManagerDialog(what: what),
  );
}

class _ManagerDialog extends StatefulWidget {
  final ManagedGraphism what;

  const _ManagerDialog({required this.what});

  @override
  State<_ManagerDialog> createState() => _ManagerDialogState();
}

class _ManagerDialogState extends State<_ManagerDialog> {
  /// Les images de l'utilisateur, relues après chaque ajout / suppression.
  late Future<List<_ManagedItem>> _items = _loadItems();

  /// Le type d'objet d'une sorte d'icône (null : jauges, formes).
  ObjectKind? get _kind => switch (widget.what) {
        ManagedGraphism.folder => ObjectKind.folder,
        ManagedGraphism.note => ObjectKind.note,
        ManagedGraphism.sheet => ObjectKind.sheet,
        ManagedGraphism.rubric => ObjectKind.rubric,
        ManagedGraphism.map => ObjectKind.map,
        ManagedGraphism.pin => ObjectKind.pin,
        _ => null,
      };

  /// Liste les images ajoutées par l'utilisateur.
  Future<List<_ManagedItem>> _loadItems() async {
    final ObjectKind? kind = _kind;
    if (kind != null) {
      // Designs d'icônes : aperçu en dégradé de gris
      return [
        for (final String design in IconCatalog.userDesigns(kind))
          (
            preview: ObjectIcon(kind: kind, style: IconStyle(design, const []), size: 80),
            label: IconCatalog.label(design),
            countUses: () => UserGraphism.countDesignUses(kind, design),
            delete: () => UserGraphism.deleteDesign(kind, design),
            editName: design.replaceAll('_', ' '),
            rename: (typed) async {
              // Mêmes règles qu'à la création ; son propre nom ne compte
              // pas comme « déjà pris » (ex. changer juste une majuscule)
              final String name = UserGraphism.cleanName(typed);
              final String? problem = UserGraphism.checkName(
                  name, IconCatalog.designs(kind).where((other) => other != design),
                  rubric: kind == ObjectKind.rubric);
              if (problem != null) throw Exception(problem);
              if (name != design) await UserGraphism.renameDesign(kind, design, name);
            },
          ),
      ];
    }
    if (widget.what == ManagedGraphism.rating) {
      // Jauges de l'utilisateur : aperçu de l'image pleine
      final List<Rating> ratings = await RatingService().getAllRatings();
      return [
        for (final Rating rating in ratings.where((r) => !r.isBuiltIn))
          (
            preview: Image.file(
              File(rating.fullPath),
              height: 70,
              fit: BoxFit.contain,
              // Image introuvable : image « introuvable », même hauteur
              errorBuilder: (context, error, stack) => const ImageNotFound(height: 70),
            ),
            label: rating.name,
            countUses: () => UserGraphism.countRatingUses(rating.id),
            delete: () => UserGraphism.deleteRating(rating),
            editName: rating.name,
            rename: (typed) async {
              // Mêmes règles qu'à la création, comparé aux AUTRES jauges
              final String display = typed.trim();
              final String? problem = UserGraphism.checkName(
                UserGraphism.cleanName(display),
                ratings
                    .where((other) => other.id != rating.id)
                    .map((other) => UserGraphism.cleanName(other.name)),
              );
              if (problem != null) throw Exception(problem);
              await UserGraphism.renameRating(rating, display);
            },
          ),
      ];
    }
    // Formes des zones photo
    final List<String> shapes = await ShapeCatalog.listUserShapePaths();
    return [
      for (final String path in shapes)
        (
          // La forme en gris avec l'icône photo, comme dans les templates
          preview: _ShapePreview(path: path),
          label: ShapeCatalog.nameOf(path),
          countUses: () => UserGraphism.countShapeUses(path),
          delete: () => UserGraphism.deleteShape(path),
          editName: ShapeCatalog.nameOf(path).replaceAll('_', ' '),
          rename: (typed) async {
            // Mêmes règles qu'à la création, comparé aux AUTRES formes
            final String name = UserGraphism.cleanName(typed);
            final List<String> all = await ShapeCatalog.listShapePaths();
            final String? problem = UserGraphism.checkName(
                name, all.where((other) => other != path).map(ShapeCatalog.nameOf));
            if (problem != null) throw Exception(problem);
            if (name != ShapeCatalog.nameOf(path)) await UserGraphism.renameShape(path, name);
          },
        ),
    ];
  }

  /// « + » : création ; la liste est relue ensuite.
  Future<void> _create() async {
    final ObjectKind? kind = _kind;
    if (kind != null) {
      await showIconCreator(context, kind);
    } else if (widget.what == ManagedGraphism.rating) {
      await showRatingCreator(context);
    } else {
      await showShapeCreator(context);
    }
    // Accolades obligatoires : avec « => », setState recevrait le Future de
    // _loadItems en retour, le refuserait (erreur) et ne redessinerait pas
    if (mounted) setState(() { _items = _loadItems(); });
  }

  /// Clic sur une image de l'utilisateur : petit menu Renommer / Supprimer.
  Future<void> _askAction(_ManagedItem item) async {
    final String? choice = await _choose<String>(context, item.label, [
      (value: 'rename', icon: Icons.edit, label: 'Renommer'),
      (value: 'delete', icon: Icons.delete, label: 'Supprimer'),
    ]);
    if (!mounted) return;
    switch (choice) {
      case 'rename': await _askRename(item);
      case 'delete': await _askDelete(item);
    }
  }

  /// « Renommer » : fenêtre avec le nom actuel ; la liste est relue après.
  Future<void> _askRename(_ManagedItem item) async {
    final bool? renamed = await showDialog<bool>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (_) => _RenameDialog(item: item),
    );
    if (renamed != true || !mounted) return;
    setState(() { _items = _loadItems(); }); // accolades : voir _create
  }

  /// « Supprimer » : confirmation (avec le nombre d'objets qui l'utilisent).
  Future<void> _askDelete(_ManagedItem item) async {
    final int uses = await item.countUses();
    if (!mounted) return;
    // Anti double-clic : un 2e clic sur « Supprimer » fermerait aussi la
    // fenêtre de gestion (deux « retour »). On ne répond qu'une fois.
    bool answered = false;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: const Text('Supprimer ?'),
        content: Text(
          uses == 0
              ? 'Supprimer « ${item.label} » ?'
              : 'Supprimer « ${item.label} » ?\n'
                  '$uses élément(s) l\'utilisent : ils reprendront l\'apparence par défaut.',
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
    try {
      await item.delete();
    } catch (e) {
      // Suppression interrompue (ex. fichier impossible à effacer) : on
      // affiche pourquoi
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Suppression incomplète. ${errorMessage(e)}')),
        );
      }
    } finally {
      // Dans TOUS les cas, la liste est relue : elle montre ce qui reste
      // vraiment (même après une erreur)
      await IconCatalog.load();
      UserGraphism.refreshImages();
      if (mounted) setState(() { _items = _loadItems(); }); // accolades : voir _create
    }
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: Text('Gérer : ${widget.what.label}'),
      content: SizedBox(
        width: 520,
        height: 400,
        child: FutureBuilder<List<_ManagedItem>>(
          future: _items,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Center(child: Text('Erreur : ${snapshot.error}'));
            final List<_ManagedItem> items = snapshot.data ?? const [];
            return GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.85,
              children: [
                // 1re case : « + »
                _Tile(
                  preview: const Icon(Icons.add, size: 48),
                  label: 'Nouveau',
                  onTap: _create,
                ),
                for (final _ManagedItem item in items)
                  _Tile(preview: item.preview, label: item.label, onTap: () => _askAction(item)),
              ],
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

/// Fenêtre « Renommer » d'une image de l'utilisateur : le nom actuel
/// prérempli ; un nom refusé affiche son message dans la fenêtre, qui
/// reste ouverte. Retourne true si le nom a changé.
class _RenameDialog extends StatefulWidget {
  final _ManagedItem item;
  const _RenameDialog({required this.item});

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.item.editName);
  String? _error;
  // Anti double-clic : « Renommer » bloqué 0,5 s après un clic
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void dispose() {
    _controller.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    try {
      await widget.item.rename(_controller.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      // Nom refusé (déjà pris, caractère interdit…) : on dit pourquoi
      if (mounted) setState(() => _error = errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Renommer'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Nouveau nom'),
              onSubmitted: (_) => _cooldown.run(_submit), // touche Entrée
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: MenuLook.theme(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        // Grisé pendant le blocage anti double-clic
        ListenableBuilder(
          listenable: _cooldown,
          builder: (context, _) => FilledButton(
            onPressed: _cooldown.isBlocked ? null : () => _cooldown.run(_submit),
            child: const Text('Renommer'),
          ),
        ),
      ],
    );
  }
}

/// Une case cliquable : aperçu + nom dessous.
class _Tile extends StatelessWidget {
  final Widget preview;
  final String label;
  final VoidCallback onTap;

  const _Tile({required this.preview, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: MenuLook.theme(context).dividerColor),
        ),
        child: Column(
          children: [
            Expanded(child: Center(child: preview)),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}


//////////////////////////////////////////////////////
//              OUTILS COMMUNS                      //
//////////////////////////////////////////////////////

/// Fait choisir une image sur l'ordinateur et la convertit en PNG, réduit si
/// l'image est très grande (voir kUserGraphismMaxSide).
/// Retourne null si annulé ou illisible (message affiché).
Future<({Uint8List png, String path})?> _pickImageAsPng(BuildContext context) async {
  final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  final Uint8List bytes = await File(file.path).readAsBytes();
  // Conversion (et décodage) dans un isolate : l'écran ne se fige pas
  final Uint8List? png = await Isolate.run(() => toPng(bytes, kUserGraphismMaxSide));
  if (png == null) {
    if (context.mounted) _showError(context, "Impossible de lire l'image choisie.");
    return null;
  }
  return (png: png, path: file.path);
}

/// Zoome [png] autour de son centre (voir zoomOnCanvas), dans un isolate.
/// Fonction À PART exprès : une fonction lancée dans un isolate emporte
/// tout ce qui l'entoure. Écrite dans la fenêtre de création, elle
/// emportait la fenêtre elle-même, impossible à envoyer (erreur « object
/// is unsendable »). Ici, elle n'emporte que l'image et le zoom.
Future<Uint8List?> _zoomInIsolate(Uint8List png, double zoom) =>
    Isolate.run(() => zoomOnCanvas(png, zoom));

/// Petit message d'erreur en bas de l'écran.
void _showError(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
}

/// Une ligne de choix (icône + texte) dans une petite fenêtre.
Future<T?> _choose<T>(BuildContext context, String title,
    List<({T value, IconData icon, String label})> choices) {
  return showDialog<T>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final choice in choices)
            MenuRow(
              icon: choice.icon,
              label: choice.label,
              onTap: () => Navigator.pop(dialogContext, choice.value),
            ),
        ],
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
//            CRÉATION D'UN DESIGN D'ICÔNE          //
//////////////////////////////////////////////////////

/// Les façons de créer un design d'icône.
enum _IconMode {
  /// Icône complète : toutes les couches sont importées.
  full,
  /// Dossier : des photos découpées dans la forme de folder_background,
  /// posées sur folder_default.
  /// Fiche : des photos découpées dans la forme de sheet_default_1,
  /// posées sur sheet_default_1, avec sheet_default_2 (le cadre)
  /// par-dessus.
  /// Note : des photos découpées dans la forme de note/crop_shape.png,
  /// posées sur note_default_1 à 3.
  /// Carte : un globe, découpé en rond dans la forme de map_fond.png, posé
  /// sur map_default (le pied) et sur map_fond (le fond, qu'on peut rendre
  /// transparent dans les couleurs).
  photoInShape,
  /// Rubrique : nouveau sceau, sur le rouleau et le ruban
  /// (`rubric_sceau_<nom>.png`).
  seal,
  /// Rubrique : image recadrée en rond, dans le disque à l'intérieur du
  /// rond gris du sceau par défaut (`rubric_sceau_<nom>_2.png`).
  roundOnSeal,
}

/// Le mode découpe-t-il chaque image importée dans une forme ?
bool _cropsInShape(_IconMode mode) =>
    mode == _IconMode.photoInShape || mode == _IconMode.roundOnSeal;

/// Ouvre la création d'un design d'icône pour [kind] (dossier, note,
/// fiche, rubrique, carte, pin) : choix de la façon de faire (si plusieurs), puis la fenêtre des
/// couches. Retourne le nom du design créé, ou null si annulé.
Future<String?> showIconCreator(BuildContext context, ObjectKind kind) async {
  // Pins : pas d'icône de base, toujours une icône complète
  _IconMode? mode = _IconMode.full;
  if (kind == ObjectKind.folder) {
    mode = await _choose<_IconMode>(context, 'Nouveau design de dossier', const [
      (value: _IconMode.full, icon: Icons.layers, label: 'Nouvelle icône complète'),
      (value: _IconMode.photoInShape, icon: Icons.photo, label: 'Image dans la forme du dossier'),
    ]);
  } else if (kind == ObjectKind.note) {
    mode = await _choose<_IconMode>(context, 'Nouveau design de note', const [
      (value: _IconMode.full, icon: Icons.layers, label: 'Nouvelle icône complète'),
      (value: _IconMode.photoInShape, icon: Icons.photo, label: 'Image dans la forme de la note'),
    ]);
  } else if (kind == ObjectKind.sheet) {
    mode = await _choose<_IconMode>(context, 'Nouveau design de fiche', const [
      (value: _IconMode.full, icon: Icons.layers, label: 'Nouvelle icône complète'),
      (value: _IconMode.photoInShape, icon: Icons.photo, label: 'Image dans la forme de la fiche'),
    ]);
  } else if (kind == ObjectKind.rubric) {
    mode = await _choose<_IconMode>(context, 'Nouveau design de rubrique', const [
      (value: _IconMode.full, icon: Icons.layers, label: 'Nouvelle icône complète'),
      (value: _IconMode.seal, icon: Icons.verified, label: 'Nouveau sceau (rouleau et ruban gardés)'),
      (value: _IconMode.roundOnSeal, icon: Icons.circle_outlined, label: 'Motif rond sur le sceau par défaut'),
    ]);
  } else if (kind == ObjectKind.map) {
    mode = await _choose<_IconMode>(context, 'Nouveau design de carte', const [
      (value: _IconMode.full, icon: Icons.layers, label: 'Nouvelle icône complète'),
      (value: _IconMode.photoInShape, icon: Icons.public, label: 'Globe sur le pied (image en rond)'),
    ]);
  }
  if (mode == null || !context.mounted) return null;
  final _IconMode chosen = mode;

  // Dossier / note / fiche, image dans la forme ; carte, globe ; rubrique,
  // motif rond : la photo est d'abord recadrée
  List<_EditLayer> firstLayers = const [];
  if (_cropsInShape(chosen)) {
    final _EditLayer? photo = await _photoInShape(context, kind);
    if (photo == null || !context.mounted) return null;
    firstLayers = [photo];
  }

  return showDialog<String>(
    context: context,
    barrierDismissible: false, // un clic à côté ne perd pas le travail
    builder: (_) => _IconCreatorDialog(kind: kind, mode: chosen, initialLayers: firstLayers),
  );
}

/// Une couche en cours de création : son image (PNG) et si elle se
/// colorie.
class _EditLayer {
  final Uint8List png;
  bool colorable;

  _EditLayer(this.png, {this.colorable = true});
}

/// Photo recadrée puis découpée dans la forme de l'objet (même recadrage
/// que pour les zones photo), posée à sa place dans une image de la
/// taille de l'icône. Null si annulé.
/// La forme :
/// - dossier : folder_background.png ;
/// - fiche : sheet_default_1.png (la carte pleine) ;
/// - note : note/crop_shape.png (la couverture du livre) ;
/// - carte : map/map_fond.png (le rond du globe) ;
/// - rubrique : le disque dans le rond gris de rubric_sceau_default.png
///   (trouvé dans l'image, voir sealDiscBox).
Future<_EditLayer?> _photoInShape(BuildContext context, ObjectKind kind) async {
  final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null || !context.mounted) return null;

  final String shapeAsset = switch (kind) {
    ObjectKind.sheet => '${IconCatalog.folder}/sheet/sheet_default_1.png',
    ObjectKind.note => '${IconCatalog.folder}/note/crop_shape.png',
    ObjectKind.rubric => IconCatalog.rubricDefaultSeal,
    ObjectKind.map => IconCatalog.mapGlobeShape,
    _ => '${IconCatalog.folder}/folder/folder_background.png',
  };
  final Uint8List shapePng = (await rootBundle.load(shapeAsset)).buffer.asUint8List();
  final bool onSeal = kind == ObjectKind.rubric;
  final ShapeBox? box = await Isolate.run(() => onSeal ? sealDiscBox(shapePng) : shapeBox(shapePng));
  if (box == null) {
    if (context.mounted) _showError(context, 'Forme introuvable dans $shapeAsset.');
    return null;
  }
  if (!context.mounted) return null;

  // Recadrage dans la forme (taille de la partie visible de la forme)
  final CropArea? crop = await BackgroundCropDialog.show(
    context,
    imagePath: file.path,
    targetWidth: box.width,
    targetHeight: box.height,
    title: "Recadrer l'image",
    shapeMask: box.trimmed,
  );
  if (crop == null) return null;

  final Uint8List bytes = await File(file.path).readAsBytes();
  final Uint8List? png = await Isolate.run(() => photoInShape(bytes, crop, box));
  if (png == null) {
    if (context.mounted) _showError(context, "Impossible de lire l'image choisie.");
    return null;
  }
  // Une photo garde ses couleurs : pas coloriable par défaut. Sauf le
  // motif rond des rubriques : coloriable par défaut (case modifiable).
  return _EditLayer(png, colorable: kind == ObjectKind.rubric);
}

/// La fenêtre des couches : liste des couches (fond en haut), case
/// « coloriable », flèches pour changer l'ordre, grand aperçu en gris,
/// nom du design. « Créer » enregistre les images (voir UserGraphism).
class _IconCreatorDialog extends StatefulWidget {
  final ObjectKind kind;
  final _IconMode mode;
  final List<_EditLayer> initialLayers;

  const _IconCreatorDialog({required this.kind, required this.mode, required this.initialLayers});

  @override
  State<_IconCreatorDialog> createState() => _IconCreatorDialogState();
}

class _IconCreatorDialogState extends State<_IconCreatorDialog> {
  late final List<_EditLayer> _layers = [...widget.initialLayers];
  final TextEditingController _nameController = TextEditingController();
  String? _error;
  bool _saving = false;
  // Anti double-clic : « Créer » bloqué 0,5 s après un clic (voir ClickCooldown)
  final ClickCooldown _cooldown = ClickCooldown();

  /// Zoom de l'icône complète (« à partir de rien ») : 1 = images telles
  /// quelles ; 0,5 = le dessin occupe la moitié du carré ; 1,5 = agrandi
  /// (bords coupés). Le MÊME pour toutes les couches (zoom global), et
  /// appliqué aux images enregistrées.
  double _zoom = 1;
  static const double _minZoom = 0.25;
  static const double _maxZoom = 1.5;

  /// Le curseur de zoom est proposé seulement pour une icône complète.
  bool get _canZoom => widget.mode == _IconMode.full;

  @override
  void dispose() {
    _nameController.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  /// Sceau et motif rond : une seule image.
  bool get _singleLayer =>
      widget.mode == _IconMode.seal || widget.mode == _IconMode.roundOnSeal;

  /// Les couches par défaut de la fiche (sheet_default_1, _2, _3).
  List<IconLayer> get _sheetDefaults => IconCatalog.layers(ObjectKind.sheet, 'default');

  /// Les couches de l'appli posées SOUS les nouvelles (aperçu seulement) :
  /// - dossier, image dans la forme : folder_default ;
  /// - fiche, image dans la forme : sheet_default_1 ;
  /// - note, image dans la forme : note_default_1 à 3 ;
  /// - carte, globe : map_default (le pied) et map_fond (le fond) ;
  /// - rubrique, sceau : rouleau + ruban ;
  /// - rubrique, motif rond : rouleau + ruban + sceau par défaut.
  List<IconLayer> get _baseLayers {
    IconLayer asset(String path) => (path: path, colorable: true);
    return switch (widget.mode) {
      _IconMode.photoInShape when widget.kind == ObjectKind.sheet =>
        _sheetDefaults.take(1).toList(),
      _IconMode.photoInShape when widget.kind == ObjectKind.note =>
        IconCatalog.layers(ObjectKind.note, 'default').take(3).toList(),
      // (La 1re couche seulement : le pied, sans l'éventuel globe par défaut)
      _IconMode.photoInShape when widget.kind == ObjectKind.map =>
        [
          ...IconCatalog.layers(ObjectKind.map, 'default').take(1),
          asset(IconCatalog.mapGlobeShape), // le fond, sous tous les globes
        ],
      _IconMode.photoInShape => IconCatalog.layers(ObjectKind.folder, 'default'),
      _IconMode.seal => [asset(IconCatalog.rubricScroll), asset(IconCatalog.rubricRibbon)],
      _IconMode.roundOnSeal => [
          asset(IconCatalog.rubricScroll),
          asset(IconCatalog.rubricRibbon),
          ...IconCatalog.layers(ObjectKind.rubric, 'default'),
        ],
      _IconMode.full => const [],
    };
  }

  /// Les couches de l'appli posées PAR-DESSUS les nouvelles (aperçu
  /// seulement) : fiche, image dans la forme → sheet_default_2 (le cadre).
  List<IconLayer> get _topLayers =>
      widget.mode == _IconMode.photoInShape && widget.kind == ObjectKind.sheet
          ? _sheetDefaults.skip(1).take(1).toList()
          : const [];

  /// « Ajouter une couche » (ou « Importer une image ») : image choisie,
  /// convertie en PNG.
  /// Dossier / fiche, image dans la forme ; rubrique, motif rond : CHAQUE
  /// image passe aussi par le recadrage et est découpée dans la forme.
  Future<void> _addLayer() async {
    if (_cropsInShape(widget.mode)) {
      final _EditLayer? photo = await _photoInShape(context, widget.kind);
      if (photo == null || !mounted) return; // annulé
      setState(() => _layers.add(photo));
      return;
    }
    final picked = await _pickImageAsPng(context);
    if (picked == null || !mounted) return;
    setState(() => _layers.add(_EditLayer(picked.png)));
  }

  /// Échange la couche [index] avec sa voisine ([step] = -1 : vers le
  /// fond, +1 : vers l'avant).
  void _move(int index, int step) {
    final int other = index + step;
    if (other < 0 || other >= _layers.length) return;
    setState(() {
      final _EditLayer layer = _layers.removeAt(index);
      _layers.insert(other, layer);
    });
  }

  /// « Créer » : vérifie le nom puis enregistre les images.
  Future<void> _save() async {
    final String name = UserGraphism.cleanName(_nameController.text);
    final String? problem = UserGraphism.checkName(name, IconCatalog.designs(widget.kind),
        rubric: widget.kind == ObjectKind.rubric);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    if (_layers.isEmpty) {
      setState(() => _error = 'Ajoute au moins une image.');
      return;
    }
    setState(() => _saving = true);
    try {
      // Zoom (icône complète) : chaque image est réduite / agrandie
      // pareil autour de son centre (dans un isolate : l'écran ne se fige
      // pas)
      final double zoom = _canZoom ? _zoom : 1;
      final List<NewLayer> layers = [];
      for (final _EditLayer layer in _layers) {
        Uint8List png = layer.png;
        if (zoom != 1) {
          final Uint8List? zoomed = await _zoomInIsolate(png, zoom);
          if (zoomed == null) throw Exception("Impossible de lire l'image.");
          png = zoomed;
        }
        layers.add((png: png, colorable: layer.colorable));
      }
      switch (widget.mode) {
        case _IconMode.full:
          await UserGraphism.saveLayeredDesign(widget.kind, name, layers);
        case _IconMode.photoInShape when widget.kind == ObjectKind.note:
          // Note : note_<nom>_#4.png… (note_default_1 à 3 dessous)
          await UserGraphism.saveLayeredDesign(widget.kind, name, layers, noteInShape: true);
        case _IconMode.photoInShape when widget.kind == ObjectKind.sheet:
          // Fiche : sheet_<nom>_#2.png… ; la dernière en « _end » (cadre
          // sheet_default_2 par-dessus)
          await UserGraphism.saveLayeredDesign(widget.kind, name, layers, sheetInFrame: true);
        case _IconMode.photoInShape when widget.kind == ObjectKind.map:
          // Carte : map_<nom>_#2.png… (map_default, le pied, dessous)
          await UserGraphism.saveLayeredDesign(widget.kind, name, layers, globeOnStand: true);
        case _IconMode.photoInShape:
          // Posées sur folder_default : folder_<nom>_d#2.png…
          await UserGraphism.saveLayeredDesign(widget.kind, name, layers, onDefault: true);
        case _IconMode.seal:
          // rubric_sceau_<nom>.png (ou _#)
          await UserGraphism.saveSeal(name, layers.first);
        case _IconMode.roundOnSeal:
          // Le motif, déjà découpé dans le disque et posé à sa place :
          // rubric_sceau_<nom>_2.png, sur rubric_sceau_default
          await UserGraphism.saveLayeredDesign(widget.kind, name, layers, onDefaultSeal: true);
      }
      if (mounted) Navigator.pop(context, name);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = errorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Nouveau design'),
      content: SizedBox(
        width: 640,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── À gauche : les couches ──
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Pour qu\'une couche se colorie, son image doit être en BLANC '
                    'et nuances de GRIS : le blanc prend exactement la couleur '
                    'choisie, les gris des nuances plus foncées.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  // Fond en haut de la liste, devant en bas
                  for (int i = 0; i < _layers.length; i++) _buildLayerRow(i),
                  if (!_singleLayer || _layers.isEmpty)
                    TextButton.icon(
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(_layers.isEmpty ? 'Importer une image' : 'Ajouter une couche'),
                      onPressed: _saving ? null : _addLayer,
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Nom du design'),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: TextStyle(color: MenuLook.theme(context).colorScheme.error)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            // ── À droite : le grand aperçu (+ zoom pour une icône
            //    complète) ──
            SizedBox(
              width: 220,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildPreview(220),
                  if (_canZoom) ...[
                    const SizedBox(height: 8),
                    Text('Taille : ${(_zoom * 100).round()} %'),
                    // Curseur : dézoomer à gauche, zoomer à droite ;
                    // toutes les couches en même temps
                    Slider(
                      value: _zoom,
                      min: _minZoom,
                      max: _maxZoom,
                      divisions: ((_maxZoom - _minZoom) * 20).round(), // pas de 5 %
                      label: '${(_zoom * 100).round()} %',
                      onChanged: _saving ? null : (value) => setState(() => _zoom = value),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        // Grisé pendant l'enregistrement OU le blocage anti double-clic
        ListenableBuilder(
          listenable: _cooldown,
          builder: (context, _) => FilledButton(
            onPressed: _saving || _cooldown.isBlocked
                ? null
                : () => _cooldown.run(_save),
            child: const Text('Créer'),
          ),
        ),
      ],
    );
  }

  /// Une ligne de couche : miniature, numéro, « coloriable », flèches,
  /// suppression.
  Widget _buildLayerRow(int index) {
    final _EditLayer layer = _layers[index];
    final String place = index == 0 ? ' (fond)' : (index == _layers.length - 1 ? ' (devant)' : '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox.square(dimension: 40, child: Image.memory(layer.png, fit: BoxFit.contain)),
          const SizedBox(width: 6),
          Expanded(child: Text('Couche ${index + 1}$place')),
          Checkbox(
            value: layer.colorable,
            onChanged: (value) => setState(() => layer.colorable = value ?? true),
          ),
          const Text('Coloriable'),
          IconButton(
            tooltip: 'Vers le fond',
            icon: const Icon(Icons.arrow_upward, size: 18),
            onPressed: index > 0 ? () => _move(index, -1) : null,
          ),
          IconButton(
            tooltip: "Vers l'avant",
            icon: const Icon(Icons.arrow_downward, size: 18),
            onPressed: index < _layers.length - 1 ? () => _move(index, 1) : null,
          ),
          IconButton(
            tooltip: 'Retirer',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _layers.removeAt(index)),
          ),
        ],
      ),
    );
  }

  /// Grand aperçu : les couches de base, les nouvelles, puis celles du
  /// dessus (cadre des fiches), superposées ; les couches coloriables en
  /// dégradé de gris (comme une nouvelle icône), les autres telles
  /// quelles.
  /// Le carré bordé = la place que prend une icône dans les menus et les
  /// grilles : on voit la taille qu'aura le dessin. Icône complète : les
  /// nouvelles couches sont zoomées ([_zoom]) autour du centre, ce qui
  /// dépasse du carré est coupé (comme dans l'image enregistrée).
  Widget _buildPreview(double size) {
    final List<IconLayer> base = _baseLayers;
    final List<IconLayer> top = _topLayers;
    final int colorable = base.where((l) => l.colorable).length +
        _layers.where((l) => l.colorable).length +
        top.where((l) => l.colorable).length;

    /// Une couche de l'appli (ou d'un fichier) dans l'aperçu.
    ImageProvider imageOf(IconLayer layer) => UserGraphism.isUserFile(layer.path)
        ? Image.file(File(layer.path)).image
        : AssetImage(layer.path);
    // Couleurs par défaut du thème actif (blanc, marbre sombre, puis
    // dégradé), comme une nouvelle icône. Carte : ses propres couleurs
    // (un globe a toujours le pied et le fond rond, une icône complète ni
    // l'un ni l'autre)
    final bool globe = widget.mode == _IconMode.photoInShape;
    final List<int> defaults = widget.kind == ObjectKind.map
        ? defaultMapColors(colorable, hasStand: globe, hasBack: globe)
        : defaultIconColors(colorable);
    int next = 0; // prochaine couleur à utiliser

    int? tint(bool isColorable) => isColorable ? defaults[next++] : null;

    // Zoom des nouvelles couches (1 = pas de zoom)
    final double zoom = _canZoom ? _zoom : 1;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: MenuLook.theme(context).dividerColor, width: 2),
      ),
      // Ce qui dépasse du carré (zoom > 100 %) est coupé
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          for (final IconLayer layer in base)
            Positioned.fill(child: _previewImage(imageOf(layer), tint(layer.colorable))),
          for (final _EditLayer layer in _layers)
            Positioned.fill(
              // (Motif rond : déjà à sa place dans une image de la taille
              // du sceau, rien à ajuster)
              child: Transform.scale(
                scale: zoom, // autour du centre
                child: _previewImage(MemoryImage(layer.png), tint(layer.colorable)),
              ),
            ),
          // Par-dessus tout (fiche dans la forme : le cadre)
          for (final IconLayer layer in top)
            Positioned.fill(child: _previewImage(imageOf(layer), tint(layer.colorable))),
        ],
      ),
    );
  }

  /// Une image de l'aperçu, coloriée par multiplication si [tint] (ARGB).
  /// [tint] peut être une TEXTURE (marbre, doré : voir IconTextures) :
  /// l'image est alors peinte avec la texture, comme dans les icônes.
  Widget _previewImage(ImageProvider image, int? tint) {
    final IconTexture? texture = tint == null ? null : IconTextures.of(tint);

    // Texture chargée : l'image sans couleur, puis la texture posée
    // dessus par multiplication
    if (texture != null && IconTextures.isLoaded(texture)) {
      return ShaderMask(
        blendMode: BlendMode.modulate,
        shaderCallback: (bounds) => IconTextures.shaderFor(texture, bounds)!,
        child: Image(image: image, fit: BoxFit.contain, errorBuilder: imageNotFoundBuilder),
      );
    }

    // Couleur unie (texture pas chargée : sa couleur unie la plus proche)
    final int? plain = texture?.plain ?? tint;
    return Image(
      image: image,
      fit: BoxFit.contain,
      color: plain == null ? null : Color(plain),
      colorBlendMode: plain == null ? null : BlendMode.modulate,
      // Image introuvable : image « introuvable » (pas coloriée)
      errorBuilder: imageNotFoundBuilder,
    );
  }
}


//////////////////////////////////////////////////////
//                CRÉATION D'UNE JAUGE              //
//////////////////////////////////////////////////////

/// Fenêtre de création d'une jauge : nom, image VIDE et image PLEINE
/// (obligatoires), BORD (facultatif). Retourne l'ID de la jauge créée, ou
/// null si annulé.
Future<String?> showRatingCreator(BuildContext context) =>
    showDialog<String>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas le travail
      builder: (_) => const _RatingCreatorDialog(),
    );

class _RatingCreatorDialog extends StatefulWidget {
  const _RatingCreatorDialog();

  @override
  State<_RatingCreatorDialog> createState() => _RatingCreatorDialogState();
}

class _RatingCreatorDialogState extends State<_RatingCreatorDialog> {
  final TextEditingController _nameController = TextEditingController();
  Uint8List? _empty;
  Uint8List? _full;
  Uint8List? _line;
  String? _error;
  bool _saving = false;
  // Anti double-clic : « Créer » bloqué 0,5 s après un clic (voir ClickCooldown)
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void dispose() {
    _nameController.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String display = _nameController.text.trim();
    final String fileName = UserGraphism.cleanName(display);
    // Noms déjà pris : ceux de toutes les jauges
    final List<Rating> ratings = await RatingService().getAllRatings();
    final String? problem =
        UserGraphism.checkName(fileName, ratings.map((r) => UserGraphism.cleanName(r.name)));
    if (problem != null || _empty == null || _full == null) {
      setState(() => _error = problem ?? 'Les images vide et pleine sont obligatoires.');
      return;
    }
    setState(() => _saving = true);
    try {
      final String id = await UserGraphism.saveRating(
          displayName: display, fileName: fileName, empty: _empty!, full: _full!, line: _line);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = errorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Nouvelle jauge'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Nom de la jauge'),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 12),
            const Text(
              'Avec un bord, la jauge se colorie comme celles de l\'appli : '
              'les images doivent alors être en blanc et nuances de gris.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _imageChoice('Vide *', _empty, (png) => _empty = png)),
                const SizedBox(width: 8),
                Expanded(child: _imageChoice('Pleine *', _full, (png) => _full = png)),
                const SizedBox(width: 8),
                Expanded(child: _imageChoice('Bord', _line, (png) => _line = png)),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: MenuLook.theme(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        // Grisé pendant l'enregistrement OU le blocage anti double-clic
        ListenableBuilder(
          listenable: _cooldown,
          builder: (context, _) => FilledButton(
            onPressed: _saving || _cooldown.isBlocked
                ? null
                : () => _cooldown.run(_save),
            child: const Text('Créer'),
          ),
        ),
      ],
    );
  }

  /// Aperçu d'une image (ou cadre vide) + bouton pour la choisir.
  Widget _imageChoice(String label, Uint8List? png, void Function(Uint8List) onPicked) {
    return Column(
      children: [
        Container(
          height: 80,
          width: double.infinity,
          decoration: BoxDecoration(
            border: Border.all(color: MenuLook.theme(context).dividerColor),
          ),
          child: png == null
              ? const Icon(Icons.image_outlined)
              : Image.memory(png, fit: BoxFit.contain),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: () async {
            final picked = await _pickImageAsPng(context);
            if (picked != null && mounted) {
              setState(() {
                onPicked(picked.png);
                _error = null;
              });
            }
          },
          child: Text(label),
        ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//        CRÉATION D'UNE FORME DE ZONE PHOTO        //
//////////////////////////////////////////////////////

/// Aperçu d'une forme de l'utilisateur dans la liste : la forme en gris
/// avec l'icône photo (EmptyPhotoShape), 70 px de haut, largeur selon
/// ses proportions.
class _ShapePreview extends StatelessWidget {
  final String path;

  const _ShapePreview({required this.path});

  static const double _height = 70;

  @override
  Widget build(BuildContext context) {
    // ShapeCatalog : la forme recadrée sur sa partie visible
    return FutureBuilder<ShapeInfo>(
      future: ShapeCatalog.load(path),
      builder: (context, snapshot) {
        // Fichier introuvable ou illisible : image « introuvable »
        if (snapshot.hasError) return const ImageNotFound(height: _height);
        final ShapeInfo? shape = snapshot.data;
        // Pas encore chargée : un carré vide de la même hauteur
        if (shape == null) return const SizedBox.square(dimension: _height);
        return SizedBox(
          height: _height,
          width: _height * shape.aspectRatio,
          child: EmptyPhotoShape(image: MemoryImage(shape.bytes)),
        );
      },
    );
  }
}

/// Fenêtre de création d'une forme : un PNG (forme opaque sur fond
/// transparent) et un nom. Retourne le chemin de la forme, ou null si
/// annulé. L'aperçu montre la forme comme elle sera : grise, avec
/// l'icône photo (elle est enregistrée en gris, voir saveShape).
Future<String?> showShapeCreator(BuildContext context) =>
    showDialog<String>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas le travail
      builder: (_) => const _ShapeCreatorDialog(),
    );

class _ShapeCreatorDialog extends StatefulWidget {
  const _ShapeCreatorDialog();

  @override
  State<_ShapeCreatorDialog> createState() => _ShapeCreatorDialogState();
}

class _ShapeCreatorDialogState extends State<_ShapeCreatorDialog> {
  final TextEditingController _nameController = TextEditingController();
  // Le PNG choisi, tel quel (c'est lui qui est enregistré, en gris)
  Uint8List? _png;
  // Pour l'aperçu : le PNG recadré sur la forme et ses proportions
  Uint8List? _previewPng;
  double _previewRatio = 1;
  String? _error;
  bool _saving = false;
  // Anti double-clic : « Créer » bloqué 0,5 s après un clic (voir ClickCooldown)
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void dispose() {
    _nameController.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  /// Choix du PNG (seulement un PNG : la transparence fait la forme).
  /// Le nom du fichier est proposé comme nom de la forme.
  Future<void> _pick() async {
    final XFile? file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    if (!file.path.toLowerCase().endsWith('.png')) {
      setState(() => _error = 'Il faut une image PNG (forme sur fond transparent).');
      return;
    }
    final Uint8List bytes = await File(file.path).readAsBytes();
    // Recadrage pour l'aperçu (comme dans les templates : sans marges)
    final (Uint8List trimmed, double ratio) = await ShapeCatalog.trim(bytes);
    if (!mounted) return;
    setState(() {
      _png = bytes;
      _previewPng = trimmed;
      _previewRatio = ratio;
      _error = null;
      if (_nameController.text.isEmpty) _nameController.text = ShapeCatalog.nameOf(file.path);
    });
  }

  Future<void> _save() async {
    final String name = UserGraphism.cleanName(_nameController.text);
    final List<String> shapes = await ShapeCatalog.listShapePaths();
    final String? problem = UserGraphism.checkName(name, shapes.map(ShapeCatalog.nameOf));
    if (problem != null || _png == null) {
      setState(() => _error = problem ?? 'Choisis une image PNG.');
      return;
    }
    setState(() => _saving = true);
    final String path = await UserGraphism.saveShape(name, _png!);
    if (mounted) Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Nouvelle forme'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: MenuLook.theme(context).dividerColor),
              ),
              child: _previewPng == null
                  ? const Icon(Icons.image_outlined)
                  // La forme en gris + icône photo, centrée, sans être
                  // déformée (AspectRatio garde ses proportions)
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _previewRatio,
                          child: EmptyPhotoShape(image: MemoryImage(_previewPng!)),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 6),
            OutlinedButton(onPressed: _pick, child: const Text('Choisir un PNG')),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Nom de la forme'),
              onChanged: (_) => setState(() => _error = null),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: MenuLook.theme(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        // Grisé pendant l'enregistrement OU le blocage anti double-clic
        ListenableBuilder(
          listenable: _cooldown,
          builder: (context, _) => FilledButton(
            onPressed: _saving || _cooldown.isBlocked
                ? null
                : () => _cooldown.run(_save),
            child: const Text('Créer'),
          ),
        ),
      ],
    );
  }
}
