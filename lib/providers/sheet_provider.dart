import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/services/sheet_service.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère l'état des fiches et notifie l'UI à chaque changement.
/// Comme NoteProvider : les fiches sont rangées par dossier parent.
class SheetProvider extends ChangeNotifier {

  final SheetService _service = SheetService();

  // Cache : id du dossier → fiches de ce dossier
  final Map<String, List<Sheet>> _sheetsByParent = {};


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Fiches d'un dossier ([] si pas encore chargées).
  List<Sheet> getSheets(String parentId) => _sheetsByParent[parentId] ?? [];


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge les fiches d'un dossier et notifie l'UI.
  Future<void> loadSheets(String parentId) async {
    _sheetsByParent[parentId] = await _service.getSheetsFromFolder(parentId);
    notifyListeners();
  }

  /// Crée une fiche à partir d'une template et recharge le dossier.
  Future<String> createSheet(String name, String parentFolder, String templateId) async {
    final String id = await _service.createSheet(name, parentFolder, templateId);
    await loadSheets(parentFolder);
    return id;
  }

  /// Renomme une fiche.
  Future<void> renameSheet(Sheet sheet, String name) async {
    await _service.changeSheet(sheet.id, name: name);
    await loadSheets(sheet.parentFolder);
  }

  /// Déplace une fiche dans un autre dossier (recharge les deux dossiers).
  Future<void> moveSheet(Sheet sheet, String newParentFolder) async {
    await _service.changeSheet(sheet.id, parentFolder: newParentFolder);
    await loadSheets(sheet.parentFolder);
    await loadSheets(newParentFolder);
  }

  /// Change l'apparence de l'icône (design + couleurs).
  Future<void> setIconStyle(Sheet sheet, IconStyle style) async {
    await _service.setIconStyle(sheet.id, style);
    await loadSheets(sheet.parentFolder);
  }

  /// Duplique une fiche (pages et contenu compris) dans le même dossier.
  Future<void> duplicateSheet(Sheet sheet) async {
    await _service.duplicateSheet(sheet.id);
    await loadSheets(sheet.parentFolder);
  }

  /// Supprime une fiche, ses pages et leurs fichiers.
  Future<void> deleteSheet(Sheet sheet) async {
    await _service.deleteSheet(sheet.id);
    await loadSheets(sheet.parentFolder);
  }
}
