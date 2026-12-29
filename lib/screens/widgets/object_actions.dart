import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/services/chronology_import.dart';
import 'package:mythopolis/services/export_service.dart';
import 'package:mythopolis/services/import_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/rubric_date_service.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/services/dictionary_service.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/providers/rubric_provider.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/providers/folder_provider.dart';
import 'package:mythopolis/providers/map_provider.dart';
import 'package:mythopolis/providers/note_provider.dart';
import 'package:mythopolis/providers/sheet_provider.dart';
import 'package:mythopolis/providers/sheet_template_provider.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/object_menu.dart';
import 'package:mythopolis/screens/widgets/pick_image.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/scene_timelines_dialog.dart';
import 'package:mythopolis/screens/widgets/timeline_dialog.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/providers/scene_provider.dart';
import 'package:mythopolis/services/scene_field_service.dart';
import 'package:mythopolis/services/scene_participant_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//          MENU DU CLIC DROIT D'UN OBJET           //
//////////////////////////////////////////////////////

// Les actions du clic droit sur un dossier, une note, une fiche, une carte
// ou une template, au même endroit pour l'accueil, les dossiers et les
// résultats de la recherche.

/// Ouvre le menu du clic droit de [item] (voir showObjectMenu), à côté de
/// son icône [iconRect]. [onChanged] est appelé après chaque action
/// terminée et chaque changement d'apparence (ex. pour recharger les
/// résultats d'une recherche).
///
/// Actions selon le type :
/// - dossier : Renommer, Déplacer, Supprimer ;
/// - note, fiche, rubrique, carte, scène : Renommer, Déplacer, Dupliquer,
///   Supprimer (et, pour une scène : Changer de frises) ;
/// - template (de fiche ou de rubrique) : Renommer, Dupliquer, Supprimer
///   (pas rangée en dossier).
Future<void> showItemMenu(
  BuildContext context,
  Object item,
  Rect iconRect, {
  VoidCallback? onChanged,
}) {
  /// Lance une action, puis prévient l'écran quand elle est finie.
  VoidCallback run(Future<void> Function() action) => () async {
        await action();
        onChanged?.call();
      };

  final List<MenuAction> actions = switch (item) {
    final Folder f => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameFolder(context, f))),
        (icon: Icons.drive_file_move, label: 'Déplacer', onTap: run(() => _moveFolder(context, f))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteFolder(context, f))),
      ],
    final Note n => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameNote(context, n))),
        (icon: Icons.drive_file_move, label: 'Déplacer', onTap: run(() => _moveNote(context, n))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateNote(context, n))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteNote(context, n))),
      ],
    final Sheet s => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameSheet(context, s))),
        (icon: Icons.drive_file_move, label: 'Déplacer', onTap: run(() => _moveSheet(context, s))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateSheet(context, s))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteSheet(context, s))),
      ],
    final Rubric r => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameRubric(context, r))),
        (icon: Icons.drive_file_move, label: 'Déplacer', onTap: run(() => _moveRubric(context, r))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateRubric(context, r))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteRubric(context, r))),
      ],
    final MapModel m => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameMap(context, m))),
        (icon: Icons.drive_file_move, label: 'Déplacer', onTap: run(() => _moveMap(context, m))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateMap(context, m))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteMap(context, m))),
      ],
    final Scene s => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameScene(context, s))),
        (icon: Icons.drive_file_move, label: 'Déplacer', onTap: run(() => _moveScene(context, s))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateScene(context, s))),
        (
          icon: timelineIcon,
          label: 'Changer de frises',
          onTap: run(() => _tryOrShow(context, () => showSceneTimelines(context, s))),
        ),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteScene(context, s))),
      ],
    final SheetTemplate t => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameTemplate(context, t))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateTemplate(context, t))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteTemplate(context, t))),
      ],
    final RubricTemplate t => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameRubricTemplate(context, t))),
        (icon: Icons.copy, label: 'Dupliquer', onTap: run(() => _duplicateRubricTemplate(context, t))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteRubricTemplate(context, t))),
      ],
    // Dictionnaire : pas rangé en dossier (onglet de l'accueil)
    final Dictionary d => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameDictionary(context, d))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteDictionary(context, d))),
      ],
    // Calendrier : pareil
    final Calendar c => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameCalendar(context, c))),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteCalendar(context, c))),
      ],
    // Frise : pareil, avec son calendrier en plus
    final Timeline t => [
        (icon: Icons.edit, label: 'Renommer', onTap: run(() => _renameTimeline(context, t))),
        (
          icon: calendarIcon,
          label: 'Changer de calendrier',
          onTap: run(() => TimelineDialog.show(context, timeline: t)),
        ),
        (icon: Icons.delete, label: 'Supprimer', onTap: run(() => _deleteTimeline(context, t))),
      ],
    _ => <MenuAction>[],
  };

  // « Exporter » : à part, tout en bas du menu (après un trait doré)
  final ({String id, String name})? target = switch (item) {
    final Folder f => (id: f.id, name: f.name),
    final Note n => (id: n.id, name: n.name),
    final Sheet s => (id: s.id, name: s.name),
    final Rubric r => (id: r.id, name: r.name),
    final MapModel m => (id: m.id, name: m.name),
    final SheetTemplate t => (id: t.id, name: t.name),
    final RubricTemplate t => (id: t.id, name: t.name),
    final Dictionary d => (id: d.id, name: d.name),
    final Scene s => (id: s.id, name: s.name),
    final Calendar c => (id: c.id, name: c.name),
    final Timeline t => (id: t.id, name: t.name),
    _ => null,
  };
  final List<MenuAction> bottomActions = [
    if (target != null)
      (
        icon: Icons.ios_share,
        label: 'Exporter',
        onTap: run(() => _exportItem(context, target.id, target.name)),
      ),
  ];

  /// Enregistre une nouvelle apparence de l'icône (couleurs, design).
  Future<void> saveStyle(IconStyle style) async {
    switch (item) {
      case final Folder f:
        await context.read<FolderProvider>().setIconStyle(f, style);
      case final Note n:
        await context.read<NoteProvider>().setIconStyle(n, style);
      case final Sheet s:
        await context.read<SheetProvider>().setIconStyle(s, style);
      case final Rubric r:
        await context.read<RubricProvider>().setIconStyle(r, style);
      case final MapModel m:
        // Carte : une seule couleur, celle de la boussole
        await context.read<MapProvider>().setIconStyle(m, style);
      case final Scene s:
        // Scène : une seule couleur, pour l'icône et la frise
        await context.read<SceneProvider>().setColor(s, style.colors.first);
      case final SheetTemplate t:
        // Template : une seule couleur, celle du canva
        await context.read<SheetTemplateProvider>().setCanvasColor(t.id, style.colors.first);
      case final RubricTemplate t:
        // Template de rubrique : la couleur du timbre et l'icône au centre
        await context.read<RubricTemplateProvider>().setIconStyle(t.id, style);
      case final Dictionary d:
        // Dictionnaire : une seule couleur, celle de la plume
        await DictionaryService().setColor(d.id, style.colors.first);
      case final Calendar c:
        // Calendrier : une seule couleur, celle de l'icône
        await CalendarService().setColor(c.id, style.colors.first);
      case final Timeline t:
        // Frise : une seule couleur, la sienne
        await TimelineService().setColor(t.id, style.colors.first);
    }
    onChanged?.call();
  }

  // (Les notes ont maintenant leur icône dessinée : même menu que les
  // autres objets, avec couleurs et design)
  return showObjectMenu(
    context,
    iconRect: iconRect,
    actions: actions,
    bottomActions: bottomActions,
    kind: kindOf(item),
    style: styleOf(item),
    onStyleChanged: saveStyle,
    // Scène : son image personnelle, dans l'icône et sur la frise
    image: item is Scene
        ? (
            path: item.timelineImagePath,
            pick: () => _pickSceneImage(context, item, onChanged),
            remove: () async {
              await context.read<SceneProvider>().removeImage(item);
              onChanged?.call();
            },
          )
        : null,
    // … et son icône, dans les calendriers et sur la frise
    onPickIcon: item is Scene ? () => _pickSceneIcon(context, item.id, onChanged) : null,
  );
}

