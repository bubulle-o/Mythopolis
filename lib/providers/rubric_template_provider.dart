import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/rubric_category.dart';
import 'package:mythopolis/models/rubric_choice.dart';
import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_grid.dart';
import 'package:mythopolis/models/rubric_line.dart';
import 'package:mythopolis/models/rubric_tab.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/services/rubric_template_service.dart';
import 'package:mythopolis/utils/enum.dart';

//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère l'état des templates de RUBRIQUE et notifie l'UI à chaque
/// changement. Deux choses en cache :
/// - la liste de toutes les templates (onglet Templates) ;
/// - la structure de la template ouverte dans l'éditeur : ses catégories,
///   et les lignes de chaque catégorie (champs seuls et grilles).
/// Chaque action enregistre tout de suite en base, puis relit.
class RubricTemplateProvider extends ChangeNotifier {

  final RubricTemplateService _service = RubricTemplateService();

  // Toutes les templates de rubrique, triées par nom
  List<RubricTemplate> _templates = [];

  // Template ouverte dans l'éditeur (null = aucune)
  String? _openTemplateId;
  // Ses onglets, de gauche à droite
  List<RubricTab> _tabs = [];
  // Toutes ses catégories : onglet par onglet, de haut en bas
  List<RubricCategory> _categories = [];
  // Les lignes de chaque catégorie (id de catégorie → lignes, de haut en bas)
  Map<String, List<RubricLine>> _lines = {};


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Les templates en cache ([] si pas encore chargées).
  List<RubricTemplate> getTemplates() => _templates;

  /// Les onglets de la template ouverte, de gauche à droite.
  List<RubricTab> getTabs() => _tabs;

  /// Les catégories de l'onglet [tabId] de la template ouverte, de haut
  /// en bas.
  List<RubricCategory> getCategories(String tabId) =>
      _categories.where((c) => c.tabId == tabId).toList();

  /// Les lignes d'une catégorie de la template ouverte.
  List<RubricLine> getLines(String categoryId) => _lines[categoryId] ?? const [];


  //////////////////////////////////////////////////////
  //                   TEMPLATES                      //
  //////////////////////////////////////////////////////

  /// Charge toutes les templates depuis la base.
  Future<void> loadTemplates() async {
    _templates = await _service.getAllTemplates();
    notifyListeners();
  }

  /// Crée une template (avec sa catégorie « Général ») et retourne son ID.
  Future<String> createTemplate(String name) async {
    final String id = await _service.createTemplate(name);
    await loadTemplates();
    return id;
  }

  /// Renomme une template.
  Future<void> renameTemplate(String id, String name) async {
    await _service.renameTemplate(id, name);
    await loadTemplates();
  }

  /// Change l'apparence de l'icône (icône au centre + couleur du timbre).
  Future<void> setIconStyle(String id, IconStyle style) async {
    await _service.setIconStyle(id, style);
    await loadTemplates();
  }

  /// Duplique une template (catégories, champs et grilles compris).
  Future<void> duplicateTemplate(String id) async {
    await _service.duplicateTemplate(id);
    await loadTemplates();
  }

  /// Supprime une template (refusé si une rubrique l'utilise).
  Future<void> deleteTemplate(String id) async {
    await _service.deleteTemplate(id);
    await loadTemplates();
  }


  //////////////////////////////////////////////////////
  //           STRUCTURE (ÉDITEUR DE TEMPLATE)        //
  //////////////////////////////////////////////////////

  /// Charge les onglets, les catégories et les lignes de la template
  /// [templateId] (à l'ouverture de l'éditeur, puis après chaque
  /// changement).
  Future<void> loadStructure(String templateId) async {
    final List<RubricTab> tabs = await _service.getTabs(templateId);
    final List<RubricCategory> categories = await _service.getCategories(templateId);
    final Map<String, List<RubricLine>> lines = {
      for (final RubricCategory category in categories)
        category.id: await _service.getLines(category.id),
    };
    _openTemplateId = templateId;
    _tabs = tabs;
    _categories = categories;
    _lines = lines;
    notifyListeners();
  }

  /// Relit la structure de la template ouverte.
  Future<void> _reload() async {
    final String? id = _openTemplateId;
    if (id != null) await loadStructure(id);
  }

  // ── Onglets ──

  /// Ajoute un onglet tout à droite. Retourne son ID (null si aucune
  /// template ouverte).
  Future<String?> addTab(String name) async {
    final String? id = _openTemplateId;
    if (id == null) return null;
    final String tabId = await _service.addTab(id, name);
    await _reload();
    return tabId;
  }

  /// Renomme un onglet.
  Future<void> renameTab(String id, String name) async {
    await _service.renameTab(id, name);
    await _reload();
  }

