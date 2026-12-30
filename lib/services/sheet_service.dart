import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/services/page_service.dart';
import 'package:mythopolis/services/sheet_template_service.dart';
import 'package:mythopolis/services/tag_service.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

/// Service responsable des opérations CRUD sur les fiches.
///
/// Une fiche est une copie : à la création, elle reçoit une copie de la
/// 1re page de sa template (fond + zones). Ensuite, ses pages vivent leur
/// vie, indépendamment de la template.
class SheetService {

  static final SheetService _instance = SheetService._internal();
  factory SheetService() => _instance;
  SheetService._internal();

  static const String _prefix = "sheet_";

  final PageService _pageService = PageService();


  //////////////////////////////////////////////////////
  //                     CRÉATION                     //
  //////////////////////////////////////////////////////

  /// Crée une fiche [name] dans le dossier [parentFolder] à partir de la
  /// template [templateId] : copie de sa 1re page. Retourne l'ID.
  Future<String> createSheet(String name, String parentFolder, String templateId) async {
    // Nom nettoyé, non vide et libre dans ce dossier (voir checkFreeName)
    name = await checkFreeName(table: 'sheets', name: name, parentFolder: parentFolder);

    final SheetTemplate template = await SheetTemplateService().loadTemplate(templateId);
    final List<PageModel> templatePages =
        await _pageService.getPagesFromTemplate(templateId);
    if (templatePages.isEmpty) {
      throw Exception('Cette template ne contient aucune page.');
    }

    final db = await DatabaseHelper().database;
    final Sheet sheet = Sheet(
      id: await _generateId(),
      name: name,
      parentFolder: parentFolder,
      templateId: templateId,
      canvasWidth: template.canvasWidth,
      canvasHeight: template.canvasHeight,
      lastModified: LastModified.now(),
      // Couleurs par défaut du thème actif, enregistrées pour de bon
      iconColors: newIconColors(ObjectKind.sheet, Sheet.defaultIconDesign),
    );
    await db.insert('sheets', sheet.toMap());

    try {
      // 1re page de la template, copiée (fond + zones) dans la fiche
      await _pageService.copyPage(
        sourcePageId: templatePages.first.id,
        parentSheet: sheet.id,
        zOrder: 0,
      );
    } catch (e) {
      // Pas de fiche sans page : on annule la création
      await db.delete('sheets', where: 'id = ?', whereArgs: [sheet.id]);
      rethrow;
    }
    return sheet.id;
  }