/// Choisit et enregistre l'icône de la scène [id]. (Elle est relue : sa
/// couleur a pu changer depuis que le menu est ouvert.)
Future<void> _pickSceneIcon(BuildContext context, String id, VoidCallback? onChanged) async {
  final Scene scene = await SceneService().loadScene(id);
  if (!context.mounted) return;
  final picked = await showSceneIconPicker(context, scene);
  if (picked == null || !context.mounted) return; // annulé
  await context.read<SceneProvider>().setIcon(scene, picked.icon);
  onChanged?.call();
}

/// Choisit et enregistre l'image de [scene]. Retourne son chemin (null :
/// annulé, ou image illisible : un message le dit).
Future<String?> _pickSceneImage(
    BuildContext context, Scene scene, VoidCallback? onChanged) async {
  final picked = await pickSceneImage(context);
  if (picked == null || !context.mounted) return null;
  String? path;
  await _tryOrShow(context, () async {
    path = await context.read<SceneProvider>().setImage(scene, picked.path, picked.crop);
  });
  onChanged?.call();
  return path;
}


//////////////////////////////////////////////////////
//                     EXPORT                       //
//////////////////////////////////////////////////////

/// « Exporter » : fabrique le fichier `<nom>.mytho` de l'objet [id]
/// (voir ExportService), puis :
/// - sur ordinateur : fenêtre « Enregistrer sous… » ;
/// - sur téléphone : menu « Partager » du système (mail, messagerie,
///   Drive, « Enregistrer dans Fichiers »…).
Future<void> _exportItem(BuildContext context, String id, String name) async {
  // Récupéré AVANT les attentes : le menu peut être fermé entre-temps
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Préparation de l\'export…')));

  try {
    final Uint8List bytes = await ExportService().buildExport(id);
    final String fileName = '${_fileNameOf(name)}.${ExportService.extension}';
    messenger.hideCurrentSnackBar();

    if (Platform.isAndroid || Platform.isIOS) {
      // Téléphone : fichier temporaire, puis menu « Partager »
      final Directory temp = await getTemporaryDirectory();
      final File file = File(p.join(temp.path, fileName));
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } else {
      // Ordinateur : « Enregistrer sous… » (le paquet écrit le fichier)
      final Uri? saved = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        dialogTitle: 'Exporter « $name »',
        windowsOptions: const WindowsOptions(saveExtensions: [ExportService.extension]),
      );
      if (saved == null) return; // annulé
      messenger.showSnackBar(SnackBar(content: Text('« $name » exporté.')));
    }
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text('Export impossible : ${e.toString().replaceFirst('Exception: ', '')}'),
    ));
  }
}

