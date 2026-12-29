import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/services/scene_service.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère la liste des scènes de chaque dossier et prévient les écrans
/// (comme MapProvider pour les cartes).
class SceneProvider extends ChangeNotifier {

  final SceneService _service = SceneService();

  /// ID du dossier → ses scènes.
  final Map<String, List<Scene>> _scenesByParent = {};

  /// Scènes d'un dossier ([] si pas encore chargées).
  List<Scene> getScenes(String parentId) => _scenesByParent[parentId] ?? [];

  /// (Re)lit les scènes d'un dossier et prévient les écrans.
  Future<void> loadScenes(String parentId) async {
    _scenesByParent[parentId] = await _service.getScenesFromFolder(parentId);
    notifyListeners();
  }

  /// Crée une scène sur les frises [timelineIds], et la retourne (pour
  /// l'ouvrir).
  Future<Scene> createScene(String name, String parentFolder, List<String> timelineIds) async {
    final Scene scene = await _service.createScene(name, parentFolder, timelineIds);
    await loadScenes(parentFolder);
    return scene;
  }

  Future<void> renameScene(Scene scene, String name) async {
    await _service.changeScene(scene.id, name: name);
    await loadScenes(scene.parentFolder);
  }

  /// Déplace une scène dans un autre dossier (relit les deux).
  Future<void> moveScene(Scene scene, String newParentFolder) async {
    await _service.changeScene(scene.id, parentFolder: newParentFolder);
    await loadScenes(scene.parentFolder);
    await loadScenes(newParentFolder);
  }

  Future<void> setColor(Scene scene, int color) async {
    await _service.setColor(scene.id, color);
    await loadScenes(scene.parentFolder);
  }

  Future<void> setIcon(Scene scene, String? icon) async {
    await _service.setIcon(scene.id, icon);
    await loadScenes(scene.parentFolder);
  }

  /// Met l'image [sourcePath], recadrée selon [crop]. Retourne le chemin de
  /// l'image enregistrée.
  Future<String> setImage(Scene scene, String sourcePath, CropArea crop) async {
    final String path = await _service.setTimelineImage(scene.id, sourcePath, crop);
    await loadScenes(scene.parentFolder);
    return path;
  }

  Future<void> removeImage(Scene scene) async {
    await _service.removeTimelineImage(scene.id);
    await loadScenes(scene.parentFolder);
  }

  Future<void> duplicateScene(Scene scene) async {
    await _service.duplicateScene(scene.id);
    await loadScenes(scene.parentFolder);
  }

  Future<void> deleteScene(Scene scene) async {
    await _service.deleteScene(scene.id);
    await loadScenes(scene.parentFolder);
  }
}
