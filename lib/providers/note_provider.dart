import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/services/note_service.dart';
import '../models/note.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère l'état des notes et notifie l'UI à chaque changement.
/// Les notes sont indexées par ID de dossier parent pour un accès rapide.
class NoteProvider extends ChangeNotifier {

  final NoteService _service = NoteService();

  // Cache : parentId → liste des notes de ce dossier
  final Map<String, List<Note>> _notesByParent = {};


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Retourne les notes d'un dossier ([] si pas encore chargées).
  List<Note> getNotes(String parentId) {
    return _notesByParent[parentId] ?? [];
  }

  /// Retourne toutes les notes (arborescence du sélecteur de liens).
  Future<List<Note>> getAllNotes() async {
    return await _service.getAllNotes();
  }


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge les notes d'un dossier depuis la BDD et notifie l'UI.
  Future<void> loadNotes(String parentId) async {
    _notesByParent[parentId] = await _service.getNotesFromFolder(parentId);
    notifyListeners();
  }

  /// Crée une note, recharge la liste du dossier parent et retourne la
  /// note créée (pour l'ouvrir directement en édition).
  Future<Note> createNote(String name, String parentFolder, String? iconPath) async {
    final String id = await _service.createNote(name, parentFolder, iconPath);
    await loadNotes(parentFolder);
    return _service.loadNote(id);
  }

  /// Met à jour une note (nom, parent, contenu). Recharge les deux parents
  /// si la note est déplacée.
  Future<void> changeNote(String id, String? name, String? newParentFolder, String? newContent) async {
    Note old = await _service.loadNote(id);
    String? oldParentFolder = old.parentFolder;
    await _service.changeNote(id, name, newParentFolder, newContent);
    if (newParentFolder != null) {
      await loadNotes(newParentFolder);
    }
    await loadNotes(oldParentFolder);
    notifyListeners();
  }

  /// Duplique une note (texte et bannière compris) dans le même dossier.
  Future<void> duplicateNote(Note note) async {
    await _service.duplicateNote(note.id);
    await loadNotes(note.parentFolder);
  }

  /// Change l'apparence de l'icône d'une note (design + couleurs), puis
  /// recharge les notes de son dossier.
  Future<void> setIconStyle(Note note, IconStyle style) async {
    await _service.setIconStyle(note.id, style);
    await loadNotes(note.parentFolder);
  }

  /// Supprime une note et recharge la liste du dossier parent.
  Future<void> deleteNote(String id, String parentFolder) async {
    await _service.deleteNote(id);
    await loadNotes(parentFolder);
    notifyListeners();
  }
  ///////////////////////////////////////////////////
  //                 Bannière                      //
  ///////////////////////////////////////////////////

  /// Nouvelle bannière : image [sourcePath] recadrée selon [crop].
  Future<void> setBanner(String id, String sourcePath, CropArea crop) async {
    await _service.setBanner(id, sourcePath, crop);
    notifyListeners();
  }

  /// Nouveau recadrage de la bannière, à partir de son image d'origine.
  Future<void> recropBanner(String id, CropArea crop) async {
    await _service.recropBanner(id, crop);
    notifyListeners();
  }

  /// Retire la bannière.
  Future<void> removeBanner(String id) async{
    await _service.removeBanner(id);
    notifyListeners();
  }
}