/// Import : le calendrier [name] existe déjà ici. Utiliser celui d'ici
/// (seulement si [isSame] : mêmes réglages), ou ajouter celui du fichier
/// sous le nom [newName] ? null = annuler l'import.
Future<CalendarChoice?> askCalendarChoice(BuildContext context, String name,
    {required bool isSame, required String newName}) {
  return showDialog<CalendarChoice>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Calendrier déjà présent'),
      content: Text(isSame
          ? 'Tu as déjà un calendrier « $name », avec les mêmes réglages. Utiliser '
              'le tien, ou ajouter celui du fichier sous le nom « $newName » ?'
          : 'Tu as déjà un calendrier « $name », mais ses réglages ou ses associations '
              'sont différents. Celui du fichier sera ajouté sous le nom « $newName ».'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, CalendarChoice.create),
          child: const Text('Ajouter'),
        ),
        if (isSame)
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, CalendarChoice.use),
            child: const Text('Utiliser le mien'),
          ),
      ],
    ),
  );
}

/// Import d'une frise depuis l'accueil : dans quel dossier ranger ses
/// scènes ? null = annuler l'import.
Future<String?> askScenesFolder(BuildContext context, String timeline) async {
  String? chosen;
  await _showMoveDialog(
    context,
    title: 'Où ranger les scènes de « $timeline » ?',
    confirm: 'Importer',
    current: null,
    onMove: (destination) async {
      if (destination == null) throw Exception('Choisis un dossier.');
      chosen = destination;
    },
  );
  return chosen;
}