  /// Génère un ID unique incrémental au format "sheet_00001".
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    final String? lastId = (await db.rawQuery('SELECT MAX(id) FROM sheets $notTutorial'))
        .first['MAX(id)'] as String?;
    final int nextId =
        lastId == null ? 1 : int.parse(lastId.substring(_prefix.length)) + 1;
    return _prefix + nextId.toString().padLeft(5, '0');
  }


  //////////////////////////////////////////////////////
  //                  MODIFICATION                    //
  //////////////////////////////////////////////////////

  /// Charge une fiche par son ID. Lève une exception si elle est introuvable.
  Future<Sheet> loadSheet(String id) async {
    final db = await DatabaseHelper().database;
    final maps = await db.rawQuery('SELECT * FROM sheets WHERE id = ?', [id]);
    if (maps.isEmpty) throw Exception("Cette fiche n'existe plus.");
    return Sheet.fromMap(maps.first);
  }

  /// Renomme et/ou déplace une fiche. Les paramètres null ne changent pas.
  /// Lève une exception si le nom est vide ou déjà pris à la destination
  /// par une AUTRE fiche (voir checkFreeName).
  Future<void> changeSheet(String id, {String? name, String? parentFolder}) async {
    final db = await DatabaseHelper().database;
    final Sheet sheet = await loadSheet(id);
    final String newParent = parentFolder ?? sheet.parentFolder;
    final String newName = await checkFreeName(
      table: 'sheets',
      name: name ?? sheet.name,
      parentFolder: newParent,
      exceptId: id,
    );
    await db.update(
      'sheets',
      {
        'name': newName,
        'parentFolder': newParent,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Change l'apparence de l'icône d'une fiche (design + couleurs).
  Future<void> setIconStyle(String id, IconStyle style) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'sheets',
      {'iconDesign': style.design, 'iconColors': IconStyle.encodeColors(style.colors)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Duplique une fiche dans le même dossier : « nom (copie) » (ou
  /// « nom (copie 2) »… si déjà pris), avec toutes ses pages et ce qui y
  /// a été rempli. Retourne l'ID de la copie.
  Future<String> duplicateSheet(String id) async {
    final db = await DatabaseHelper().database;
    final Sheet source = await loadSheet(id);

    // Premier nom libre dans le dossier (comme pour les notes et cartes)
    final Set<String> names = (await db.rawQuery(
      'SELECT name FROM sheets WHERE parentFolder = ?', [source.parentFolder],
    )).map((row) => row['name'] as String).toSet();
    String name = '${source.name} (copie)';
    int number = 2;
    while (names.contains(name)) {
      name = '${source.name} (copie $number)';
      number++;
    }

    final Sheet copy = Sheet(
      id: await _generateId(),
      name: name,
      parentFolder: source.parentFolder,
      templateId: source.templateId,
      canvasWidth: source.canvasWidth,
      canvasHeight: source.canvasHeight,
      iconPath: source.iconPath,
      lastModified: LastModified.now(),
      // La copie garde l'apparence de l'icône
      iconDesign: source.iconDesign,
      iconColors: source.iconColors,
    );
    await db.insert('sheets', copy.toMap());

    try {
      // Chaque page, dans l'ordre, copiée avec ses zones
      final List<PageModel> pages = await _pageService.getPagesFromSheet(id);
      for (int i = 0; i < pages.length; i++) {
        await _pageService.copyPage(
          sourcePageId: pages[i].id,
          parentSheet: copy.id,
          zOrder: i.toDouble(),
        );
      }
    } catch (e) {
      // Copie incomplète : on la supprime entièrement
      await deleteSheet(copy.id);
      rethrow;
    }
    // La copie garde les étiquettes de l'original
    await TagService().copyTags(id, copy.id);
    return copy.id;
  }

  /// Supprime une fiche, ses pages et zones (cascade en base), puis libère
  /// leurs fichiers (fonds, photos) : supprimés s'ils ne servent plus
  /// ailleurs (stockage partagé, voir FileStore).
  Future<void> deleteSheet(String id) async {
    final db = await DatabaseHelper().database;

    // Chemins relevés AVANT (la cascade efface les lignes)…
    final List<PageModel> pages = await _pageService.getPagesFromSheet(id);
    final List<String> files =
        await _pageService.filesOfPages(pages.map((page) => page.id).toList());

    await db.delete('sheets', where: 'id = ?', whereArgs: [id]);
    // Liens vers cette fiche → texte (voir LinkCleaner)
    await LinkCleaner.removeDeadLinks();

    // …libérés APRÈS (vérifiés tous ensemble, en une lecture de la base)
    await FileStore.releaseAllIfUnused(files);
  }


  //////////////////////////////////////////////////////
  //                    LECTURE                       //
  //////////////////////////////////////////////////////

  /// Toutes les fiches (arborescence du sélecteur de liens).
  Future<List<Sheet>> getAllSheets() async {
    final db = await DatabaseHelper().database;
    final rows = await db.query('sheets');
    return sortRows(rows).map((data) => Sheet.fromMap(data)).toList();
  }

  /// Fiches d'un dossier, triées par nom.
  Future<List<Sheet>> getSheetsFromFolder(String parentFolder) async {
    final db = await DatabaseHelper().database;
    final folder = FavoriteService.inFolder(parentFolder);
    final maps = await db.query('sheets',
        where: folder.where, whereArgs: folder.args, orderBy: 'name ASC');
    return maps.map((data) => Sheet.fromMap(data)).toList();
  }
}
