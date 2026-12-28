import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/choice_zone.dart';
import 'package:mythopolis/services/choice_zone_service.dart';
import 'package:mythopolis/services/rubric_template_service.dart' show ChoiceImage;
import 'package:mythopolis/services/zone_order_service.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère les menus déroulants posés sur la page courante et notifie l'UI.
/// Même fonctionnement que RatingZoneProvider : chaque action enregistre
/// en base, puis relit la page.
class ChoiceZoneProvider extends ChangeNotifier {

  final ChoiceZoneService _service = ChoiceZoneService();

  // Menus déroulants de la page courante
  List<ChoiceZone> _choiceZones = [];

  // La page à laquelle ils appartiennent
  String? _pageId;


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Les menus déroulants en cache ([] si pas encore chargés).
  List<ChoiceZone> getChoiceZones() => _choiceZones;

  /// Le menu déroulant [id] (null s'il n'est pas sur la page courante).
  ChoiceZone? findZone(String id) =>
      _choiceZones.where((zone) => zone.id == id).firstOrNull;


  //////////////////////////////////////////////////////
  //                    LES ZONES                     //
  //////////////////////////////////////////////////////

  /// Charge les menus déroulants d'une page et mémorise la page.
  Future<void> loadChoiceZonesFromPage(String pageId) async {
    _pageId = pageId;
    _choiceZones = await _service.getChoiceZonesFromPage(pageId);
    notifyListeners();
  }

  /// Relit la page courante.
  Future<void> _reload() async {
    if (_pageId == null) return;
    await loadChoiceZonesFromPage(_pageId!);
  }

  /// Crée un menu déroulant et retourne son ID.
  Future<String> addChoiceZone(ChoiceZone zone) async {
    final String id = await _service.addChoiceZone(zone);
    await _reload();
    return id;
  }

  /// Enregistre la position, la taille et le style d'une zone.
  Future<void> updateChoiceZone(ChoiceZone zone) async {
    await _service.updateChoiceZone(zone);
    await _reload();
  }

  /// Duplique la zone (avec ses choix) et retourne l'ID de la copie.
  Future<String> duplicateZone(String id) async {
    final String newId = await ZoneOrderService()
        .duplicate(table: 'choiceZones', prefix: 'choiceZone_', zoneId: id);
    await _reload();
    return newId;
  }

  /// Avance / recule la zone dans l'ordre d'empilement de son type.
  Future<void> moveZone(String id, ZoneMove move) async {
    await ZoneOrderService().move(table: 'choiceZones', zoneId: id, move: move);
    await _reload();
  }

  /// Supprime une zone et ses choix.
  Future<void> deleteChoiceZone(String id) async {
    await _service.deleteChoiceZone(id);
    await _reload();
  }


  //////////////////////////////////////////////////////
  //                    LES CHOIX                     //
  //////////////////////////////////////////////////////

  /// Ajoute un choix en bas de la liste.
  Future<void> addChoice(String zoneId, {required String label, ChoiceImage? image}) async {
    await _service.addChoice(zoneId, label: label, image: image);
    await _reload();
  }

  /// Modifie le texte et/ou l'image d'un choix.
  Future<void> updateChoice(ZoneChoice choice,
      {required String label, ChoiceImage? newImage, bool removeImage = false}) async {
    await _service.updateChoice(choice,
        label: label, newImage: newImage, removeImage: removeImage);
    await _reload();
  }

  /// Supprime un choix.
  Future<void> deleteChoice(ZoneChoice choice) async {
    await _service.deleteChoice(choice);
    await _reload();
  }

  /// Change l'ordre des choix ([choiceIds] de haut en bas).
  Future<void> saveChoiceOrder(List<String> choiceIds) async {
    await _service.saveChoiceOrder(choiceIds);
    await _reload();
  }

  /// Fiche : sélectionne un choix (null = vide).
  Future<void> selectChoice(String zoneId, String? choiceId) async {
    await _service.selectChoice(zoneId, choiceId);
    await _reload();
  }
}
