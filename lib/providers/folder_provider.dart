import 'package:material_ui/material_ui.dart';
import '../models/folder.dart';
import '../models/icon_style.dart';
import '../services/duplicate_service.dart';
import '../services/folder_service.dart';


//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère l'état des dossiers et notifie l'UI à chaque changement.
/// Les dossiers sont indexés par ID de parent pour un accès rapide
/// (clé null = dossiers racine).
class FolderProvider extends ChangeNotifier {

  final FolderService _service = FolderService();

  // Cache : parentId → liste de ses enfants directs
  final Map<String?, List<Folder>> _foldersByParent = {};


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Retourne les enfants directs d'un dossier ([] si pas encore chargés).
  List<Folder> getFolders(String? parentId) {
    return _foldersByParent[parentId] ?? [];
  }


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge les enfants directs d'un dossier depuis la BDD et notifie l'UI.
  Future<void> loadFolders(String? parentId) async {
    _foldersByParent[parentId] = await _service.getDescendants(parentId);
    notifyListeners();
  }

  /// Crée un dossier et recharge la liste du parent.
  Future<void> createFolder(String name, String? parentFolder, String? iconPath) async {
    try {
      await _service.createFolder(name, parentFolder, iconPath);
      await loadFolders(parentFolder);
      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// Renomme ou déplace un dossier, puis recharge les deux parents concernés.
  /// [newParentFolder] : le parent voulu ; null = la racine (« Accueil »).
  /// Pour un simple renommage, passer le parent actuel.
  Future<void> changeFolder(String id, String? name, String? newParentFolder) async {
    Folder old = await _service.loadFolder(id);
    String? oldParentFolder = old.parentFolder;
    await _service.changeFolder(id, name, newParentFolder);
    await loadFolders(newParentFolder);
    await loadFolders(oldParentFolder);
    notifyListeners();
  }

  /// Change l'apparence de l'icône d'un dossier (design + couleurs) et
  /// recharge son parent.
  Future<void> setIconStyle(Folder folder, IconStyle style) async {
    await _service.setIconStyle(folder.id, style);
    await loadFolders(folder.parentFolder);
  }

  /// Copie un dossier et tout son contenu au même endroit (voir
  /// DuplicateService), puis recharge son parent.
  Future<void> duplicateFolder(Folder folder) async {
    await DuplicateService().duplicateFolder(folder.id);
    await loadFolders(folder.parentFolder);
  }

  /// Supprime un dossier et recharge la liste du parent.
  Future<void> deleteFolder(String id, String? parentFolder) async {
    await _service.deleteFolder(id);
    await loadFolders(parentFolder);
    notifyListeners();
  }

  /// Retourne tous les dossiers (utilisé pour construire l'arbre de déplacement).
  Future<List<Folder>> getAllFolders() async {
    return await _service.getAllFolders();
  }
}