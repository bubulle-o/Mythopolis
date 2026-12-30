import 'dart:ui' show AppExitResponse; // réponse à la fermeture de l'appli

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/providers/page_provider.dart';
import 'package:mythopolis/screens/modify_template_screen.dart';
import 'package:mythopolis/services/sheet_template_service.dart';
import 'package:mythopolis/screens/page_management_mixin.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/page_canvas.dart';
import 'package:mythopolis/screens/widgets/page_panel.dart';
import 'package:mythopolis/screens/widgets/save_before_leaving.dart';
import 'package:mythopolis/providers/text_zone_provider.dart';
import 'package:mythopolis/screens/widgets/template_page_picker_dialog.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//                   WIDGET PRINCIPAL               //
//////////////////////////////////////////////////////

/// Écran d'une fiche, en lecture ou en édition (un seul écran, un bouton
/// pour basculer).
///
/// - lecture  : rendu final, on navigue entre les pages (flèches en bas
///              ou panneau des pages) ;
/// - édition  : en plus, on gère les pages (ajout depuis la template,
///              duplication, suppression, réorganisation). Le remplissage
///              des zones arrive à l'étape suivante.
class SheetScreen extends StatefulWidget {
  final Sheet sheet;
  /// true : ouverture directe en édition (fiche tout juste créée).
  final bool startInEditMode;

  const SheetScreen({super.key, required this.sheet, this.startInEditMode = false});

  @override
  State<SheetScreen> createState() => _SheetScreenState();
}

// PageManagementMixin : currentPage, duplication, suppression,
// réorganisation des pages (commun avec l'éditeur de template)
// RouteAware : prévenu quand la fiche redevient visible (voir didPopNext)
class _SheetScreenState extends State<SheetScreen> with PageManagementMixin, RouteAware {
  late bool _isEditing = widget.startInEditMode;
  bool _showPagePanel = false;

  /// Fiche du tutoriel : lecture seule, sans crayon.
  bool get _isLocked => isTutorialId(widget.sheet.id);

  /// La template d'où vient la fiche, pour le bouton « Modifier la
  /// template ». null : pas encore chargée, ou supprimée (bouton caché).
  SheetTemplate? _template;

