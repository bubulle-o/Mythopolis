import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/services/sheet_template_service.dart';
import '../models/sheet_template.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère l'état des templates de FICHE et notifie l'UI à chaque changement.
/// Les templates ne sont pas rangés dans des dossiers : une seule liste globale.
class SheetTemplateProvider extends ChangeNotifier {

  final SheetTemplateService _service = SheetTemplateService();

  // Cache local de tous les templates
  List<SheetTemplate> _templates = [];


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Retourne les templates en cache ([] si pas encore chargés).
  List<SheetTemplate> getTemplates() => _templates;


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge tous les templates depuis la base.
  Future<void> loadTemplates() async {
    _templates = await _service.getAllTemplates();
    notifyListeners();
  }

  /// Crée un template et retourne son ID (pour ouvrir l'éditeur ensuite).
  Future<String> createTemplate(
    String name,
    int canvasWidth,
    int canvasHeight,
    String? backgroundPath,
  ) async {
    String id = await _service.createTemplate(
        name, canvasWidth, canvasHeight, backgroundPath);
    await loadTemplates();
    return id;
  }

  /// Duplique un template (pages, fonds et zones compris).
  Future<void> duplicateTemplate(String id) async {
    await _service.duplicateTemplate(id);
    await loadTemplates();
  }

  /// Renomme un template.
  Future<void> renameTemplate(String id, String name) async {
    await _service.renameTemplate(id, name);
    await loadTemplates();
  }

  /// Change la couleur du canva de l'icône d'un template.
  Future<void> setCanvasColor(String id, int color) async {
    await _service.setCanvasColor(id, color);
    await loadTemplates();
  }

  /// Supprime un template (et ses pages en cascade).
  Future<void> deleteTemplate(String id) async {
    await _service.deleteTemplate(id);
    await loadTemplates();
  }
}