  /// Supprime un onglet et ses catégories (refusé si c'est le dernier).
  Future<void> deleteTab(RubricTab tab) async {
    await _service.deleteTab(tab);
    await _reload();
  }

  /// Une rubrique a-t-elle une valeur dans cet onglet ?
  Future<bool> tabHasValues(String id) => _service.tabHasValues(id);

  /// Enregistre un nouvel ordre des onglets ([tabIds] de gauche à
  /// droite). L'écran est mis à jour tout de suite.
  Future<void> saveTabOrder(List<String> tabIds) async {
    final Map<String, RubricTab> tabsById = {for (final RubricTab tab in _tabs) tab.id: tab};
    _tabs = [for (final String id in tabIds) tabsById[id]!];
    notifyListeners();
    await _service.saveTabOrder(tabIds);
    await _reload();
  }

  // ── Catégories ──

  /// Ajoute une catégorie en bas de l'onglet [tabId] de la template ouverte.
  Future<void> addCategory(String tabId, String name) async {
    final String? id = _openTemplateId;
    if (id == null) return;
    await _service.addCategory(id, tabId, name);
    await _reload();
  }

  /// Déplace une catégorie tout en bas de l'onglet [tabId].
  Future<void> moveCategoryToTab(String categoryId, String tabId) async {
    await _service.moveCategoryToTab(categoryId, tabId);
    await _reload();
  }

  /// Renomme une catégorie.
  Future<void> renameCategory(String id, String name) async {
    await _service.renameCategory(id, name);
    await _reload();
  }

  /// Change la largeur de la carte d'une catégorie. L'écran est mis à
  /// jour tout de suite, avant l'enregistrement, puis relu (plus étroite :
  /// ses tableaux ont pu perdre des colonnes).
  Future<void> setCategoryWidth(RubricCategory category, RubricCardWidth width) async {
    category.width = width;
    notifyListeners();
    await _service.setCategoryWidth(category.id, width);
    await _reload();
  }

  /// Supprime une catégorie, ses champs et ses grilles.
  Future<void> deleteCategory(String id) async {
    await _service.deleteCategory(id);
    await _reload();
  }

  /// Une rubrique a-t-elle une valeur dans cette catégorie ?
  Future<bool> categoryHasValues(String id) => _service.categoryHasValues(id);

  // ── Champs ──

  /// Ajoute un champ : en bas de la catégorie [categoryId], ou dans la
  /// case [cell] de la grille [gridId]. [smallType] : type de sa petite
  /// valeur (null = aucune).
  /// Retourne l'ID du champ créé.
  Future<String> addField(String categoryId,
      {required String label, required RubricFieldType type, String? unit,
      RubricFieldStyle style = RubricFieldStyle.line, RubricFieldType? smallType,
      String? shapePath, int? photoWidth, int? gaugeMax, String? calendarId,
      String? gridId, int? cell}) async {
    final String id = await _service.addField(categoryId,
        label: label, type: type, unit: unit, style: style, smallType: smallType,
        shapePath: shapePath, photoWidth: photoWidth, gaugeMax: gaugeMax, calendarId: calendarId,
        gridId: gridId, cell: cell);
    await _reload();
    return id;
  }

  /// Modifie un champ (libellé, type, unité, style, petite valeur, forme
  /// et largeur d'une photo).
  Future<void> updateField(RubricField field,
      {required String label, required RubricFieldType type, String? unit,
      RubricFieldStyle style = RubricFieldStyle.line, RubricFieldType? smallType,
      String? shapePath, int? photoWidth, int? gaugeMax, String? calendarId}) async {
    await _service.updateField(field,
        label: label, type: type, unit: unit, style: style, smallType: smallType,
        shapePath: shapePath, photoWidth: photoWidth, gaugeMax: gaugeMax, calendarId: calendarId);
    await _reload();
  }

  /// Le champ [id] de la template ouverte, tel que relu en dernier (null
  /// s'il n'existe plus). Les petites valeurs n'y sont pas.
  RubricField? findField(String id) {
    for (final List<RubricLine> lines in _lines.values) {
      for (final RubricLine line in lines) {
        final List<RubricField> fields = switch (line) {
          RubricFieldLine(:final field) => [field],
          RubricGridLine() => line.fields,
        };
        for (final RubricField field in fields) {
          if (field.id == id) return field;
        }
      }
    }
    return null;
  }

  // ── Choix d'un menu déroulant (enregistrés tout de suite) ──

  /// Ajoute un choix (texte et/ou image) en bas du menu [fieldId].
  Future<void> addChoice(String fieldId, {String? label, ChoiceImage? image}) async {
    await _service.addChoice(fieldId, label: label, image: image);
    await _reload();
  }

  /// Modifie le texte et/ou l'image d'un choix.
  Future<void> updateChoice(RubricChoice choice,
      {String? label, ChoiceImage? newImage, bool removeImage = false}) async {
    await _service.updateChoice(choice, label: label, newImage: newImage, removeImage: removeImage);
    await _reload();
  }

