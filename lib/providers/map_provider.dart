import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/services/map_service.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère la liste des cartes de chaque dossier et notifie l'UI.
/// Comme SheetProvider : les cartes sont rangées par dossier parent.
/// (Les pins, eux, sont gérés directement par l'écran de la carte.)
class MapProvider extends ChangeNotifier {

  final MapService _service = MapService();

  // Cache : id du dossier → cartes de ce dossier
  final Map<String, List<MapModel>> _mapsByParent = {};


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Cartes d'un dossier ([] si pas encore chargées).
  List<MapModel> getMaps(String parentId) => _mapsByParent[parentId] ?? [];


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge les cartes d'un dossier et notifie l'UI.
  Future<void> loadMaps(String parentId) async {
    _mapsByParent[parentId] = await _service.getMapsFromFolder(parentId);
    notifyListeners();
  }

  /// Crée une carte et retourne-la (pour l'ouvrir directement).
  Future<MapModel> createMap(String name, String parentFolder, String imagePath) async {
    final String id = await _service.createMap(name, parentFolder, imagePath);
    await loadMaps(parentFolder);
    return _service.loadMap(id);
  }

  /// Renomme une carte.
  Future<void> renameMap(MapModel map, String name) async {
    await _service.changeMap(map.id, name: name);
    await loadMaps(map.parentFolder);
  }

  /// Déplace une carte dans un autre dossier (recharge les deux).
  Future<void> moveMap(MapModel map, String newParentFolder) async {
    await _service.changeMap(map.id, parentFolder: newParentFolder);
    await loadMaps(map.parentFolder);
    await loadMaps(newParentFolder);
  }

  /// Change l'apparence de l'icône (design + couleur du sceau).
  Future<void> setIconStyle(MapModel map, IconStyle style) async {
    await _service.setIconStyle(map.id, style);
    await loadMaps(map.parentFolder);
  }

  /// Duplique une carte (pins compris) dans le même dossier.
  Future<void> duplicateMap(MapModel map) async {
    await _service.duplicateMap(map.id);
    await loadMaps(map.parentFolder);
  }

  /// Supprime une carte, ses pins et (si plus utilisée) son image.
  Future<void> deleteMap(MapModel map) async {
    await _service.deleteMap(map.id);
    await loadMaps(map.parentFolder);
  }
}
