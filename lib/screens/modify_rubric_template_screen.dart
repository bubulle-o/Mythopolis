import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/rubric_category.dart';
import 'package:mythopolis/models/rubric_field.dart';
import 'package:mythopolis/models/rubric_grid.dart';
import 'package:mythopolis/models/rubric_line.dart';
import 'package:mythopolis/models/rubric_tab.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/empty_photo_shape.dart';
import 'package:mythopolis/screens/widgets/rubric_gauge_bar.dart';
import 'package:mythopolis/screens/widgets/rubric_look.dart';
import 'package:mythopolis/screens/widgets/rubric_template_dialogs.dart';
import 'package:mythopolis/services/rubric_template_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/shape_catalog.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//               CE QU'ON FAIT GLISSER              //
//////////////////////////////////////////////////////

// On glisse avec la poignée ≡ (un onglet : en l'attrapant directement).
// Pendant le glissement, les endroits où l'on peut déposer s'allument :
// - un onglet → sur un autre onglet (il prend sa place dans la barre) ;
// - une catégorie → entre deux catégories, ou sur un autre onglet (elle
//   va tout en bas de cet onglet) ;
// - un champ → entre deux lignes (il devient un champ seul) ou dans une
//   case de grille (case déjà prise : les deux champs échangent leur place) ;
// - une grille → entre deux lignes (elle emmène ses champs).

/// Ce qui est en train d'être glissé.
sealed class _Drag {}

class _DragCategory extends _Drag {
  final RubricCategory category;
  _DragCategory(this.category);
}

class _DragField extends _Drag {
  final RubricField field;
  _DragField(this.field);
}

class _DragGrid extends _Drag {
  final RubricGrid grid;
  _DragGrid(this.grid);
}

class _DragTab extends _Drag {
  final RubricTab tab;
  _DragTab(this.tab);
}


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Éditeur d'une template de rubrique : onglets, catégories, champs et
/// lignes en grille.
/// - Barre d'onglets sous la barre du haut : clic = voir les catégories
///   de cet onglet ; « + » = nouvel onglet ; clic droit = Renommer /
///   Supprimer (pas le dernier).
/// - Barre du haut : « + Catégorie » (dans l'onglet affiché). Chaque
///   catégorie a « + Champ » et « + Grille » ; une case de grille vide a
///   son « + ».
/// - Clic droit : catégorie → Renommer / Largeur / Présentation / Supprimer ; champ → Modifier /
///   Mettre en grille / Supprimer ; grille → Nombre de colonnes / Colonnes
///   égales / Défaire la grille / Supprimer la ligne.
/// - Glisser-déposer avec les poignées (≡), voir _Drag. Le trait gris
///   entre deux cases se glisse pour régler leur largeur.
/// Tout est enregistré tout de suite.
/// Apparence : chaque catégorie est dans sa carte, à sa vraie largeur, les
/// cartes les unes sous les autres ; ses champs sont montrés comme dans la
/// rubrique, avec des placeholders (voir « APERÇU »), et leur type en
/// petit gris dessous.
class ModifyRubricTemplateScreen extends StatefulWidget {
  final RubricTemplate template;

  const ModifyRubricTemplateScreen({super.key, required this.template});

  @override
  State<ModifyRubricTemplateScreen> createState() => _ModifyRubricTemplateScreenState();
}

class _ModifyRubricTemplateScreenState extends State<ModifyRubricTemplateScreen> {

  // Largeur de la place de la poignée ≡, à gauche des lignes (l'aperçu
  // commence juste après)
  static const double _handleWidth = 34;

  // Taille de la ligne « Libellé : X/max » au-dessus des jauges (la même
  // que dans la rubrique)
  static const double _gaugeFontSize = 18;

  // Tuile survolée pendant un glissement : son champ, et le côté visé
  // (before : moitié gauche = avant elle) ; null = aucune
  ({String fieldId, bool before})? _tileDrop;

  /// Couleur des petits traits entre les cases d'une grille.
  static const Color separatorColor = Colors.grey;

  // Quelque chose est en train d'être glissé : les zones de dépôt entre
  // les lignes s'agrandissent (plus faciles à viser)
  bool _dragging = false;

  // Largeurs des cases pendant qu'on glisse un trait (id de grille →
  // largeurs) ; enregistrées quand on lâche
  final Map<String, List<double>> _liveWidths = {};

  // Onglet affiché (null = le premier ; voir _currentTab)
  String? _tabId;

  @override
  void initState() {
    super.initState();
    // Charge la structure (catégories + lignes) de la template
    Future.microtask(() {
      if (!mounted) return;
      context.read<RubricTemplateProvider>().loadStructure(widget.template.id);
    });
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final RubricTemplateProvider provider = context.watch<RubricTemplateProvider>();
    final RubricTab? tab = _currentTab(provider);
    final List<RubricCategory> categories = tab == null ? const [] : provider.getCategories(tab.id);

    // Fond : le fond des menus (background.jpg du thème) sur TOUT l'écran,
    // répété vers le bas si besoin (comme la rubrique) ; l'écran et sa
    // barre du haut sont transparents par-dessus
    return Stack(
      children: [
        const Positioned.fill(child: BandBackground(repeat: true)),
        _buildScaffold(provider, tab, categories),
      ],
    );
  }