/// « Importer » (fenêtre « Ajouter ») : choix d'un fichier .mytho, puis
/// import dans le dossier [destination] (null = accueil, voir
/// ImportService). Retourne true si quelque chose a été importé (l'écran
/// recharge alors ses listes).
Future<bool> importFromFile(BuildContext context, String? destination) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool phone = Platform.isAndroid || Platform.isIOS;

  // Sur téléphone, le filtre par extension n'est pas fiable (« .mytho »
  // est inconnu du système) : on accepte tout et on vérifie après
  final PlatformFile? picked = await FilePicker.pickFile(
    dialogTitle: 'Importer un fichier .mytho',
    type: phone ? FileType.any : FileType.custom,
    allowedExtensions: phone ? null : [ExportService.extension],
  );
  if (picked == null) return false; // annulé
  if (picked.extension?.toLowerCase() != ExportService.extension) {
    messenger.showSnackBar(const SnackBar(content: Text('Choisis un fichier .mytho.')));
    return false;
  }

  messenger.showSnackBar(const SnackBar(content: Text('Import en cours…')));
  try {
    // (Écran fermé pendant une question : comme si l'on annulait)
    final String? name = await ImportService().importFile(await picked.readAsBytes(), destination, (
      calendar: (name, {required isSame, required newName}) async => context.mounted
          ? askCalendarChoice(context, name, isSame: isSame, newName: newName)
          : null,
      folder: (timeline) async =>
          context.mounted ? askScenesFolder(context, timeline) : null,
    ));
    messenger.hideCurrentSnackBar();
    if (name == null) return false; // annulé
    messenger.showSnackBar(SnackBar(content: Text('« $name » importé.')));
    return true;
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text('Import impossible : ${e.toString().replaceFirst('Exception: ', '')}'),
    ));
    return false;
  }
}

/// Nom d'objet → nom de fichier : les caractères interdits dans un nom
/// de fichier deviennent des « _ » (« Nord/Sud » → « Nord_Sud »).
String _fileNameOf(String name) {
  final String clean = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  return clean.isEmpty ? 'export' : clean;
}


//////////////////////////////////////////////////////
//                  OUTILS COMMUNS                  //
//////////////////////////////////////////////////////

/// Affiche une erreur en bas de l'écran (sans "Exception: ").
void _showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
  );
}

/// Fenêtre à un seul champ (renommer) : [initial] prérempli ; la touche
/// Entrée fait comme le bouton [confirm]. [onSubmit] reçoit le texte ;
/// une erreur est affichée et la fenêtre reste ouverte.
Future<void> _showTextDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String confirm,
  String initial = '',
  required Future<void> Function(String text) onSubmit,
}) {
  final TextEditingController controller = TextEditingController(text: initial);
  // Anti double-clic : bouton bloqué 0,5 s après un clic (voir ClickCooldown)
  final ClickCooldown cooldown = ClickCooldown();
  return showDialog(
    context: context,
    builder: (dialogContext) {
      Future<void> submit() async {
        if (controller.text.trim().isEmpty) return;
        try {
          await onSubmit(controller.text);
          if (dialogContext.mounted) Navigator.pop(dialogContext);
        } catch (e) {
          if (dialogContext.mounted) _showError(dialogContext, e);
        }
      }

      return FramedDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (_) => cooldown.run(submit), // touche Entrée
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          // Grisé pendant le blocage anti double-clic
          ListenableBuilder(
            listenable: cooldown,
            builder: (context, _) => TextButton(
              onPressed: cooldown.isBlocked ? null : () => cooldown.run(submit),
              child: Text(confirm),
            ),
          ),
        ],
      );
    },
  );
}

/// Confirmation de suppression : [onConfirm] est lancé au clic sur
/// « Supprimer » ; une erreur est affichée et la fenêtre reste ouverte.
Future<void> _showDeleteDialog(
  BuildContext context, {
  required String title,
  required String message,
  required Future<void> Function() onConfirm,
}) {
  // Anti double-clic : un 2e clic relancerait la suppression d'un objet
  // déjà supprimé (message « … n'existe plus. »)
  final ClickCooldown cooldown = ClickCooldown();
  Future<void> confirm(BuildContext dialogContext) async {
    try {
      await onConfirm();
      if (dialogContext.mounted) Navigator.pop(dialogContext);
    } catch (e) {
      if (dialogContext.mounted) _showError(dialogContext, e);
    }
  }

  return showDialog(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Annuler'),
        ),
        // Grisé pendant le blocage anti double-clic
        ListenableBuilder(
          listenable: cooldown,
          builder: (context, _) => TextButton(
            onPressed:
                cooldown.isBlocked ? null : () => cooldown.run(() => confirm(dialogContext)),
            child: const Text('Supprimer'),
          ),
        ),
      ],
    ),
  );
}

