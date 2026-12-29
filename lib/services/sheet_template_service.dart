import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/services/page_service.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

/// Service responsable des opérations CRUD sur les templates de FICHE.
/// Les templates ne sont pas rangés dans des dossiers : ils forment
/// un espace à part, où les noms doivent donc être uniques globalement.
class SheetTemplateService {

  static final SheetTemplateService _instance = SheetTemplateService._internal();
  factory SheetTemplateService() => _instance;
  SheetTemplateService._internal();

  static const String _prefix = "template_";

  //////////////////////////////////////////////////////
  //                      CRUD                        //
  //////////////////////////////////////////////////////

  /// Crée un template et sa première page. Retourne l'ID du template.
  /// Lève une exception si un template du même nom existe déjà.
  Future<String> createTemplate(
    String name,
    int canvasWidth,
    int canvasHeight,
    String? backgroundPath,
  ) async {
    final db = await DatabaseHelper().database;
    // Nom nettoyé, non vide et libre parmi TOUS les templates (ils ne
    // sont rangés dans aucun dossier ; voir checkFreeName)
    name = await checkFreeName(table: 'templates', name: name, everywhere: true);

    String id = await _generateId();
    SheetTemplate template = SheetTemplate(
      id: id,
      name: name,
      canvasHeight: canvasHeight,
      canvasWidth: canvasWidth,
    );
    await db.insert('templates', template.toMap());

    await PageService().addPage(id, null, backgroundPath,canvasWidth, canvasHeight, 1);

    return id;
  }

  /// Duplique un template : « nom (copie) » (ou « nom (copie 2) »… si
  /// déjà pris), avec toutes ses pages, leurs fonds et leurs zones, dans
  /// le même ordre. Retourne l'ID de la copie.
  Future<String> duplicateTemplate(String id) async {
    final db = await DatabaseHelper().database;
    final SheetTemplate source = await loadTemplate(id);

    // Premier nom libre
    String name = '${source.name} (copie)';
    int number = 2;
    while (await _nameExists(name)) {
      name = '${source.name} (copie $number)';
      number++;
    }

    final SheetTemplate copy = SheetTemplate(
      id: await _generateId(),
      name: name,
      canvasHeight: source.canvasHeight,
      canvasWidth: source.canvasWidth,
      canvasColor: source.canvasColor, // la copie garde la couleur de l'icône
    );
    await db.insert('templates', copy.toMap());

    try {
      final PageService pageService = PageService();
      final List<PageModel> pages = await pageService.getPagesFromTemplate(id);
      for (int i = 0; i < pages.length; i++) {
        await pageService.copyPage(
          sourcePageId: pages[i].id,
          parentTemplate: copy.id,
          zOrder: i.toDouble(),
        );
      }
    } catch (e) {
      // Copie incomplète : on la supprime entièrement
      await deleteTemplate(copy.id);
      rethrow;
    }
    return copy.id;
  }

  /// Vérifie en base si un nom de template est déjà pris.
  Future<bool> _nameExists(String name) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps = await db.rawQuery(
      'SELECT id FROM templates WHERE name = ?',
      [name],
    );
    return maps.isNotEmpty;
  }

  /// Génère un ID unique incrémental au format "template_00001".
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    String? lastId = (await db.rawQuery('SELECT MAX(id) FROM templates $notTutorial'))
        .first['MAX(id)'] as String?;
    int nextId =
        lastId == null ? 1 : int.parse(lastId.substring(_prefix.length)) + 1;
    return _prefix + nextId.toString().padLeft(5, '0');
  }

  /// Charge un template par son ID. Lève une exception s'il est introuvable.
  Future<SheetTemplate> loadTemplate(String id) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps =
        await db.rawQuery('SELECT * FROM templates WHERE id = ?', [id]);
    if (maps.isEmpty) throw Exception("Cette template n'existe plus.");
    return SheetTemplate.fromMap(maps.first);
  }

  /// Renomme un template. Lève une exception si le nom est vide ou déjà
  /// pris par un AUTRE template (voir checkFreeName).
  Future<void> renameTemplate(String id, String newName) async {
    final db = await DatabaseHelper().database;
    final String name = await checkFreeName(
      table: 'templates',
      name: newName,
      everywhere: true,
      exceptId: id,
    );

    await db.update(
      'templates',
      {'name': name},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Change la couleur du canva de l'icône d'un template (ARGB en entier).
  Future<void> setCanvasColor(String id, int color) async {
    final db = await DatabaseHelper().database;
    await db.update('templates', {'canvasColor': color}, where: 'id = ?', whereArgs: [id]);
  }

  /// Supprime un template, ses pages et zones (cascade), puis libère leurs
  /// fichiers : supprimés seulement s'ils ne servent plus ailleurs (ex. un
  /// fond encore utilisé par une fiche créée avec cette template reste).
  Future<void> deleteTemplate(String id) async {
    final db = await DatabaseHelper().database;

    // Chemins relevés AVANT (la cascade efface les lignes)…
    final PageService pageService = PageService();
    final List<PageModel> pages = await pageService.getPagesFromTemplate(id);
    final List<String> files =
        await pageService.filesOfPages(pages.map((page) => page.id).toList());

    await db.delete('templates', where: 'id = ?', whereArgs: [id]);

    // …libérés APRÈS (vérifiés tous ensemble, en une lecture de la base)
    await FileStore.releaseAllIfUnused(files);
  }

  //////////////////////////////////////////////////////
  //                   RECHERCHE                      //
  //////////////////////////////////////////////////////

  /// Retourne tous les templates, triés par nom.
  Future<List<SheetTemplate>> getAllTemplates() async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps =
        await db.rawQuery('SELECT * FROM templates ORDER BY name ASC');
    return maps.map((data) => SheetTemplate.fromMap(data)).toList();
  }
}