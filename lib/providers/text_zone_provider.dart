import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/services/zone_order_service.dart';
import 'package:mythopolis/models/text_zone.dart';
import 'package:mythopolis/services/text_zone_service.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère l'état des zones de texte et notifie l'UI à chaque changement.
/// Une zone appartient à une page ; le provider mémorise la page
/// actuellement chargée pour pouvoir recharger après modification.
class TextZoneProvider extends ChangeNotifier {

  final TextZoneService _service = TextZoneService();

  // Cache local des zones de la page courante
  List<TextZone> _textZones = [];

  // Contexte courant : la page à laquelle appartiennent les zones en cache
  String? _pageId;


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Retourne les zones en cache ([] si pas encore chargées).
  List<TextZone> getTextZones() => _textZones;


  //////////////////////////////////////////////////////
  //                    ACTIONS                       //
  //////////////////////////////////////////////////////

  /// Charge les zones de texte d'une page et mémorise le contexte.
  Future<void> loadTextZonesFromPage(String pageId) async {
    _pageId = pageId;
    _textZones = await _service.getTextZonesFromPage(pageId);
    // Un texte pas encore enregistré : on le garde, au lieu de l'ancien
    for (final TextZone zone in _textZones) {
      final _UnsavedText? unsaved = _unsaved[zone.id];
      if (unsaved != null) zone.content = unsaved.content;
    }
    notifyListeners();
  }

  /// Recharge les zones de la page courante.
  Future<void> _reload() async {
    if (_pageId == null) return;
    await loadTextZonesFromPage(_pageId!);
  }

  /// Crée une zone de texte dans une page et retourne son ID.
  Future<String> addTextZone({
    required String parentPage,
    required double width,
    required double height,
    required double topLeftCornerX,
    required double topLeftCornerY,
    required bool isLocked,
  }) async {
    String id = await _service.addTextZone(
      parentPage: parentPage,
      width: width,
      height: height,
      topLeftCornerX: topLeftCornerX,
      topLeftCornerY: topLeftCornerY,
      isLocked: isLocked,
    );

    await _reload();
    return id;
  }

  /// Met à jour la position, la taille, le contenu ou l'ordre d'une zone.
  /// Les paramètres null conservent la valeur actuelle.
  Future<void> updateTextZone({
    required String id,
    double? zOrder,
    double? width,
    double? height,
    double? topLeftCornerX,
    double? topLeftCornerY,
    String? content,
    String? placeholder,
  }) async {
    await _service.updateTextZone(
      id: id,
      zOrder: zOrder,
      width: width,
      height: height,
      topLeftCornerX: topLeftCornerX,
      topLeftCornerY: topLeftCornerY,
      content: content,
      placeholder: placeholder,
    );

    await _reload();
  }

  /// Enregistre le TEXTE d'une zone (et son placeholder si donné), à
  /// chaque lettre tapée, SANS recharger les zones ni redessiner la page :
  /// - la zone en mémoire est mise à jour tout de suite (sinon un dessin
  ///   ultérieur croirait le texte modifié ailleurs et le remplacerait par
  ///   l'ancien) ;
  /// - puis une seule écriture en base, pour cette zone seulement.
  /// Pas de notifyListeners : c'est le controller de la zone qui affiche
  /// déjà le texte tapé.
  Future<void> saveContent({
    required String id,
    required String content,
    String? placeholder,
  }) async {
    for (final TextZone zone in _textZones) {
      if (zone.id != id) continue;
      zone.content = content;
      if (placeholder != null) zone.placeholder = placeholder;
    }
    // « Pas enregistré » tant que l'écriture n'a pas réussi
    final _UnsavedText text = _UnsavedText(content, placeholder);
    _unsaved[id] = text;
    await _write(id, text);
  }


  //////////////////////////////////////////////////////
  //              TEXTES PAS ENREGISTRÉS              //
  //////////////////////////////////////////////////////

  /// Les textes tapés dont l'écriture en base n'a pas (encore) réussi :
  /// ID de la zone → son texte. Vide presque tout le temps.
  final Map<String, _UnsavedText> _unsaved = {};

  /// Écrit [text] en base. Une erreur est renvoyée à l'appelant, et le texte
  /// reste dans [_unsaved].
  Future<void> _write(String id, _UnsavedText text) async {
    await _service.saveContent(id, text.content, placeholder: text.placeholder);
    // (Une autre lettre a pu être tapée entre-temps : son texte à elle
    // attend encore d'être écrit)
    if (identical(_unsaved[id], text)) _unsaved.remove(id);
  }

  /// Écrit ce qui n'a pas encore pu l'être. Retourne true si tout est
  /// enregistré (voir saveBeforeLeaving, dans SheetScreen).
  Future<bool> saveUnsaved() async {
    try {
      // (.toList() : _unsaved change pendant la boucle)
      for (final MapEntry(:key, :value) in _unsaved.entries.toList()) {
        await _write(key, value);
      }
    } catch (_) {
      return false;
    }
    return _unsaved.isEmpty;
  }

  /// « Quitter sans enregistrer » : on abandonne ces textes.
  void forgetUnsaved() => _unsaved.clear();

  /// Duplique la zone (décalée, au premier plan) et retourne l'ID de la copie.
  Future<String> duplicateZone(String id) async {
    final String newId = await ZoneOrderService()
        .duplicate(table: 'textZones', prefix: 'textZone_', zoneId: id);
    await _reload();
    return newId;
  }

  /// Avance / recule la zone de texte dans l'ordre d'empilement de son type.
  Future<void> moveZone(String id, ZoneMove move) async {
    await ZoneOrderService().move(table: 'textZones', zoneId: id, move: move);
    await _reload();
  }

  /// Supprime une zone de texte.
  Future<void> deleteTextZone(String id) async {
    await _service.deleteTextZone(id);
    _unsaved.remove(id);
    await _reload();
  }
}

/// Un texte tapé, à enregistrer (voir TextZoneProvider._unsaved).
class _UnsavedText {
  final String content;
  final String? placeholder;

  const _UnsavedText(this.content, this.placeholder);
}
