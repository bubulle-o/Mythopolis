import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/services/rubric_service.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère la liste des rubriques de chaque dossier et notifie l'UI à chaque
/// changement (comme SheetProvider). Les VALEURS d'une rubrique ouverte
/// sont gérées par son écran (RubricScreen), directement avec le service.
class RubricProvider extends ChangeNotifier {

  final RubricService _service = RubricService();

  // Cache : id du dossier → rubriques de ce dossier
  final Map<String, List<Rubric>> _rubricsByParent = {};


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Rubriques d'un dossier ([] si pas encore chargées).
  List<Rubric> getRubrics(String parentId) => _rubricsByParent[parentId] ?? [];


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge les rubriques d'un dossier et notifie l'UI.
  Future<void> loadRubrics(String parentId) async {
    _rubricsByParent[parentId] = await _service.getRubricsFromFolder(parentId);
    notifyListeners();
  }

  /// Crée une rubrique vide et recharge le dossier. Retourne son ID.
  Future<String> createRubric(String name, String parentFolder, String templateId) async {
    final String id = await _service.createRubric(name, parentFolder, templateId);
    await loadRubrics(parentFolder);
    return id;
  }

  /// Renomme une rubrique.
  Future<void> renameRubric(Rubric rubric, String name) async {
    await _service.changeRubric(rubric.id, name: name);
    await loadRubrics(rubric.parentFolder);
  }

  /// Déplace une rubrique dans un autre dossier (recharge les deux dossiers).
  Future<void> moveRubric(Rubric rubric, String newParentFolder) async {
    await _service.changeRubric(rubric.id, parentFolder: newParentFolder);
    await loadRubrics(rubric.parentFolder);
    await loadRubrics(newParentFolder);
  }

  /// Change l'apparence de l'icône (design du sceau + couleurs).
  Future<void> setIconStyle(Rubric rubric, IconStyle style) async {
    await _service.setIconStyle(rubric.id, style);
    await loadRubrics(rubric.parentFolder);
  }

  /// Duplique une rubrique (valeurs comprises) dans le même dossier.
  Future<void> duplicateRubric(Rubric rubric) async {
    await _service.duplicateRubric(rubric.id);
    await loadRubrics(rubric.parentFolder);
  }

  /// Supprime une rubrique et ses valeurs.
  Future<void> deleteRubric(Rubric rubric) async {
    await _service.deleteRubric(rubric.id);
    await loadRubrics(rubric.parentFolder);
  }
}