/// Fenêtre « Déplacer vers… » : l'arborescence des dossiers (chacun avec
/// son icône), le dossier [current] sélectionné au départ.
/// [excludeId] : dossier à cacher avec tout son contenu (on ne déplace
/// pas un dossier dans lui-même). [allowRoot] : propose aussi « Bureau »
/// (la racine, null). [onMove] reçoit la destination choisie.
/// ([title] et [confirm] changent quand elle sert à autre chose que déplacer.)
Future<void> _showMoveDialog(
  BuildContext context, {
  String title = 'Déplacer vers...',
  String confirm = 'Déplacer',
  required String? current,
  String? excludeId,
  bool allowRoot = false,
  required Future<void> Function(String? destination) onMove,
}) async {
  final List<Folder> allFolders = await context.read<FolderProvider>().getAllFolders();
  if (!context.mounted) return;
  final List<({Folder folder, int depth})> tree = _folderTree(allFolders, null, 0, excludeId);
  String? selectedId = current;
  // Anti double-clic : « Déplacer » bloqué 0,5 s après un clic
  final ClickCooldown cooldown = ClickCooldown();
  Future<void> move(BuildContext dialogContext) async {
    try {
      await onMove(selectedId);
      if (dialogContext.mounted) Navigator.pop(dialogContext);
    } catch (e) {
      if (dialogContext.mounted) _showError(dialogContext, e);
    }
  }

  await showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => FramedDialog(
        title: Text(title),
        content: SizedBox(
          width: 300,
          height: 400,
          child: ListView(
            children: [
              // Option racine (sans dossier parent)
              if (allowRoot)
                ListTile(
                  leading: const Icon(Icons.home),
                  title: const Text('Bureau'),
                  selected: selectedId == null,
                  onTap: () => setState(() => selectedId = null),
                ),
              for (final entry in tree)
                ListTile(
                  contentPadding: EdgeInsets.only(left: 16.0 + entry.depth * 20),
                  leading: objectIconOf(entry.folder), // sa propre icône
                  title: Text(entry.folder.name),
                  selected: selectedId == entry.folder.id,
                  onTap: () => setState(() => selectedId = entry.folder.id),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          // Grisé pendant le blocage anti double-clic
          ListenableBuilder(
            listenable: cooldown,
            builder: (context, _) => TextButton(
              onPressed:
                  cooldown.isBlocked ? null : () => cooldown.run(() => move(dialogContext)),
              child: Text(confirm),
            ),
          ),
        ],
      ),
    ),
  );
}

/// L'arborescence des dossiers sous [parentId], à plat, avec la
/// profondeur de chacun. [excludeId] : dossier sauté avec ses descendants.
List<({Folder folder, int depth})> _folderTree(
    List<Folder> allFolders, String? parentId, int depth, String? excludeId) {
  return [
    for (final Folder folder in allFolders)
      if (folder.parentFolder == parentId && folder.id != excludeId) ...[
        (folder: folder, depth: depth),
        ..._folderTree(allFolders, folder.id, depth + 1, excludeId),
      ],
  ];
}

/// Lance [action] et affiche son erreur éventuelle.
Future<void> _tryOrShow(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) _showError(context, e);
  }
}


//////////////////////////////////////////////////////
//                    DOSSIERS                      //
//////////////////////////////////////////////////////

Future<void> _renameFolder(BuildContext context, Folder folder) => _showTextDialog(
      context,
      title: 'Renommer le dossier',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      onSubmit: (name) =>
          context.read<FolderProvider>().changeFolder(folder.id, name, folder.parentFolder),
    );

/// Un dossier peut aller à la racine (« Bureau »), mais pas en lui-même.
Future<void> _moveFolder(BuildContext context, Folder folder) => _showMoveDialog(
      context,
      current: folder.parentFolder,
      excludeId: folder.id,
      allowRoot: true,
      onMove: (destination) =>
          context.read<FolderProvider>().changeFolder(folder.id, null, destination),
    );

Future<void> _deleteFolder(BuildContext context, Folder folder) => _showDeleteDialog(
      context,
      title: 'Supprimer ce dossier ?',
      message: 'Tout son contenu sera également supprimé de façon irréversible.',
      onConfirm: () =>
          context.read<FolderProvider>().deleteFolder(folder.id, folder.parentFolder),
    );