  /// Supprime un choix (les rubriques qui l'avaient choisi redeviennent
  /// vides).
  Future<void> deleteChoice(RubricChoice choice) async {
    await _service.deleteChoice(choice);
    await _reload();
  }

  /// Combien de rubriques ont choisi [choice] ?
  Future<int> countRubricsWithChoice(RubricChoice choice) =>
      _service.countRubricsWithChoice(choice);

  /// Nouvel ordre des choix du menu [fieldId] ([choiceIds] de haut en
  /// bas). L'écran est mis à jour tout de suite.
  Future<void> saveChoiceOrder(String fieldId, List<String> choiceIds) async {
    final RubricField? field = findField(fieldId);
    if (field != null) {
      final Map<String, RubricChoice> byId = {for (final c in field.choices) c.id: c};
      field.choices = [for (final String id in choiceIds) byId[id]!];
      notifyListeners();
    }
    await _service.saveChoiceOrder(choiceIds);
    await _reload();
  }

  /// Ce changement efface-t-il les valeurs du champ dans les rubriques ?
  /// (Vers / depuis Photo, forme / largeur de photo changée, calendrier
  /// d'une date changé… : voir le service.)
  bool updateClearsValues(RubricField field,
          {required RubricFieldType type, String? shapePath, int? photoWidth, String? calendarId}) =>
      _service.updateClearsValues(field,
          type: type, shapePath: shapePath, photoWidth: photoWidth, calendarId: calendarId);

  /// Supprime un champ.
  Future<void> deleteField(String id) async {
    await _service.deleteField(id);
    await _reload();
  }

  /// Une rubrique a-t-elle une valeur dans ce champ ?
  Future<bool> fieldHasValues(String id) => _service.fieldHasValues(id);

  // ── Tableaux (« grilles » dans le code) ──

  /// Ajoute un tableau vide de [columns] colonnes en bas de la catégorie
  /// (chaque rubrique y reçoit une ligne vide).
  Future<void> addGrid(String categoryId, int columns) async {
    await _service.addGrid(categoryId, columns);
    await _reload();
  }

  /// Change le nombre de colonnes d'un tableau (en moins : les colonnes
  /// de droite sont supprimées avec leur champ).
  Future<void> setGridColumns(RubricGrid grid, int columns) async {
    await _service.setGridColumns(grid, columns);
    await _reload();
  }

  /// Les champs supprimés si le tableau passe à [columns] colonnes.
  Future<List<String>> fieldsBeyond(RubricGrid grid, int columns) =>
      _service.fieldsBeyond(grid, columns);

  /// Règle la largeur des cases (null = cases égales). L'écran est mis à
  /// jour tout de suite, avant l'enregistrement.
  Future<void> setGridWidths(RubricGrid grid, List<double>? widths) async {
    grid.widths = widths;
    notifyListeners();
    await _service.setGridWidths(grid.id, widths);
  }

  /// Supprime un tableau ET ses champs (et ses lignes dans les rubriques).
  Future<void> deleteGrid(String gridId) async {
    await _service.deleteGrid(gridId);
    await _reload();
  }

  /// Une rubrique a-t-elle une valeur dans un champ de cette grille ?
  Future<bool> gridHasValues(String gridId) => _service.gridHasValues(gridId);

  // ── Ordre ──

  /// Enregistre un nouvel ordre (après un glisser-déposer). L'écran est
  /// mis à jour TOUT DE SUITE avec le nouvel ordre (sans attendre la
  /// base), pour que l'élément déposé ne « saute » pas.
  /// [layout] = les catégories d'UN onglet (celui affiché) ; celles des
  /// autres onglets ne bougent pas.
  Future<void> saveLayout(List<RubricCategoryLines> layout) async {
    final Map<String, RubricCategory> categoriesById = {
      for (final RubricCategory category in _categories) category.id: category,
    };
    final List<RubricCategory> reordered = [for (final entry in layout) categoriesById[entry.categoryId]!];
    final Set<String> movedIds = {for (final entry in layout) entry.categoryId};
    // Les catégories de l'onglet, dans le nouvel ordre, à la place de la
    // première d'entre elles ; les autres onglets restent tels quels
    final List<RubricCategory> categories = [];
    bool placed = false;
    for (final RubricCategory category in _categories) {
      if (!movedIds.contains(category.id)) {
        categories.add(category);
      } else if (!placed) {
        categories.addAll(reordered);
        placed = true;
      }
    }
    if (!placed) categories.addAll(reordered);
    _categories = categories;
    for (final entry in layout) {
      _lines[entry.categoryId] = entry.lines;
    }
    notifyListeners();

    await _service.saveLayout(layout);
    await _reload();
  }
}