  /// Prévenu quand on ferme l'appli : un texte pas enregistré est signalé.
  late final AppLifecycleListener _exitListener;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // Ouverture = « dernière modification » (tri des dossiers)
    LastModified.touch('sheets', widget.sheet.id);
    // Charge les pages de la fiche
    Future.microtask(_loadPages);
    _loadTemplate();
    _exitListener = AppLifecycleListener(
      onExitRequested: () async => await _saveTexts()
          ? AppExitResponse.exit // l'appli se ferme
          : AppExitResponse.cancel, // « Rester » : elle reste ouverte
    );
  }

  /// Charge la template de la fiche (si elle existe encore).
  Future<void> _loadTemplate() async {
    final String? templateId = widget.sheet.templateId;
    // Template supprimée, ou du tutoriel (elle ne se modifie pas)
    if (templateId == null || isTutorialId(templateId)) return;
    try {
      final SheetTemplate template = await SheetTemplateService().loadTemplate(templateId);
      if (mounted) setState(() => _template = template);
    } catch (_) {
      // Template introuvable : le bouton reste caché
    }
  }

  /// Charge (ou recharge) les pages de la fiche dans PageProvider.
  void _loadPages() {
    if (mounted) context.read<PageProvider>().loadPagesFromSheet(widget.sheet.id);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    subscribeToRouteObserver(this, context);
  }

  @override
  void dispose() {
    _exitListener.dispose();
    appRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// La fiche redevient visible (l'écran ouvert par-dessus, ex. une autre
  /// fiche suivie par un lien, vient d'être fermé) : PageProvider contient
  /// peut-être les pages de cette autre fiche → on recharge les nôtres.
  /// La page affichée (currentPage) et le mode lecture / édition ne
  /// changent pas. (Les zones, elles, sont rechargées par PageCanvas.)
  @override
  void didPopNext() => _loadPages();


  //////////////////////////////////////////////////////
  //              QUITTER SANS RIEN PERDRE            //
  //////////////////////////////////////////////////////

  // Un texte est enregistré à chaque lettre tapée : presque toujours, il n'y
  // a rien à faire ici. Mais si une écriture a échoué (disque plein…), on
  // réessaie avant de quitter, et on demande quoi faire si ça échoue encore
  // (la même fenêtre que pour les notes, voir saveBeforeLeaving).

  /// Retourne true si on peut quitter l'édition.
  Future<bool> _saveTexts() async {
    final TextZoneProvider texts = context.read<TextZoneProvider>();
    final bool canLeave = await saveBeforeLeaving(context, texts.saveUnsaved);
    if (canLeave) texts.forgetUnsaved(); // (« Quitter sans enregistrer »)
    return canLeave;
  }

  /// Bouton retour.
  Future<void> _leave() async {
    final bool canLeave = await _saveTexts();
    // (isCurrent : pas déjà en train de se fermer, ex. deux clics rapides)
    if (!canLeave || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.pop(context);
  }

  /// Bouton lecture ↔ édition.
  Future<void> _toggleEditing() async {
    if (_isEditing && !await _saveTexts()) return; // « Rester »
    if (mounted) setState(() => _isEditing = !_isEditing);
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  /// L'écran ; PopScope : le retour passe par [_leave].
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: AppShortcuts(
        onToggleEdit: _isLocked ? null : _toggleEditing, // Ctrl+E
        child: _buildScreen(context),
      ),
    );
  }

  Widget _buildScreen(BuildContext context) {
    // Le provider peut encore contenir les pages d'une autre fiche ou
    // template pendant le chargement : on ne garde que les nôtres.
    final List<PageModel> pages = context
        .watch<PageProvider>()
        .getPages()
        .where((page) => page.parentSheet == widget.sheet.id)
        .toList();

    if (pages.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          leading: const QuietBackButton(), // retour sans infobulle
          title: OrnateTitle(widget.sheet.name), // nom orné (point + trait)
          flexibleSpace: const BandBackground(), // haut de l'image des bandes
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    // Filet de sécurité : l'index ne doit jamais sortir de la liste
    currentPage = currentPage.clamp(0, pages.length - 1);

    return Scaffold(
      // Derrière la page : la couleur du fond des barres d'outils
      backgroundColor: AppColors.toolbarFill,
      appBar: AppBar(
        leading: const QuietBackButton(), // retour sans infobulle
        title: OrnateTitle(widget.sheet.name), // nom orné (point + trait)
        flexibleSpace: const BandBackground(), // haut de l'image des bandes
        actions: [
          // Raccourci vers la template (édition seulement). La fiche,
          // elle, ne change pas : c'est une copie de la template.
          if (_isEditing && _template != null)
            TextButton(
              onPressed: _openTemplate,
              child: const Text('Modifier la template'),
            ),
          IconButton(
            icon: const Icon(Icons.layers_rounded),
            tooltip: 'Pages',
            onPressed: () => setState(() => _showPagePanel = !_showPagePanel),
          ),
          // Bascule lecture ↔ édition
          if (!_isLocked)
            IconButton(
              icon: Icon(_isEditing ? Icons.remove_red_eye_rounded : Icons.edit),
              tooltip: _isEditing ? 'Lecture (Ctrl+E)' : 'Modifier (Ctrl+E)',
              onPressed: _toggleEditing,
            ),
        ],
      ),
      body: Stack(
        children: [
          PageCanvas(
            page: pages[currentPage],
            canvasWidth: widget.sheet.canvasWidth,
            canvasHeight: widget.sheet.canvasHeight,
            mode: _isEditing ? PageCanvasMode.sheetEdit : PageCanvasMode.sheetRead,
            bottomBarLeading: _buildPageNavigation(pages.length),
          ),

          // Fond grisé : un clic dessus ferme le panneau
          if (_showPagePanel)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _showPagePanel = false),
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.4)),
              ),
            ),

          if (_showPagePanel)
            Positioned(
              top: 0, bottom: 0, right: 0,
              child: PagePanel(
                pages: pages,
                currentIndex: currentPage,
                canvasWidth: widget.sheet.canvasWidth,
                canvasHeight: widget.sheet.canvasHeight,
                // Lecture : navigation seulement
                readOnly: !_isEditing,
                onSelect: showPage,
                // Template supprimée : plus de pages à piocher
                onAdd: widget.sheet.templateId == null ? null : _addPageFromTemplate,
                onDuplicate: duplicatePageAt,
                onDelete: deletePageAt,
                onReorder: reorderPageAt,
              ),
            ),
        ],
      ),
    );
  }

  /// ◀ « page 2 / 5 » ▶ (dans la barre du bas, à côté du zoom).
  Widget _buildPageNavigation(int pageCount) {
    // Sur la bande du bas : en jaune, comme les boutons de zoom
    final Color accent = AppColors.accent(context.watch<SettingsProvider>().appTheme);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          color: accent,
          tooltip: 'Page précédente',
          onPressed: currentPage > 0 ? () => showPage(currentPage - 1) : null,
        ),
        Text('Page ${currentPage + 1} / $pageCount', style: TextStyle(color: accent)),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          color: accent,
          tooltip: 'Page suivante',
          onPressed: currentPage < pageCount - 1 ? () => showPage(currentPage + 1) : null,
        ),
      ],
    );
  }


  //////////////////////////////////////////////////////
  //              MODIFIER LA TEMPLATE                //
  //////////////////////////////////////////////////////

  /// Ouvre l'éditeur de la template de la fiche. Au retour, didPopNext
  /// recharge les pages de la fiche (l'éditeur a mis les pages de la
  /// template dans PageProvider). On recharge aussi la template (nom…).
  Future<void> _openTemplate() async {
    final SheetTemplate? template = _template;
    if (template == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ModifyTemplateScreen(template: template)),
    );
    _loadTemplate();
  }


  //////////////////////////////////////////////////////
  //                 AJOUT D'UNE PAGE                 //
  //////////////////////////////////////////////////////

  /// Choix d'une page parmi celles de la template (version actuelle) :
  /// sa copie est ajoutée juste après la page affichée, puis affichée.
  Future<void> _addPageFromTemplate() async {
    final String? templateId = widget.sheet.templateId;
    if (templateId == null) return;
    final pageProvider = context.read<PageProvider>();

    final String? templatePageId = await TemplatePagePickerDialog.show(
      context,
      templateId: templateId,
      canvasWidth: widget.sheet.canvasWidth,
      canvasHeight: widget.sheet.canvasHeight,
    );
    if (templatePageId == null) return; // annulé

    await runSafely(() async {
      final String currentId = pageProvider.getPages()[currentPage].id;
      await pageProvider.addTemplatePageToSheet(widget.sheet.id, templatePageId, currentId);
      if (!mounted) return;
      setState(() => currentPage = currentPage + 1);
    });
  }
}