//////////////////////////////////////////////////////
//                      NOTES                       //
//////////////////////////////////////////////////////

Future<void> _renameNote(BuildContext context, Note note) => _showTextDialog(
      context,
      title: 'Renommer la note',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      onSubmit: (name) => context
          .read<NoteProvider>()
          // Texte : null = on garde celui de la base (les notes des
          // listes sont chargées sans leur texte)
          .changeNote(note.id, name, note.parentFolder, null),
    );

/// Une note peut aller dans n'importe quel dossier.
Future<void> _moveNote(BuildContext context, Note note) => _showMoveDialog(
      context,
      current: note.parentFolder,
      onMove: (destination) async {
        if (destination == null) return; // (pas de racine pour une note)
        // Texte : null = on garde celui de la base (voir _renameNote)
        await context.read<NoteProvider>().changeNote(note.id, null, destination, null);
      },
    );

/// Copie « nom (copie) » de la note (texte + bannière), même dossier.
Future<void> _duplicateNote(BuildContext context, Note note) =>
    _tryOrShow(context, () => context.read<NoteProvider>().duplicateNote(note));

Future<void> _deleteNote(BuildContext context, Note note) => _showDeleteDialog(
      context,
      title: 'Supprimer cette note ?',
      message: 'Cette action est irréversible.',
      onConfirm: () => context.read<NoteProvider>().deleteNote(note.id, note.parentFolder),
    );


//////////////////////////////////////////////////////
//                     FICHES                       //
//////////////////////////////////////////////////////

Future<void> _renameSheet(BuildContext context, Sheet sheet) => _showTextDialog(
      context,
      title: 'Renommer la fiche',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: sheet.name, // prérempli avec le nom actuel
      onSubmit: (name) => context.read<SheetProvider>().renameSheet(sheet, name),
    );

Future<void> _moveSheet(BuildContext context, Sheet sheet) => _showMoveDialog(
      context,
      current: sheet.parentFolder,
      onMove: (destination) async {
        if (destination == null) return;
        await context.read<SheetProvider>().moveSheet(sheet, destination);
      },
    );

/// Copie complète (pages + contenu) dans le même dossier.
Future<void> _duplicateSheet(BuildContext context, Sheet sheet) =>
    _tryOrShow(context, () => context.read<SheetProvider>().duplicateSheet(sheet));

Future<void> _deleteSheet(BuildContext context, Sheet sheet) => _showDeleteDialog(
      context,
      title: 'Supprimer cette fiche ?',
      message: 'Ses pages et leur contenu seront supprimés. Cette action est irréversible.',
      onConfirm: () => context.read<SheetProvider>().deleteSheet(sheet),
    );


//////////////////////////////////////////////////////
//                    RUBRIQUES                     //
//////////////////////////////////////////////////////

Future<void> _renameRubric(BuildContext context, Rubric rubric) => _showTextDialog(
      context,
      title: 'Renommer la rubrique',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: rubric.name, // prérempli avec le nom actuel
      onSubmit: (name) => context.read<RubricProvider>().renameRubric(rubric, name),
    );

Future<void> _moveRubric(BuildContext context, Rubric rubric) => _showMoveDialog(
      context,
      current: rubric.parentFolder,
      onMove: (destination) async {
        if (destination == null) return;
        await context.read<RubricProvider>().moveRubric(rubric, destination);
      },
    );

/// Copie avec toutes ses valeurs, dans le même dossier.
Future<void> _duplicateRubric(BuildContext context, Rubric rubric) =>
    _tryOrShow(context, () => context.read<RubricProvider>().duplicateRubric(rubric));

Future<void> _deleteRubric(BuildContext context, Rubric rubric) => _showDeleteDialog(
      context,
      title: 'Supprimer cette rubrique ?',
      message: 'Tout ce qui y est écrit sera supprimé. Cette action est irréversible.',
      onConfirm: () => context.read<RubricProvider>().deleteRubric(rubric),
    );


//////////////////////////////////////////////////////
//                     CARTES                       //
//////////////////////////////////////////////////////

Future<void> _renameMap(BuildContext context, MapModel map) => _showTextDialog(
      context,
      title: 'Renommer la carte',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: map.name, // prérempli avec le nom actuel
      onSubmit: (name) => context.read<MapProvider>().renameMap(map, name),
    );