  /// L'écran lui-même, transparent, posé sur le fond (voir build).
  Widget _buildScaffold(RubricTemplateProvider provider, RubricTab? tab, List<RubricCategory> categories) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.template.name),
        // Transparente, sans ombre ni teinte, même quand on fait défiler
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          // Barre d'outils : pour l'instant, un seul outil
          TextButton.icon(
            onPressed: tab == null ? null : () => _addCategory(tab),
            icon: const Icon(Icons.add),
            label: const Text('Catégorie'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTabBar(provider.getTabs(), tab),
          Expanded(
            // LayoutBuilder : la largeur de la page, pour donner à chaque
            // carte sa vraie largeur (1/3, 1/2, 2/3 ou pleine)
            child: LayoutBuilder(builder: (context, constraints) {
              const double padding = 24;
              final double total = constraints.maxWidth - 2 * padding;
              return ListView(
                padding: const EdgeInsets.all(padding),
                children: [
                  for (int c = 0; c < categories.length; c++) ...[
                    // Zone de dépôt d'une catégorie, au-dessus de celle-ci
                    _categoryGap(c),
                    // Les cartes restent les unes sous les autres, calées
                    // à gauche, à leur largeur dans la rubrique
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: _cardWidth(categories[c].width, total),
                        child: _buildCategory(categories[c], provider.getLines(categories[c].id)),
                      ),
                    ),
                  ],
                  _categoryGap(categories.length), // tout en bas
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  /// Largeur d'une carte de largeur [width] sur une page large de [total],
  /// le même calcul que dans la rubrique (RubricCardLayout) : la page est
  /// coupée en 6 parts, avec 16 px entre deux parts.
  double _cardWidth(RubricCardWidth width, double total) {
    const int parts = RubricCardWidth.totalParts;
    const double gap = 16; // (le même que RubricCardLayout)
    final double part = (total - gap * (parts - 1)) / parts;
    return part * width.parts + gap * (width.parts - 1);
  }

  /// L'onglet affiché : celui choisi, ou le premier (s'il a été supprimé,
  /// ou au départ). null seulement avant le chargement.
  RubricTab? _currentTab(RubricTemplateProvider provider) {
    final List<RubricTab> tabs = provider.getTabs();
    if (tabs.isEmpty) return null;
    return tabs.firstWhere((t) => t.id == _tabId, orElse: () => tabs.first);
  }


  //////////////////////////////////////////////////////
  //                BARRE D'ONGLETS                   //
  //////////////////////////////////////////////////////

  /// La barre d'onglets : un bouton par onglet (celui affiché est
  /// souligné en jaune), puis « + ». Elle défile si elle est trop longue.
  Widget _buildTabBar(List<RubricTab> tabs, RubricTab? current) {
    return Container(
      color: Colors.black26,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final RubricTab tab in tabs) _buildTab(tab, selected: tab.id == current?.id),
            IconButton(
              tooltip: 'Nouvel onglet',
              icon: const Icon(Icons.add),
              onPressed: _addTab,
            ),
          ],
        ),
      ),
    );
  }

  /// Un onglet de la barre.
  /// - clic : on voit ses catégories ;
  /// - clic droit : Renommer / Supprimer ;
  /// - on peut le glisser sur un autre onglet (il prend sa place) ;
  /// - on peut y déposer une catégorie d'un autre onglet (elle va en bas).
  Widget _buildTab(RubricTab tab, {required bool selected}) {
    // Ce qui est affiché (aussi pendant le glissement, sous la souris)
    Widget label(bool hovered) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            // Survolé par quelque chose qu'on peut y déposer : il s'allume
            color: hovered ? Colors.amber.withValues(alpha: 0.25) : null,
            border: Border(
              bottom: BorderSide(color: selected ? Colors.amber : Colors.transparent, width: 2),
            ),
          ),
          child: Text(
            tab.name,
            style: TextStyle(
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              color: selected ? Colors.amber : null,
            ),
          ),
        );

    return DragTarget<_Drag>(
      onWillAcceptWithDetails: (details) => switch (details.data) {
        _DragTab(tab: final dragged) => dragged.id != tab.id,
        _DragCategory(:final category) => category.tabId != tab.id,
        _ => false,
      },
      onAcceptWithDetails: (details) {
        switch (details.data) {
          case _DragTab(tab: final dragged): _dropTab(dragged, tab);
          case _DragCategory(:final category): _dropCategoryOnTab(category, tab);
          default: break;
        }
      },
      builder: (context, candidates, _) => Draggable<_Drag>(
        data: _DragTab(tab),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () => setState(() => _dragging = true),
        onDragEnd: (_) => setState(() => _dragging = false),
        feedback: Material(
          color: Colors.black87,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(tab.name, style: const TextStyle(color: Colors.amber)),
          ),
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => setState(() => _tabId = tab.id),
            onSecondaryTapUp: (details) => _showTabMenu(tab, details.globalPosition),
            child: label(candidates.isNotEmpty),
          ),
        ),
      ),
    );
  }

  /// Menu du clic droit d'un onglet. « Supprimer » est grisé s'il ne
  /// reste qu'un onglet.
  Future<void> _showTabMenu(RubricTab tab, Offset position) async {
    final bool isLast = context.read<RubricTemplateProvider>().getTabs().length <= 1;
    final String? choice = await _showMenuAt(
      position,
      const {'rename': 'Renommer', 'delete': 'Supprimer'},
      disabled: {if (isLast) 'delete'},
    );
    if (!mounted) return;
    switch (choice) {
      case 'rename': _renameTab(tab);
      case 'delete': _deleteTab(tab);
    }
  }

  /// « + » : demande le nom, ajoute l'onglet tout à droite et l'affiche.
  void _addTab() {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    showRubricNameDialog(
      context,
      title: 'Nouvel onglet',
      hint: "Nom de l'onglet",
      confirm: 'Créer',
      onSubmit: (name) async {
        final String? id = await provider.addTab(name);
        if (id != null && mounted) setState(() => _tabId = id);
      },
    );
  }

  void _renameTab(RubricTab tab) {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    showRubricNameDialog(
      context,
      title: "Renommer l'onglet",
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: tab.name,
      onSubmit: (name) => provider.renameTab(tab.id, name),
    );
  }

  /// Supprime un onglet ET ses catégories. Confirmation seulement si une
  /// rubrique a déjà écrit quelque chose dans un de ses champs.
  Future<void> _deleteTab(RubricTab tab) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    if (await provider.tabHasValues(tab.id)) {
      if (!mounted) return;
      final bool confirmed = await showRubricConfirmDialog(
        context,
        title: "Supprimer l'onglet « ${tab.name} » ?",
        message: 'Ses catégories seront supprimées avec lui. Des rubriques '
            'ont déjà rempli leurs champs : ces valeurs seront effacées. '
            'Cette action est irréversible.',
      );
      if (!confirmed) return;
    }
    await _run(() => provider.deleteTab(tab));
  }

  /// Dépôt de l'onglet [dragged] sur l'onglet [target] : il prend sa
  /// place dans la barre (les autres se décalent).
  void _dropTab(RubricTab dragged, RubricTab target) {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    final List<String> ids = [for (final RubricTab t in provider.getTabs()) t.id];
    final int to = ids.indexOf(target.id);
    if (to < 0 || !ids.remove(dragged.id)) return;
    ids.insert(to, dragged.id);
    setState(() => _dragging = false);
    _run(() => provider.saveTabOrder(ids));
  }

  /// Dépôt d'une catégorie sur un autre onglet : elle va tout en bas de
  /// cet onglet (on reste sur l'onglet affiché).
  void _dropCategoryOnTab(RubricCategory category, RubricTab tab) {
    setState(() => _dragging = false);
    _run(() => context.read<RubricTemplateProvider>().moveCategoryToTab(category.id, tab.id));
  }


  //////////////////////////////////////////////////////
  //                   CATÉGORIE                      //
  //////////////////////////////////////////////////////

  /// Une catégorie, dans sa carte, comme dans la rubrique (cadre en
  /// marbre, barre jaune sous le nom ; voir rubric_look.dart) :
  /// poignée + nom + largeur en petit, puis ses lignes en aperçu (avec une
  /// zone de dépôt entre chaque), puis « + Champ » et « + Tableau ».
  /// Clic droit sur le titre : Renommer / Largeur / Supprimer.
  Widget _buildCategory(RubricCategory category, List<RubricLine> lines) {
    return RubricCardBox(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onSecondaryTapUp: (details) => _showCategoryMenu(category, details.globalPosition),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _handle(_DragCategory(category), category.name, size: 24),
                  Flexible(
                    child: Text(
                      category.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.amber),
                    ),
                  ),
                  // Largeur de sa carte, en petit
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      category.width.label,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                ],
              ),
              // Barre jaune sous le nom, comme dans la rubrique
              const RubricCategoryBar(),
            ],
          ),
        ),
        // LayoutBuilder : la largeur de la carte, pour aligner les réponses
        // comme dans la rubrique (sans la place de la poignée des lignes)
        LayoutBuilder(builder: (context, constraints) {
          final Map<String, double> columns =
              rubricAnswerColumns(context, lines, constraints.maxWidth - _handleWidth);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _buildLines(category, lines, columns),
          );
        }),
        // Ajouter une ligne
        Padding(
          padding: const EdgeInsets.only(left: _handleWidth),
          child: Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => _addField(category),
                icon: const Icon(Icons.add),
                label: const Text('Champ'),
              ),
              TextButton.icon(
                onPressed: () => _addGrid(category),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('Tableau'),
              ),
            ],
          ),
        ),
      ],
      ),
    );
  }

  /// Les lignes d'une catégorie, en aperçu, avec une zone de dépôt avant
  /// chaque ligne et tout en bas. Comme dans la rubrique, les tuiles qui
  /// se suivent sont réunies côte à côte (passent à la ligne quand il n'y
  /// a plus de place, espaces égaux) ; entre deux tuiles il n'y a pas de
  /// zone de dépôt : on dépose SUR une tuile (moitié gauche = avant elle,
  /// moitié droite = après elle).
  /// [columns] : où commencent les réponses des textes et menus (voir
  /// rubricAnswerColumns).
  List<Widget> _buildLines(RubricCategory category, List<RubricLine> lines, Map<String, double> columns) {
    final List<Widget> widgets = [];
    int i = 0;
    while (i < lines.length) {
      widgets.add(_lineGap(category.id, i)); // zone de dépôt avant la ligne n° i
      final RubricLine line = lines[i];

      // Une série de tuiles : on les prend toutes (lignes i, i+1…)
      if (line is RubricFieldLine && line.field.isTile) {
        final List<Widget> tiles = [];
        while (i < lines.length) {
          final RubricLine next = lines[i];
          if (next is! RubricFieldLine || !next.field.isTile) break;
          tiles.add(_buildTileItem(category.id, i, next.field));
          i++;
        }
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 8,
            runSpacing: 8,
            children: tiles,
          ),
        ));
        continue;
      }

      widgets.add(switch (line) {
        RubricFieldLine(:final field) => _buildField(field, columns[field.id]),
        final RubricGridLine grid => _buildGrid(category, grid),
      });
      i++;
    }
    widgets.add(_lineGap(category.id, lines.length)); // en bas de la catégorie
    return widgets;
  }

  /// Menu du clic droit d'une catégorie.
  Future<void> _showCategoryMenu(RubricCategory category, Offset position) async {
    final String? choice = await _showMenuAt(position, const {
      'rename': 'Renommer',
      'width': 'Largeur…',
      'delete': 'Supprimer',
    });
    if (!mounted) return;
    switch (choice) {
      case 'rename': _renameCategory(category);
      case 'width': _changeWidth(category);
      case 'delete': _deleteCategory(category);
    }
  }

  /// « Largeur… » : largeur de la carte de la catégorie dans la rubrique.
  Future<void> _changeWidth(RubricCategory category) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    final RubricCardWidth? width = await showRubricWidthDialog(context, current: category.width);
    if (width == null || width == category.width) return;
    await _run(() => provider.setCategoryWidth(category, width));
  }

  /// « + Catégorie » : demande le nom, ajoute la catégorie tout en bas de
  /// l'onglet affiché [tab].
  void _addCategory(RubricTab tab) {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    showRubricNameDialog(
      context,
      title: 'Nouvelle catégorie',
      hint: 'Nom de la catégorie',
      confirm: 'Créer',
      onSubmit: (name) => provider.addCategory(tab.id, name),
    );
  }

  void _renameCategory(RubricCategory category) {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    showRubricNameDialog(
      context,
      title: 'Renommer la catégorie',
      hint: 'Nouveau nom',
      confirm: 'Renommer',
      initial: category.name,
      onSubmit: (name) => provider.renameCategory(category.id, name),
    );
  }

  /// Supprime une catégorie et ses lignes. Confirmation seulement si une
  /// rubrique a déjà écrit quelque chose dans un de ses champs.
  Future<void> _deleteCategory(RubricCategory category) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    if (await provider.categoryHasValues(category.id)) {
      if (!mounted) return;
      final bool confirmed = await showRubricConfirmDialog(
        context,
        title: 'Supprimer la catégorie « ${category.name} » ?',
        message: 'Des rubriques ont déjà rempli ses champs : '
            'ces valeurs seront effacées. Cette action est irréversible.',
      );
      if (!confirmed) return;
    }
    await _run(() => provider.deleteCategory(category.id));
  }


  //////////////////////////////////////////////////////
  //                  CHAMP SEUL                      //
  //////////////////////////////////////////////////////

  /// Un champ seul sur sa ligne (pas une tuile) : la poignée ≡ à gauche,
  /// puis l'aperçu du champ tel qu'il apparaîtra dans la rubrique (voir
  /// _previewLine), et son type en petit gris juste dessous.
  /// [column] : où commence la réponse d'un texte ou d'un menu (voir
  /// rubricAnswerColumns).
  /// Clic droit : Modifier / Supprimer.
  Widget _buildField(RubricField field, [double? column]) {
    return GestureDetector(
      onSecondaryTapUp: (details) => _showFieldMenu(field, details.globalPosition),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: _handleWidth, child: _handle(_DragField(field), field.label)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _previewLine(field, column),
                _typeText(field),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Le type d'un champ, en petit gris, sous son aperçu.
  Widget _typeText(RubricField field, {TextAlign align = TextAlign.start}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        _typeLabel(field),
        textAlign: align,
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
    );
  }

  /// Une tuile, dans sa série (voir _buildLines) : la petite poignée ≡
  /// au-dessus, l'aperçu de la tuile, son type en petit gris dessous.
  /// On peut y déposer un champ ou un tableau : moitié gauche = il va
  /// avant cette tuile (ligne n° [index]), moitié droite = après elle. Un
  /// trait jaune, du côté visé, montre où il ira.
  /// Clic droit : Modifier / Supprimer.
  Widget _buildTileItem(String categoryId, int index, RubricField field) {
    // Builder : son « context » donne la place de la tuile à l'écran, pour
    // savoir de quel côté est la souris
    return Builder(builder: (tileContext) {
      // Moitié gauche (true) ou droite (false) de la tuile, pour une
      // position de la souris à l'écran
      bool isBefore(Offset global) {
        final RenderBox box = tileContext.findRenderObject() as RenderBox;
        return box.globalToLocal(global).dx < box.size.width / 2;
      }

      return DragTarget<_Drag>(
        // Un champ (pas elle-même) ou un tableau
        onWillAcceptWithDetails: (details) => switch (details.data) {
          _DragField(field: final dragged) => dragged.id != field.id,
          _DragGrid() => true,
          _ => false,
        },
        // La souris bouge au-dessus : on retient le côté visé
        onMove: (details) {
          final bool before = isBefore(details.offset);
          if (_tileDrop?.fieldId != field.id || _tileDrop?.before != before) {
            setState(() => _tileDrop = (fieldId: field.id, before: before));
          }
        },
        onLeave: (_) {
          if (_tileDrop?.fieldId == field.id) setState(() => _tileDrop = null);
        },
        onAcceptWithDetails: (details) {
          final bool before = isBefore(details.offset);
          setState(() => _tileDrop = null);
          _dropOnLine(details.data, categoryId, before ? index : index + 1);
        },
        builder: (context, candidates, _) {
          // Survolée : trait jaune du côté où ira ce qu'on dépose
          final bool hovered = candidates.isNotEmpty && _tileDrop?.fieldId == field.id;
          final BorderSide mark = const BorderSide(color: Colors.amber, width: 3);
          return Container(
            decoration: BoxDecoration(
              border: Border(
                left: hovered && _tileDrop!.before ? mark : BorderSide.none,
                right: hovered && !_tileDrop!.before ? mark : BorderSide.none,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onSecondaryTapUp: (details) => _showFieldMenu(field, details.globalPosition),
              child: SizedBox(
                width: RubricTile.size,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _handle(_DragField(field), field.label, size: 16),
                    _previewTile(field),
                    const SizedBox(height: 2),
                    _typeText(field, align: TextAlign.center),
                  ],
                ),
              ),
            ),
          );
        },
      );
    });
  }

  /// Menu du clic droit d'un champ (seul ou dans une colonne de tableau).
  Future<void> _showFieldMenu(RubricField field, Offset position) async {
    final String? choice = await _showMenuAt(position, const {
      'edit': 'Modifier',
      'delete': 'Supprimer',
    });
    if (!mounted) return;
    switch (choice) {
      case 'edit': _editField(field);
      case 'delete': _deleteField(field);
    }
  }

  /// Fenêtre de création d'un champ : en bas de [category], ou dans la
  /// case [cell] de la grille [gridId].
  /// Un menu déroulant créé : sa fenêtre se rouvre aussitôt en
  /// « Modifier », pour y ajouter ses choix.
  Future<void> _addField(RubricCategory category, {String? gridId, int? cell}) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    String? createdChoiceField; // id du menu déroulant créé (sinon null)
    await showRubricFieldDialog(
      context,
      onSubmit: (s) async {
        final String id = await provider.addField(category.id,
            label: s.label, type: s.type, unit: s.unit, style: s.style, smallType: s.smallType,
            shapePath: s.shapePath, photoWidth: s.photoWidth, gaugeMax: s.gaugeMax,
            calendarId: s.calendarId, gridId: gridId, cell: cell);
        if (s.type == RubricFieldType.choice) createdChoiceField = id;
      },
    );
    _reopenForChoices(createdChoiceField);
  }

  /// Rouvre la fenêtre « Modifier » du menu déroulant [fieldId] (juste
  /// créé, ou juste devenu menu déroulant) pour ajouter ses choix.
  void _reopenForChoices(String? fieldId) {
    if (fieldId == null || !mounted) return;
    final RubricField? field = context.read<RubricTemplateProvider>().findField(fieldId);
    if (field != null) _editField(field);
  }

  /// « Modifier » : la même fenêtre, préremplie.
  /// On demande d'abord confirmation si des rubriques ont déjà une valeur
  /// qui serait effacée :
  /// - passage vers / depuis Photo, ou forme / largeur de photo changée ;
  /// - passage vers / depuis Date, ou calendrier changé ;
  /// - petite valeur retirée.
  Future<void> _editField(RubricField field) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    bool becameChoice = false; // devenu menu déroulant : on rouvre pour les choix
    await showRubricFieldDialog(
      context,
      initial: field,
      onSubmit: (s) async {
        final bool clears = provider.updateClearsValues(field,
            type: s.type, shapePath: s.shapePath, photoWidth: s.photoWidth,
            calendarId: s.calendarId);
        if (clears && await provider.fieldHasValues(field.id)) {
          if (!mounted) return;
          final bool confirmed = await showRubricConfirmDialog(
            context,
            title: 'Effacer les valeurs de « ${field.label} » ?',
            message: field.type == RubricFieldType.photo && s.type == RubricFieldType.photo
                ? 'Des rubriques ont déjà une photo dans ce champ : avec une autre '
                    'forme ou une autre largeur, elles seront supprimées. '
                    'Cette action est irréversible.'
                : 'Des rubriques ont déjà rempli ce champ : avec ce nouveau '
                    '${field.type == s.type ? 'calendrier' : 'type'}, '
                    'ces valeurs seront effacées. Cette action est irréversible.',
          );
          if (!confirmed) return;
        }
        final RubricField? small = field.small;
        final bool removesSmall = s.type.canHaveSmall && s.smallType == null && small != null;
        if (removesSmall && await provider.fieldHasValues(small.id)) {
          if (!mounted) return;
          final bool confirmed = await showRubricConfirmDialog(
            context,
            title: 'Retirer la petite valeur ?',
            message: 'Des rubriques ont déjà rempli cette petite valeur : '
                'ces valeurs seront effacées. Cette action est irréversible.',
          );
          if (!confirmed) return;
        }
        await provider.updateField(field,
            label: s.label, type: s.type, unit: s.unit, style: s.style, smallType: s.smallType,
            shapePath: s.shapePath, photoWidth: s.photoWidth, gaugeMax: s.gaugeMax,
            calendarId: s.calendarId);
        becameChoice = s.type == RubricFieldType.choice && field.type != RubricFieldType.choice;
      },
    );
    if (becameChoice) _reopenForChoices(field.id);
  }

  /// Le type d'un champ, en petit : « Nombre », « Nombre · Tuile »,
  /// « Nombre · Tuile + Texte simple », « Photo · square · 150 px »…
  String _typeLabel(RubricField field) {
    if (field.type == RubricFieldType.photo) {
      return '${field.type.label} · ${ShapeCatalog.nameOf(field.photoShape)} · ${field.photoWidthPx} px';
    }
    if (field.type == RubricFieldType.gauge) {
      return '${field.type.label} · max ${field.gaugeMaxValue}';
    }
    if (field.type == RubricFieldType.date) {
      return '${field.type.label} · ${field.calendarName ?? 'calendrier à choisir'}';
    }
    if (field.type == RubricFieldType.choice) {
      final int n = field.choices.length;
      return '${field.type.label} · ${field.style.label} · $n choix';
    }
    final StringBuffer text = StringBuffer(field.type.label);
    if (field.type.canBeTile) text.write(' · ${field.style.label}');
    final RubricField? small = field.shownSmall;
    if (small != null) text.write(' + ${small.type.label}');
    return text.toString();
  }

  /// Supprime un champ. Confirmation seulement si une rubrique a déjà
  /// écrit quelque chose dedans.
  Future<void> _deleteField(RubricField field) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    if (await provider.fieldHasValues(field.id)) {
      if (!mounted) return;
      final bool confirmed = await showRubricConfirmDialog(
        context,
        title: 'Supprimer le champ « ${field.label} » ?',
        message: 'Des rubriques ont déjà rempli ce champ : '
            'ces valeurs seront effacées. Cette action est irréversible.',
      );
      if (!confirmed) return;
    }
    await _run(() => provider.deleteField(field.id));
  }


  //////////////////////////////////////////////////////
  //           TABLEAU (« grille » dans le code)      //
  //////////////////////////////////////////////////////

  // Trait sous les libellés et entre les lignes d'un tableau (le même que
  // dans la rubrique)
  static final Color _tableLine = Colors.grey.shade700;
  // Taille des libellés du tableau (la même que dans la rubrique)
  static const double _tableHeaderSize = 16;

  /// Un tableau : poignée, puis ses colonnes côte à côte, séparées par un
  /// petit trait gris (qu'on glisse pour régler les largeurs). En haut,
  /// le libellé de chaque colonne (avec sa poignée, et son type en petit
  /// gris dessous) ; en dessous, une ligne d'exemple en placeholders. Les
  /// vraies lignes s'ajoutent dans chaque rubrique (pas ici).
  /// Clic droit (hors d'un champ) : menu du tableau.
  Widget _buildGrid(RubricCategory category, RubricGridLine line) {
    final RubricGrid grid = line.grid;
    return GestureDetector(
      onSecondaryTapUp: (details) => _showGridMenu(category, grid, details.globalPosition),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _handleWidth,
            child: _handle(_DragGrid(grid), 'Tableau (${grid.columns} colonnes)'),
          ),
          Expanded(
            child: Container(
              // Léger fond : on voit où est la grille
              color: Colors.white.withValues(alpha: 0.03),
              child: LayoutBuilder(builder: (context, constraints) {
                final double total = constraints.maxWidth;
                final List<double> widths = _liveWidths[grid.id] ?? grid.cellWidths;
                // Position (en px) de chaque trait entre deux cases
                final List<double> edges = [];
                double x = 0;
                for (int c = 0; c < widths.length - 1; c++) {
                  x += widths[c] * total;
                  edges.add(x);
                }
                return Stack(
                  children: [
                    // Table : chaque ligne prend la hauteur de sa case la
                    // plus haute, et les traits verticaux vont jusqu'en bas.
                    // 1re ligne : les libellés (comme en haut du tableau de
                    // la rubrique) ; 2e ligne : un exemple de ligne, en
                    // placeholders. Fin trait foncé sous chacune, comme
                    // dans la rubrique.
                    Table(
                      columnWidths: {
                        for (int c = 0; c < widths.length; c++) c: FractionColumnWidth(widths[c]),
                      },
                      border: TableBorder(
                        verticalInside: const BorderSide(color: separatorColor),
                        horizontalInside: BorderSide(color: _tableLine),
                        bottom: BorderSide(color: _tableLine),
                      ),
                      children: [
                        TableRow(children: [
                          for (int c = 0; c < grid.columns; c++) _buildHeaderCell(category, line, c),
                        ]),
                        TableRow(children: [
                          for (int c = 0; c < grid.columns; c++) _buildSampleCell(line, c),
                        ]),
                      ],
                    ),
                    // Les traits, qu'on attrape pour régler les largeurs
                    for (int c = 0; c < edges.length; c++)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        left: edges[c] - 4,
                        width: 8,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.resizeColumn,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (details) =>
                                _resizeCells(grid, c, details.delta.dx / total),
                            onHorizontalDragEnd: (_) => _saveWidths(grid),
                          ),
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  /// Une case du tableau, de la colonne n° [cell] : on peut y déposer un
  /// champ (case déjà prise : les deux champs échangent leur place). Elle
  /// s'allume quand un champ la survole. [child] : ce qu'elle montre.
  Widget _cellTarget(RubricGridLine line, int cell, Widget child) {
    final RubricField? field = line.cells[cell];
    return DragTarget<_Drag>(
      // Seulement un champ, et pas celui qui y est déjà
      onWillAcceptWithDetails: (details) =>
          details.data is _DragField && (details.data as _DragField).field.id != field?.id,
      onAcceptWithDetails: (details) =>
          _dropOnCell((details.data as _DragField).field, line.grid.id, cell),
      builder: (context, candidates, _) => Container(
        // Un champ survole la case : elle s'allume
        color: candidates.isNotEmpty ? Colors.amber.withValues(alpha: 0.25) : null,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: child,
      ),
    );
  }

  /// Le haut d'une colonne : le libellé de son champ, centré, en gras
  /// (comme dans la rubrique), avec sa poignée ≡ devant et son type en
  /// petit gris dessous ; ou un « + » si la colonne est vide.
  /// Clic droit sur le champ : Modifier / Supprimer.
  Widget _buildHeaderCell(RubricCategory category, RubricGridLine line, int cell) {
    final RubricField? field = line.cells[cell];
    return _cellTarget(
      line,
      cell,
      field == null
          ? Center(
              child: IconButton(
                tooltip: 'Champ dans cette colonne',
                icon: const Icon(Icons.add),
                onPressed: () => _addField(category, gridId: line.grid.id, cell: cell),
              ),
            )
          : GestureDetector(
              onSecondaryTapUp: (details) => _showFieldMenu(field, details.globalPosition),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _handle(_DragField(field), field.label, size: 16),
                      Expanded(
                        child: Text(
                          field.label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: _tableHeaderSize, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  _typeText(field, align: TextAlign.center),
                ],
              ),
            ),
    );
  }

  /// La case de la ligne d'exemple, dans la colonne n° [cell] : le
  /// placeholder de son champ, placé comme dans la rubrique (voir
  /// _previewCell) ; rien si la colonne est vide.
  Widget _buildSampleCell(RubricGridLine line, int cell) {
    final RubricField? field = line.cells[cell];
    return _cellTarget(
      line,
      cell,
      field == null ? const SizedBox(height: 32) : _previewCell(field),
    );
  }

  /// Menu du clic droit d'un tableau.
  Future<void> _showGridMenu(RubricCategory category, RubricGrid grid, Offset position) async {
    final String? choice = await _showMenuAt(position, const {
      'columns': 'Nombre de colonnes…',
      'equal': 'Colonnes égales',
      'delete': 'Supprimer le tableau',
    });
    if (!mounted) return;
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    switch (choice) {
      case 'columns':
        _changeColumns(category, grid);
      case 'equal':
        await _run(() => provider.setGridWidths(grid, null));
      case 'delete':
        _deleteGrid(grid);
    }
  }

  /// « Nombre de colonnes… » (au plus celui permis par la largeur de la
  /// catégorie). En moins : les colonnes de droite sont supprimées avec
  /// leur champ ; confirmation si des rubriques y ont écrit.
  Future<void> _changeColumns(RubricCategory category, RubricGrid grid) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    final int? columns = await showRubricColumnsDialog(context,
        max: RubricGrid.maxColumnsFor(category.width), current: grid.columns);
    if (columns == null || columns == grid.columns) return;
    if (columns < grid.columns) {
      // Des valeurs dans les colonnes qui partent ?
      bool hasValues = false;
      for (final String fieldId in await provider.fieldsBeyond(grid, columns)) {
        if (await provider.fieldHasValues(fieldId)) hasValues = true;
      }
      if (hasValues) {
        if (!mounted) return;
        final bool confirmed = await showRubricConfirmDialog(
          context,
          title: 'Supprimer les colonnes en trop ?',
          message: 'Des rubriques ont déjà rempli les colonnes retirées : leurs champs '
              'et ces valeurs seront effacés. Cette action est irréversible.',
        );
        if (!confirmed) return;
      }
    }
    await _run(() => provider.setGridColumns(grid, columns));
  }

  /// « + Tableau » : nombre de colonnes (au plus celui permis par la
  /// largeur de la catégorie), puis un tableau vide en bas.
  Future<void> _addGrid(RubricCategory category) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    final int? columns =
        await showRubricColumnsDialog(context, max: RubricGrid.maxColumnsFor(category.width));
    if (columns == null) return;
    await _run(() => provider.addGrid(category.id, columns));
  }

  /// « Supprimer le tableau » : le tableau et ses champs. Confirmation
  /// seulement si une rubrique a déjà écrit dans un de ses champs.
  Future<void> _deleteGrid(RubricGrid grid) async {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    if (await provider.gridHasValues(grid.id)) {
      if (!mounted) return;
      final bool confirmed = await showRubricConfirmDialog(
        context,
        title: 'Supprimer ce tableau ?',
        message: 'Des rubriques ont déjà rempli ses lignes : '
            'ces valeurs seront effacées. Cette action est irréversible.',
      );
      if (!confirmed) return;
    }
    await _run(() => provider.deleteGrid(grid.id));
  }

  /// On glisse le trait entre la case [left] et la suivante, de [delta]
  /// (en part de la ligne) : l'une grandit, l'autre rétrécit d'autant.
  /// Aucune case ne descend sous RubricGrid.minWidth.
  void _resizeCells(RubricGrid grid, int left, double delta) {
    final List<double> widths = List.of(_liveWidths[grid.id] ?? grid.cellWidths);
    final double pair = widths[left] + widths[left + 1];
    final double newLeft = (widths[left] + delta).clamp(RubricGrid.minWidth, pair - RubricGrid.minWidth);
    widths[left] = newLeft;
    widths[left + 1] = pair - newLeft;
    setState(() => _liveWidths[grid.id] = widths);
  }

  /// On lâche le trait : les largeurs sont enregistrées.
  void _saveWidths(RubricGrid grid) {
    final List<double>? widths = _liveWidths.remove(grid.id);
    if (widths == null) return;
    _run(() => context.read<RubricTemplateProvider>().setGridWidths(grid, widths));
  }


  //////////////////////////////////////////////////////
  //          APERÇU (PLACEHOLDERS DES CHAMPS)        //
  //////////////////////////////////////////////////////

  // Chaque champ est montré comme dans la rubrique, avec à la place de
  // la valeur :
  // - nombre : « X » (petite valeur : « x ») ;
  // - texte : « texte » ;
  // - menu déroulant : « — » ;
  // - date : « date » ;
  // - jauge : pleine, « max/max » au-dessus de la barre remplie ;
  // - photo : sa forme en gris, à sa largeur, avec une icône photo.

  /// Un champ seul sur sa ligne (pas une tuile), placé comme dans la
  /// rubrique : [column] = où commence la réponse d'un texte ou d'un menu
  /// (voir rubricAnswerColumns).
  Widget _previewLine(RubricField field, double? column) {
    // (Toujours donnée pour un texte ou un menu ; 160 px par sécurité)
    final double answerAt = column ?? 160;
    const TextStyle bold = TextStyle(fontWeight: FontWeight.bold);
    final Widget content = switch (field.type) {
      // Photo : la forme seule, centrée (pas de libellé)
      RubricFieldType.photo => _previewPhoto(field),
      // Jauge : « Libellé : X/max » centré au-dessus de la barre
      RubricFieldType.gauge => _previewGauge(field),
      // Nombre : « Libellé : » à gauche, la boîte « X » à droite
      RubricFieldType.number => Row(
          children: [
            Expanded(child: Text('${field.label} :', style: bold)),
            _previewNumber(field),
          ],
        ),
      // Menu déroulant : libellé, puis « — » à answerAt
      RubricFieldType.choice => Row(
          children: [
            SizedBox(width: answerAt, child: Text(rubricLineLabel(field), style: bold)),
            const Text('—'),
          ],
        ),
      // Date : « Libellé : », puis « date » à answerAt
      RubricFieldType.date => Row(
          children: [
            SizedBox(width: answerAt, child: Text(rubricLineLabel(field), style: bold)),
            const Text('date'),
          ],
        ),
      // Texte : « Libellé : », puis « texte » à answerAt
      _ => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: answerAt, child: Text(rubricLineLabel(field), style: bold)),
            const Expanded(child: Text('texte')),
          ],
        ),
    };
    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: content);
  }

  /// Une tuile en aperçu (voir RubricTile / RubricChoiceTile) : « X » (et
  /// son unité), « x » dans le rond s'il y a une petite valeur ; « — »
  /// pour un menu déroulant.
  Widget _previewTile(RubricField field) {
    if (field.type == RubricFieldType.choice) {
      return RubricChoiceTile(label: field.label, child: const Text('—'));
    }
    final String unit = field.unit ?? '';
    return RubricTile(
      label: field.label,
      value: RubricTile.valueText(unit.isEmpty ? 'X' : 'X $unit'),
      small: field.shownSmall == null ? null : RubricTile.smallText('x'),
    );
  }

  /// La valeur d'un champ dans la ligne d'exemple d'un tableau, placée
  /// comme dans la rubrique : nombre, menu et photo centrés, texte sur
  /// toute la largeur, tuile à gauche ; une jauge sans son libellé (il
  /// est en haut).
  Widget _previewCell(RubricField field) {
    Widget left(Widget child) => Align(alignment: Alignment.centerLeft, child: child);
    if (field.isTile) return left(_previewTile(field));
    return switch (field.type) {
      RubricFieldType.number => Center(child: _previewNumber(field)),
      RubricFieldType.choice => const Center(child: Text('—')),
      RubricFieldType.date => const Center(child: Text('date')),
      RubricFieldType.photo => _previewPhoto(field),
      RubricFieldType.gauge => _previewGauge(field, showLabel: false),
      _ => const Text('texte'),
    };
  }

  /// Un nombre en aperçu : « X » dans sa petite boîte encadrée, son unité,
  /// puis « (x) » s'il a une petite valeur (comme dans la rubrique).
  Widget _previewNumber(RubricField field) {
    final String unit = field.unit ?? '';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          // Assez large même pour un seul chiffre
          constraints: const BoxConstraints(minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.grey),
          ),
          child: const Text('X', textAlign: TextAlign.center),
        ),
        if (unit.isNotEmpty)
          Padding(padding: const EdgeInsets.only(left: 6), child: Text(unit)),
        if (field.shownSmall != null)
          const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Text('(x)', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ),
      ],
    );
  }

  /// Une jauge en aperçu, PLEINE (comme une jauge neuve, dont x vaut y) :
  /// au-dessus, centrés, « Libellé : » en gras puis « max/max »
  /// ([showLabel] false, dans un tableau : « max/max » seul, en taille
  /// normale) ; dessous, la barre remplie.
  Widget _previewGauge(RubricField field, {bool showLabel = true}) {
    final int max = field.gaugeMaxValue;
    final TextStyle style = TextStyle(fontSize: showLabel ? _gaugeFontSize : 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showLabel) ...[
              Flexible(
                child: Text(
                  '${field.label} :',
                  style: style.copyWith(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Text('$max/$max', style: style),
          ],
        ),
        const SizedBox(height: 4),
        RubricGaugeBar(value: max, max: max), // barre pleine
      ],
    );
  }

  /// Une photo en aperçu : sa forme en gris avec une icône photo au
  /// milieu, à la largeur réglée (plus petite si la place manque), la
  /// hauteur suit la forme. Centrée, ou calée à gauche ([centered] false,
  /// dans un tableau).
  Widget _previewPhoto(RubricField field, {bool centered = true}) {
    return LayoutBuilder(builder: (context, constraints) {
      final double width = math.min(field.photoWidthPx.toDouble(), constraints.maxWidth);
      return FutureBuilder<ShapeInfo>(
        future: ShapeCatalog.load(field.photoShape),
        builder: (context, snapshot) {
          final ShapeInfo? shape = snapshot.data;
          if (shape == null) return SizedBox(height: width); // forme pas encore chargée
          return Align(
            alignment: centered ? Alignment.center : Alignment.centerLeft,
            child: SizedBox(
              width: width,
              height: width / shape.aspectRatio,
              // Même rendu que les zones photo vides des fiches
              child: EmptyPhotoShape(image: MemoryImage(shape.bytes)),
            ),
          );
        },
      );
    });
  }


  //////////////////////////////////////////////////////
  //                GLISSER-DÉPOSER                   //
  //////////////////////////////////////////////////////

  /// La poignée ≡ : on l'attrape pour glisser [data]. Pendant le
  /// glissement, [label] suit la souris.
  Widget _handle(_Drag data, String label, {double size = 18}) {
    return Draggable<_Drag>(
      data: data,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () => setState(() => _dragging = true),
      onDragEnd: (_) => setState(() => _dragging = false),
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: Colors.black87,
          child: Text(label, style: const TextStyle(color: Colors.amber)),
        ),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.move,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(Icons.drag_handle, size: size),
        ),
      ),
    );
  }

  /// Zone de dépôt (fine bande qui s'allume au survol). [accepts] dit ce
  /// qu'elle accepte ; [onDrop] est appelé au dépôt.
  Widget _gap({required bool Function(_Drag) accepts, required void Function(_Drag) onDrop}) {
    return DragTarget<_Drag>(
      onWillAcceptWithDetails: (details) => accepts(details.data),
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidates, _) {
        final bool hovered = candidates.isNotEmpty;
        return SizedBox(
          // Plus haute pendant un glissement : plus facile à viser
          height: _dragging ? 16 : 6,
          child: Center(
            child: Container(height: 4, color: hovered ? Colors.amber : Colors.transparent),
          ),
        );
      },
    );
  }

  /// Zone de dépôt d'une catégorie, juste au-dessus de la catégorie n°
  /// [index] (ou tout en bas).
  Widget _categoryGap(int index) => _gap(
        accepts: (drag) => drag is _DragCategory,
        onDrop: (drag) => _dropCategory((drag as _DragCategory).category, index),
      );

  /// Zone de dépôt d'une ligne (champ ou grille), juste au-dessus de la
  /// ligne n° [index] de la catégorie [categoryId] (ou tout en bas).
  Widget _lineGap(String categoryId, int index) => _gap(
        accepts: (drag) => drag is _DragField || drag is _DragGrid,
        onDrop: (drag) => _dropOnLine(drag, categoryId, index),
      );

  /// L'organisation actuelle de l'onglet affiché, en copie modifiable (les
  /// cases des grilles aussi) : on la change, puis on l'enregistre.
  List<RubricCategoryLines> _currentLayout() {
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();
    final RubricTab? tab = _currentTab(provider);
    if (tab == null) return [];
    return [
      for (final RubricCategory category in provider.getCategories(tab.id))
        (
          categoryId: category.id,
          lines: [
            for (final RubricLine line in provider.getLines(category.id))
              switch (line) {
                RubricFieldLine() => line,
                RubricGridLine(:final grid, :final cells) => RubricGridLine(grid, List.of(cells)),
              },
          ],
        ),
    ];
  }

  /// Où est le champ [fieldId] : n° de catégorie, n° de ligne, et n° de
  /// case s'il est dans une grille (null sinon).
  ({int category, int line, int? cell})? _findField(List<RubricCategoryLines> layout, String fieldId) {
    for (int c = 0; c < layout.length; c++) {
      final List<RubricLine> lines = layout[c].lines;
      for (int l = 0; l < lines.length; l++) {
        switch (lines[l]) {
          case RubricFieldLine(:final field):
            if (field.id == fieldId) return (category: c, line: l, cell: null);
          case RubricGridLine(:final cells):
            final int cell = cells.indexWhere((f) => f?.id == fieldId);
            if (cell >= 0) return (category: c, line: l, cell: cell);
        }
      }
    }
    return null;
  }

  /// Où est la grille [gridId] : n° de catégorie et n° de ligne.
  ({int category, int line})? _findGrid(List<RubricCategoryLines> layout, String gridId) {
    for (int c = 0; c < layout.length; c++) {
      final int l = layout[c].lines.indexWhere((line) => line is RubricGridLine && line.grid.id == gridId);
      if (l >= 0) return (category: c, line: l);
    }
    return null;
  }

  /// Dépôt d'un champ ou d'une grille entre deux lignes : avant la ligne
  /// n° [index] de la catégorie [categoryId].
  void _dropOnLine(_Drag drag, String categoryId, int index) {
    final List<RubricCategoryLines> layout = _currentLayout();
    final int target = layout.indexWhere((entry) => entry.categoryId == categoryId);
    if (target < 0) return;

    final RubricLine moved;
    switch (drag) {
      case _DragField(:final field):
        final position = _findField(layout, field.id);
        if (position == null) return;
        if (position.cell == null) {
          // Champ seul : on retire sa ligne
          layout[position.category].lines.removeAt(position.line);
          // (Retirée au-dessus de l'endroit visé : tout remonte d'une ligne)
          if (position.category == target && position.line < index) index--;
        } else {
          // Champ dans une case : la case devient vide
          (layout[position.category].lines[position.line] as RubricGridLine).cells[position.cell!] = null;
        }
        moved = RubricFieldLine(field);
      case _DragGrid(:final grid):
        final position = _findGrid(layout, grid.id);
        if (position == null) return;
        moved = layout[position.category].lines.removeAt(position.line);
        if (position.category == target && position.line < index) index--;
      case _DragCategory() || _DragTab():
        return; // (refusé par la zone)
    }
    layout[target].lines.insert(index, moved);
    _saveLayout(layout);
  }

  /// Dépôt d'un champ dans la case [cell] de la grille [gridId]. Case
  /// déjà prise : le champ qui y était prend la place de celui déposé.
  void _dropOnCell(RubricField field, String gridId, int cell) {
    final List<RubricCategoryLines> layout = _currentLayout();
    final source = _findField(layout, field.id);
    final gridPosition = _findGrid(layout, gridId);
    if (source == null || gridPosition == null) return;
    final RubricGridLine targetGrid =
        layout[gridPosition.category].lines[gridPosition.line] as RubricGridLine;
    final RubricField? occupant = targetGrid.cells[cell];
    if (occupant?.id == field.id) return; // déjà là

    // 1. Le champ quitte sa place
    final List<RubricLine> sourceLines = layout[source.category].lines;
    if (source.cell == null) {
      sourceLines.removeAt(source.line);
    } else {
      (sourceLines[source.line] as RubricGridLine).cells[source.cell!] = null;
    }
    // 2. Il va dans la case
    targetGrid.cells[cell] = field;
    // 3. Échange : l'ancien occupant prend la place laissée libre
    if (occupant != null) {
      if (source.cell == null) {
        sourceLines.insert(source.line, RubricFieldLine(occupant));
      } else {
        (sourceLines[source.line] as RubricGridLine).cells[source.cell!] = occupant;
      }
    }
    _saveLayout(layout);
  }

  /// Dépôt d'une catégorie juste au-dessus de la catégorie n° [index]
  /// (elle emmène toutes ses lignes).
  void _dropCategory(RubricCategory category, int index) {
    final List<RubricCategoryLines> layout = _currentLayout();
    final int from = layout.indexWhere((entry) => entry.categoryId == category.id);
    if (from < 0) return;
    final RubricCategoryLines entry = layout.removeAt(from);
    if (from < index) index--; // retirée au-dessus : tout remonte
    layout.insert(index, entry);
    _saveLayout(layout);
  }

  Future<void> _saveLayout(List<RubricCategoryLines> layout) async {
    // Le glissement est fini (au cas où la poignée de départ a disparu
    // de l'écran avec le déplacement : elle ne préviendrait plus)
    setState(() => _dragging = false);
    final RubricTemplateProvider provider = context.read<RubricTemplateProvider>();

    // Un champ qui entre dans un tableau, en sort, ou change de tableau
    // perd ses valeurs : confirmation si des rubriques en ont
    final List<RubricField> moved = RubricTemplateService.changesContainer(layout);
    final List<String> withValues = [];
    for (final RubricField field in moved) {
      if (await provider.fieldHasValues(field.id)) withValues.add(field.label);
    }
    if (withValues.isNotEmpty) {
      if (!mounted) return;
      final bool confirmed = await showRubricConfirmDialog(
        context,
        title: 'Effacer les valeurs de « ${withValues.join(' », « ')} » ?',
        message: 'Un champ qui entre dans un tableau, en sort ou change de tableau '
            'perd ce que les rubriques y avaient écrit. Cette action est irréversible.',
      );
      if (!confirmed) return;
    }
    await _run(() => provider.saveLayout(layout));
  }


  //////////////////////////////////////////////////////
  //                    OUTILS                        //
  //////////////////////////////////////////////////////

  /// Petit menu à l'endroit du clic droit. [items] : valeur → texte ;
  /// [disabled] : valeurs grisées (pas cliquables).
  /// Retourne la valeur choisie (null si fermé sans choisir).
  Future<String?> _showMenuAt(Offset position, Map<String, String> items,
      {Set<String> disabled = const {}}) {
    return showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      items: [
        for (final MapEntry<String, String> item in items.entries)
          PopupMenuItem(
            value: item.key,
            enabled: !disabled.contains(item.key),
            child: Text(item.value),
          ),
      ],
    );
  }

  /// Lance une action ; en cas d'erreur, affiche le message en bas.
  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }
}