Future<void> _moveMap(BuildContext context, MapModel map) => _showMoveDialog(
      context,
      current: map.parentFolder,
      onMove: (destination) async {
        if (destination == null) return;
        await context.read<MapProvider>().moveMap(map, destination);
      },
    );

/// Copie « nom (copie) » de la carte (image partagée + pins), même dossier.
Future<void> _duplicateMap(BuildContext context, MapModel map) =>
    _tryOrShow(context, () => context.read<MapProvider>().duplicateMap(map));

Future<void> _deleteMap(BuildContext context, MapModel map) => _showDeleteDialog(
      context,
      title: 'Supprimer cette carte ?',
      message: 'Ses épingles seront supprimées aussi. Cette action est irréversible.',
      onConfirm: () => context.read<MapProvider>().deleteMap(map),
    );


//////////////////////////////////////////////////////
//                     SCÈNES                       //
//////////////////////////////////////////////////////

Future<void> _renameScene(BuildContext context, Scene scene) => _showTextDialog(
      context,
      title: 'Renommer la scène',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: scene.name, // prérempli avec le nom actuel
      onSubmit: (name) => context.read<SceneProvider>().renameScene(scene, name),
    );

Future<void> _moveScene(BuildContext context, Scene scene) => _showMoveDialog(
      context,
      current: scene.parentFolder,
      onMove: (destination) async {
        if (destination == null) return;
        await context.read<SceneProvider>().moveScene(scene, destination);
      },
    );

/// Copie « nom (copie) » de la scène, même dossier et mêmes frises.
Future<void> _duplicateScene(BuildContext context, Scene scene) =>
    _tryOrShow(context, () => context.read<SceneProvider>().duplicateScene(scene));

Future<void> _deleteScene(BuildContext context, Scene scene) => _showDeleteDialog(
      context,
      title: 'Supprimer cette scène ?',
      message: 'Elle disparaîtra aussi de ses frises. Cette action est irréversible.',
      onConfirm: () => context.read<SceneProvider>().deleteScene(scene),
    );


//////////////////////////////////////////////////////
//                    TEMPLATES                     //
//////////////////////////////////////////////////////

/// Un nom déjà pris par une autre template est refusé par le service
/// (message affiché).
Future<void> _renameTemplate(BuildContext context, SheetTemplate template) => _showTextDialog(
      context,
      title: 'Renommer la template',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: template.name, // prérempli avec le nom actuel
      onSubmit: (name) =>
          context.read<SheetTemplateProvider>().renameTemplate(template.id, name.trim()),
    );

/// Copie « nom (copie) » avec toutes les pages, fonds et zones.
Future<void> _duplicateTemplate(BuildContext context, SheetTemplate template) => _tryOrShow(
    context, () => context.read<SheetTemplateProvider>().duplicateTemplate(template.id));

/// Les fiches créées avec cette template sont conservées (leur lien vers
/// la template est simplement vidé).
Future<void> _deleteTemplate(BuildContext context, SheetTemplate template) => _showDeleteDialog(
      context,
      title: 'Supprimer cette template ?',
      message: 'Cette action est irréversible.',
      onConfirm: () => context.read<SheetTemplateProvider>().deleteTemplate(template.id),
    );


//////////////////////////////////////////////////////
//              TEMPLATES DE RUBRIQUE               //
//////////////////////////////////////////////////////

/// Un nom déjà pris par une autre template de RUBRIQUE est refusé par le
/// service (une template de fiche peut porter le même nom).
Future<void> _renameRubricTemplate(BuildContext context, RubricTemplate template) =>
    _showTextDialog(
      context,
      title: 'Renommer la template',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: template.name, // prérempli avec le nom actuel
      onSubmit: (name) =>
          context.read<RubricTemplateProvider>().renameTemplate(template.id, name.trim()),
    );

/// Copie « nom (copie) » avec toutes les catégories et tous les champs.
Future<void> _duplicateRubricTemplate(BuildContext context, RubricTemplate template) =>
    _tryOrShow(context,
        () => context.read<RubricTemplateProvider>().duplicateTemplate(template.id));

/// Refusé (message en bas de l'écran) si des rubriques l'utilisent encore.
Future<void> _deleteRubricTemplate(BuildContext context, RubricTemplate template) =>
    _showDeleteDialog(
      context,
      title: 'Supprimer cette template ?',
      message: 'Cette action est irréversible.',
      onConfirm: () => context.read<RubricTemplateProvider>().deleteTemplate(template.id),
    );


//////////////////////////////////////////////////////
//                  DICTIONNAIRES                   //
//////////////////////////////////////////////////////

/// Un nom déjà pris par un autre dictionnaire est refusé par le service.
Future<void> _renameDictionary(BuildContext context, Dictionary dictionary) => _showTextDialog(
      context,
      title: 'Renommer le dictionnaire',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: dictionary.name, // prérempli avec le nom actuel
      onSubmit: (name) => DictionaryService().renameDictionary(dictionary.id, name),
    );

/// Supprime le dictionnaire et tous ses mots ; là où ses mots sont cités,
/// ils redeviennent du texte simple.
Future<void> _deleteDictionary(BuildContext context, Dictionary dictionary) => _showDeleteDialog(
      context,
      title: 'Supprimer ce dictionnaire ?',
      message: 'Tous ses mots seront supprimés ; là où ils sont cités, ils '
          'redeviendront du texte simple. Cette action est irréversible.',
      onConfirm: () => DictionaryService().deleteDictionary(dictionary.id),
    );


//////////////////////////////////////////////////////
//                   CALENDRIERS                    //
//////////////////////////////////////////////////////

/// Un nom déjà pris par un autre calendrier est refusé par le service.
Future<void> _renameCalendar(BuildContext context, Calendar calendar) => _showTextDialog(
      context,
      title: 'Renommer le calendrier',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: calendar.name, // prérempli avec le nom actuel
      onSubmit: (name) => CalendarService().renameCalendar(calendar.id, name),
    );

/// Supprime le calendrier, avec sa semaine et ses mois. Prévient si des
/// dates de rubriques ou de l'encadré de scènes l'utilisent (elles seront
/// vidées), et s'il a des frises (elles restent, sans calendrier).
Future<void> _deleteCalendar(BuildContext context, Calendar calendar) async {
  final int dates = await RubricDateService().countDates(calendar.id);
  // (Dans l'encadré : les lignes Date et les naissances des participants)
  final int fields = await SceneFieldService().countDates(calendar.id) +
      await SceneParticipantService().countBirthDays(calendar.id);
  final List<Timeline> timelines = await TimelineService().getTimelinesOf(calendar.id);
  if (!context.mounted) return;
  final String names = timelines.map((t) => '« ${t.name} »').join(', ');
  final String timelineWarning = switch (timelines.length) {
    0 => '',
    1 => "La frise $names restera, mais n'aura plus de calendrier. ",
    _ => "Les frises $names resteront, mais n'auront plus de calendrier. ",
  };
  final String warning = switch (dates) {
    0 => '',
    1 => '1 date de rubrique utilise ce calendrier : elle sera effacée. ',
    _ => '$dates dates de rubriques utilisent ce calendrier : elles seront effacées. ',
  };
  final String fieldWarning = switch (fields) {
    0 => '',
    1 => "1 date dans l'encadré d'une scène utilise ce calendrier : elle sera effacée. ",
    _ => "$fields dates dans l'encadré de scènes utilisent ce calendrier : elles seront "
        'effacées. ',
  };
  await _showDeleteDialog(
    context,
    title: 'Supprimer ce calendrier ?',
    message: '$warning$fieldWarning${timelineWarning}Cette action est irréversible.',
    onConfirm: () => CalendarService().deleteCalendar(calendar.id),
  );
}


//////////////////////////////////////////////////////
//                     FRISES                       //
//////////////////////////////////////////////////////

/// Un nom déjà pris par une autre frise est refusé par le service.
Future<void> _renameTimeline(BuildContext context, Timeline timeline) => _showTextDialog(
      context,
      title: 'Renommer la frise',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: timeline.name, // prérempli avec le nom actuel
      onSubmit: (name) => TimelineService().renameTimeline(timeline.id, name),
    );

/// Supprime la frise (jamais ses scènes, qui sont dans les dossiers).
Future<void> _deleteTimeline(BuildContext context, Timeline timeline) => _showDeleteDialog(
      context,
      title: 'Supprimer cette frise ?',
      message: 'Ses scènes resteront dans leurs dossiers, mais leurs positions sur cette '
          'frise (avant, après…) seront perdues. Cette action est irréversible.',
      onConfirm: () => TimelineService().deleteTimeline(timeline.id),
    );
