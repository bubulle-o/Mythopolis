import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:provider/provider.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/screens/widgets/pick_image.dart';
import 'package:mythopolis/screens/widgets/word_picker_dialog.dart';
import 'package:mythopolis/utils/dictionary_links.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

//////////////////////////////////////////////////////
//              WIDGET RÉUTILISABLE                 //
//////////////////////////////////////////////////////

/// Les 4 barres d'outils de texte. Même image de fond vierge
/// (`text_tool_barre.png`) ; chacune a ses boutons (voir _ToolbarLayout).
enum TextToolbarKind {
  /// Notes : tout, y compris liens, image et recherche.
  note,
  /// Texte d'un pin, et zones de texte d'une fiche qu'on remplit :
  /// comme les notes, sans image ni recherche.
  pinText,
  /// Zone de texte d'une template (on règle le style du placeholder).
  textZone,
  /// Texte fixe d'une template.
  fixedText,
}

/// Barre d'outils Quill seule, dessinée sur l'image de barre du thème :
/// chaque bouton est le bouton vide (empty_button.png) avec une icône
/// Flutter par-dessus (le grand bouton vide pour police, taille et
/// titre) ; un bouton de style actif (gras…) a un cercle violet.
///
/// Ne contient PAS la zone d'édition — elle se branche sur n'importe
/// quel QuillController. [kind] choisit la barre (voir TextToolbarKind).
class QuillToolbar extends StatefulWidget {
  /// Hauteur de la barre quand elle fait [width] de large (l'image garde
  /// ses proportions). Sert à laisser la place à la barre (templates).
  static double heightFor(double width) =>
      width * _ToolbarLayout.imageHeight / _ToolbarLayout.imageWidth;

  final QuillController controller;
  final TextToolbarKind kind;

  /// Notes : bouton « bannière », en dernier sur la barre. Reçoit le
  /// contexte du bouton (pour ouvrir un menu juste à côté). null : pas de
  /// bouton.
  final void Function(BuildContext buttonContext)? onBannerMenu;

  const QuillToolbar({
    super.key,
    required this.controller,
    required this.kind,
    this.onBannerMenu,
  });

  @override
  State<QuillToolbar> createState() => _QuillToolbarState();
}

class _QuillToolbarState extends State<QuillToolbar> {
  QuillController get controller => widget.controller;

  // Dernier état connu du controller : sert à restaurer le style
  // "en attente" (gras, police, couleur... choisis sans texte
  // sélectionné) quand l'éditeur reprend le focus.
  Style _lastToggledStyle = const Style();
  TextSelection? _lastSelection;
  void Function(TextSelection)? _previousOnSelectionChanged;

  //////////////////////////////////////////////////////
  //          CONSERVATION DU STYLE EN ATTENTE        //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _attach(controller);
  }

  @override
  void didUpdateWidget(covariant QuillToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detach(oldWidget.controller);
      _attach(widget.controller);
    }
  }

  @override
  void dispose() {
    _detach(controller);
    super.dispose();
  }

  void _attach(QuillController c) {
    _lastToggledStyle = c.toggledStyle;
    _lastSelection = c.selection;
    _previousOnSelectionChanged = c.onSelectionChanged;
    c.onSelectionChanged = _onSelectionChanged;
    c.addListener(_rememberState);
  }

  void _detach(QuillController c) {
    c.removeListener(_rememberState);
    if (c.onSelectionChanged == _onSelectionChanged) {
      c.onSelectionChanged = _previousOnSelectionChanged;
    }
  }

  /// Mémorise le style en attente et la sélection après chaque changement.
  void _rememberState() {
    _lastToggledStyle = controller.toggledStyle;
    _lastSelection = controller.selection;
  }

  /// Quill remet le style en attente à zéro à chaque mise à jour de la
  /// sélection, y compris quand l'éditeur reprend le focus avec le curseur
  /// au même endroit (après un menu déroulant, un sélecteur de couleur...).
  /// Dans ce cas précis — curseur inchangé — on restaure le style choisi.
  void _onSelectionChanged(TextSelection selection) {
    if (selection.isCollapsed &&
        selection == _lastSelection &&
        _lastToggledStyle.isNotEmpty &&
        controller.toggledStyle.isEmpty) {
      controller.toggledStyle = _lastToggledStyle;
    }
    _previousOnSelectionChanged?.call(selection);
  }

  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // TextFieldTapRegion : un clic sur la barre d'outils est considéré
    // comme "dans" l'éditeur, qui garde donc le focus et le curseur.
    return TextFieldTapRegion(child: _buildToolbar(context));
  }

  /// La barre : l'image de fond à la largeur disponible (en gardant ses
  /// proportions), et chaque bouton posé à sa place, mesurée en pixels de
  /// l'image (voir _ToolbarLayout), puis mise à l'échelle.
  Widget _buildToolbar(BuildContext context) {
    final AppTheme theme = context.watch<SettingsProvider>().appTheme;

    return AspectRatio(
      aspectRatio: _ToolbarLayout.imageWidth / _ToolbarLayout.imageHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Pixels d'écran pour 1 pixel de l'image de barre
          final double scale = constraints.maxWidth / _ToolbarLayout.imageWidth;
          // Places des boutons et des séparateurs, lignes centrées
          final _RowLayout layout =
              _ToolbarLayout.layout(widget.kind, hasBanner: widget.onBannerMenu != null);
          final List<_Placed> items = _buildItems(context, theme, scale, layout.places);

          return Stack(
            children: [
              // Fond : la barre vierge
              Positioned.fill(
                child: Image.asset(
                  themedAsset(_ToolbarLayout.barImage, theme),
                  fit: BoxFit.fill,
                ),
              ),
              // Les séparateurs gris, entre les groupes de boutons
              for (final Offset center in layout.separators)
                Positioned(
                  left: (center.dx - _ToolbarLayout.separatorWidth / 2) * scale,
                  top: (center.dy - _ToolbarLayout.separatorHeight / 2) * scale,
                  width: _ToolbarLayout.separatorWidth * scale,
                  height: _ToolbarLayout.separatorHeight * scale,
                  child: const ColoredBox(color: _ToolbarLayout.separatorColor),
                ),
              // Les boutons, centrés sur leur place
              for (final _Placed item in items)
                Positioned(
                  left: (item.x - item.width / 2) * scale,
                  top: (item.y - item.height / 2) * scale,
                  width: item.width * scale,
                  height: item.height * scale,
                  child: item.child,
                ),
            ],
          );
        },
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                LES BOUTONS                       //
  //////////////////////////////////////////////////////

  /// Tailles des tailles de police d'une page de template (pixels du
  /// canvas : une page A4 fait 1240 px de large, il faut des valeurs bien
  /// plus grandes que dans une note).
  static const Map<String, String> _pageFontSizes = {
    '16': '16', '20': '20', '24': '24', '32': '32', '40': '40',
    '48': '48', '64': '64', '80': '80', '96': '96', '128': '128',
    'Défaut': '0',
  };

  /// Tous les boutons de la barre [widget.kind], à leur place ([places]).
  List<_Placed> _buildItems(
      BuildContext context, AppTheme theme, double scale, List<_SlotPlace> places) {
    final TextToolbarKind kind = widget.kind;
    final bool onPage = kind == TextToolbarKind.textZone || kind == TextToolbarKind.fixedText;

    // ── Fabriques de boutons ──
    //
    // Chaque bouton Quill garde son fonctionnement (gras, listes, couleur…)
    // mais se dessine avec NOTRE bouton, grâce à `childBuilder`.
    // Attention : ses paramètres doivent être déclarés `dynamic`. Quill
    // range ce childBuilder dans une variable de type « fonction qui
    // accepte n'importe quoi » ; une fonction typée (ex. qui n'accepte que
    // QuillToolbarToggleStyleButtonExtraOptions) n'y entre pas et l'appli
    // plante à l'affichage. `extra` contient l'action du bouton
    // (onPressed) et son état (isToggled, canPressed…).

    // Bouton simple : bouton vide + icône (+ cercle si [selected])
    Widget button(IconData icon, String tooltip, VoidCallback? onPressed,
            {bool selected = false}) =>
        _BarButton(
          icon: icon,
          tooltip: tooltip,
          onPressed: onPressed,
          selected: selected,
          scale: scale,
          theme: theme,
        );

    // Bouton de style Quill (gras, liste, alignement…) : allumé selon le
    // texte sélectionné, cercle violet quand il est actif
    Widget toggle(Attribute attribute, IconData icon, String tooltip) =>
        QuillToolbarToggleStyleButton(
          controller: controller,
          attribute: attribute,
          options: QuillToolbarToggleStyleButtonOptions(
            childBuilder: (dynamic options, dynamic extra) =>
                button(icon, tooltip, extra.onPressed, selected: extra.isToggled),
          ),
        );

    // Menus déroulants (police, taille, titre), posés sur le GRAND bouton
    // vide. Le bouton de Quill est étiré sur TOUTE la place (zone de clic
    // = tout le grand bouton), sans son effet de survol (une petite
    // pastille autour du texte) : au survol, le texte devient blanc, comme
    // les icônes (voir _DropdownSlot).
    final double dropWidth = _ToolbarLayout.dropdownWidth * scale;
    final double dropHeight = _ToolbarLayout.dropdownHeight * scale;
    TextStyle dropdownText(Color color) => TextStyle(color: color, fontSize: 42 * scale);
    QuillToolbarBaseButtonOptions dropdownBase(Color color) => QuillToolbarBaseButtonOptions(
          iconSize: 56 * scale, // la flèche ▼
          iconButtonFactor: 1,
          iconTheme: QuillIconTheme(
            iconButtonUnselectedData: IconButtonData(
              color: color,
              // Pas d'effet de Quill (pastille) : on fait le nôtre
              hoverColor: Colors.transparent,
              highlightColor: Colors.transparent,
              splashColor: Colors.transparent,
              focusColor: Colors.transparent,
              // Le bouton remplit exactement la place
              padding: EdgeInsets.zero,
              constraints: BoxConstraints.tightFor(width: dropWidth, height: dropHeight),
            ),
          ),
        );
    // Texte à gauche, flèche à droite, un peu de marge sur les côtés
    final EdgeInsets dropdownPadding = EdgeInsets.symmetric(horizontal: 24 * scale);
    Widget dropdown(Widget Function(Color color) build) =>
        _DropdownSlot(theme: theme, builder: build);

    // ── Ligne 1 : la même sur les 4 barres ──
    final Map<_Slot, Widget> widgets = {
      _Slot.undo: QuillToolbarHistoryButton(
        controller: controller,
        isUndo: true,
        options: QuillToolbarHistoryButtonOptions(
          childBuilder: (dynamic options, dynamic extra) => button(
              Icons.undo, 'Annuler', extra.canPressed ? extra.onPressed : null),
        ),
      ),
      _Slot.redo: QuillToolbarHistoryButton(
        controller: controller,
        isUndo: false,
        options: QuillToolbarHistoryButtonOptions(
          childBuilder: (dynamic options, dynamic extra) => button(
              Icons.redo, 'Refaire', extra.canPressed ? extra.onPressed : null),
        ),
      ),
      _Slot.fontFamily: dropdown((color) => QuillToolbarFontFamilyButton(
            controller: controller,
            baseOptions: dropdownBase(color),
            options: QuillToolbarFontFamilyButtonOptions(
              items: _fontFamilies,
              defaultDisplayText: 'Police',
              tooltip: 'Police',
              style: dropdownText(color),
              // Toute la largeur : un nom trop long finit par « … »
              width: dropWidth,
              padding: dropdownPadding,
              labelOverflow: TextOverflow.ellipsis,
              // Les noms ne sont pas écrits dans leur police (trop variés
              // pour la barre)
              renderFontFamilies: false,
            ),
          )),
      _Slot.fontSize: dropdown((color) => QuillToolbarFontSizeButton(
            controller: controller,
            baseOptions: dropdownBase(color),
            options: QuillToolbarFontSizeButtonOptions(
              // Page de template : tailles en pixels du canvas ; ailleurs,
              // les tailles proposées par Quill
              items: onPage ? _pageFontSizes : null,
              defaultDisplayText: 'Taille',
              tooltip: 'Taille',
              style: dropdownText(color),
              width: dropWidth,
              padding: dropdownPadding,
              labelOverflow: TextOverflow.ellipsis,
            ),
          )),
      _Slot.bold: toggle(Attribute.bold, Icons.format_bold, 'Gras'),
      _Slot.italic: toggle(Attribute.italic, Icons.format_italic, 'Italique'),
      _Slot.underline: toggle(Attribute.underline, Icons.format_underline, 'Souligné'),
      _Slot.strike: toggle(Attribute.strikeThrough, Icons.format_strikethrough, 'Barré'),
      // Code dans la ligne : accolades { }, pour le distinguer du bloc
      // de code < > en fin de ligne
      _Slot.inlineCode: toggle(Attribute.inlineCode, Icons.data_object, 'Code dans la ligne'),
      _Slot.subscript: toggle(Attribute.subscript, Icons.subscript, 'Indice'),
      _Slot.superscript: toggle(Attribute.superscript, Icons.superscript, 'Exposant'),
      _Slot.color: QuillToolbarColorButton(
        controller: controller,
        isBackground: false,
        options: QuillToolbarColorButtonOptions(
          // Notre fenêtre de couleur (dans le cadre des menus), pas celle
          // de Quill
          customOnPressedCallback: _pickTextColor,
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.color_lens, 'Couleur du texte', extra.onPressed),
        ),
      ),
      _Slot.background: QuillToolbarColorButton(
        controller: controller,
        isBackground: true,
        options: QuillToolbarColorButtonOptions(
          customOnPressedCallback: _pickTextColor, // (idem)
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.format_color_fill, 'Couleur de fond', extra.onPressed),
        ),
      ),
      _Slot.clearFormat: QuillToolbarClearFormatButton(
        controller: controller,
        options: QuillToolbarClearFormatButtonOptions(
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.format_clear, 'Effacer la mise en forme', extra.onPressed),
        ),
      ),
      _Slot.alignLeft: toggle(Attribute.leftAlignment, Icons.format_align_left, 'Aligner à gauche'),
      _Slot.alignCenter: toggle(Attribute.centerAlignment, Icons.format_align_center, 'Centrer'),
      _Slot.alignRight: toggle(Attribute.rightAlignment, Icons.format_align_right, 'Aligner à droite'),
      _Slot.header: dropdown((color) => QuillToolbarSelectHeaderStyleDropdownButton(
            controller: controller,
            baseOptions: dropdownBase(color),
            options: QuillToolbarSelectHeaderStyleDropdownButtonOptions(
              defaultDisplayText: 'Normal',
              tooltip: 'Titre',
              textStyle: dropdownText(color),
            ),
          )),
      _Slot.codeBlock: toggle(Attribute.codeBlock, Icons.code, 'Bloc de code'),

      // ── Ligne 2 : selon la barre ──
      _Slot.numberedList: toggle(Attribute.ol, Icons.format_list_numbered, 'Liste numérotée'),
      _Slot.bulletList: toggle(Attribute.ul, Icons.format_list_bulleted, 'Liste à puces'),
      _Slot.checkList: QuillToolbarToggleCheckListButton(
        controller: controller,
        options: QuillToolbarToggleCheckListButtonOptions(
          childBuilder: (dynamic options, dynamic extra) => button(Icons.check_box, 'Liste à cocher',
              extra.onPressed, selected: extra.isToggled),
        ),
      ),
      _Slot.quote: toggle(Attribute.blockQuote, Icons.format_quote, 'Citation'),
      _Slot.indentMore: QuillToolbarIndentButton(
        controller: controller,
        isIncrease: true,
        options: QuillToolbarIndentButtonOptions(
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.format_indent_increase, 'Augmenter le retrait', extra.onPressed),
        ),
      ),
      _Slot.indentLess: QuillToolbarIndentButton(
        controller: controller,
        isIncrease: false,
        options: QuillToolbarIndentButtonOptions(
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.format_indent_decrease, 'Diminuer le retrait', extra.onPressed),
        ),
      ),
      // Lien vers une adresse web : maillon de chaîne (link)
      _Slot.urlLink: QuillToolbarLinkStyleButton(
        controller: controller,
        options: QuillToolbarLinkStyleButtonOptions(
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.link_rounded, 'Lien web', extra.onPressed),
        ),
      ),
      // Lien interne (dossier, note, fiche, carte…) : trombone (attachment)
      _Slot.internalLink: button(Icons.attachment, 'Lien interne',
          () => _showLinkPicker(context)),
      // Mot d'un dictionnaire (livre ouvert) : voir _showWordPicker
      _Slot.dictionaryWord: button(Icons.auto_stories, 'Mot du dictionnaire',
          () => _showWordPicker(context)),
      _Slot.image: button(Icons.image_outlined, 'Insérer une image',
          () => _insertImage(context)),
      _Slot.search: QuillToolbarSearchButton(
        controller: controller,
        options: QuillToolbarSearchButtonOptions(
          childBuilder: (dynamic options, dynamic extra) =>
              button(Icons.search, 'Rechercher', extra.onPressed),
        ),
      ),
      // Bannière de la note (menu ajouter / recadrer / supprimer). Le
      // Builder donne le contexte DU bouton, pour ouvrir le menu à côté.
      if (widget.onBannerMenu case final onBannerMenu?)
        _Slot.banner: Builder(
          builder: (buttonContext) => button(
              // Icône « marque-page »
              // Signet PLEIN (même dessin que l'ancien, vide)
              Icons.bookmark, 'Bannière', () => onBannerMenu(buttonContext)),
        ),
    };

    // Places de la barre → boutons placés (une place sans bouton : ignorée)
    return [
      for (final _SlotPlace place in places)
        if (widgets[place.slot] case final Widget child)
          (
            x: place.x,
            y: place.y,
            width: place.isDropdown ? _ToolbarLayout.dropdownWidth : _ToolbarLayout.buttonWidth,
            height: place.isDropdown ? _ToolbarLayout.dropdownHeight : _ToolbarLayout.buttonHeight,
            child: child,
          ),
    ];
  }

  /// Polices proposées dans toutes les barres.
  static const Map<String, String> _fontFamilies = {
    'Cardo': 'Cardo',
    'EB Garamond': 'EBGaramond',
    'Cinzel': 'Cinzel',
    'MedievalSharp': 'MedievalSharp',
    'UnifrakturMaguntia': 'UnifrakturMaguntia',
    'Pirata One': 'PirataOne',
    'Orbitron': 'Orbitron',
    'Audiowide': 'Audiowide',
    'Lexend': 'Lexend',
    'Balans': 'Balans',
    'CAT Altenglisch': 'CATAltenglisch',
  };

  //////////////////////////////////////////////////////
  //                     LIENS                        //
  //////////////////////////////////////////////////////

  /// Boutons « Couleur du texte » et « Couleur de fond » : notre fenêtre
  /// de couleur (dans le cadre des menus) au lieu de celle de Quill.
  /// Elle part de la couleur actuelle du texte sélectionné ; « Par
  /// défaut » enlève la couleur (comme « Effacer » chez Quill).
  Future<void> _pickTextColor(QuillController controller, bool isBackground) async {
    // Couleur actuelle du texte sélectionné (« #rrggbb »), s'il en a une.
    // Si c'est une texture : on part de sa couleur unie la plus proche.
    final String key = isBackground ? Attribute.background.key : Attribute.color.key;
    final Object? current = controller.getSelectionStyle().attributes[key]?.value;
    final IconTexture? currentTexture = IconTextures.ofTextCode(current);
    final Color initial = (currentTexture != null ? Color(currentTexture.plain) : null) ??
        (current is String ? parseColorCode(current) : null) ??
        (isBackground ? Colors.white : Colors.black);

    final Color? picked = await ColorChoiceDialog.show(
      context,
      title: isBackground ? 'Couleur de fond' : 'Couleur du texte',
      initial: initial,
      allowReset: true,
      allowTextures: true, // doré, marbre clair, marbre sombre
    );
    if (picked == null) return; // annulé

    // Ce qu'on enregistre :
    // - « Par défaut » → plus de couleur ;
    // - une texture → son code « #01xxxxxx » (voir IconTextures.textCode) ;
    // - sinon la couleur en « #rrggbb ».
    final IconTexture? pickedTexture = IconTextures.of(picked.toARGB32());
    final String? hex = picked == kNoColor
        ? null
        : pickedTexture != null
            ? IconTextures.textCode(pickedTexture)
            : '#${colorCode(picked).toLowerCase()}';
    controller.formatSelection(
        isBackground ? BackgroundAttribute(hex) : ColorAttribute(hex));
  }

  /// Ouvre un dialog pour choisir la cible d'un lien interne
  /// (dossier, note ou fiche) et son texte affiché, puis l'insère.
  void _showLinkPicker(BuildContext context) async {
    // (Sans les objets du tutoriel s'il est masqué)
    final List<ObjectNode> tree = [
      for (final ObjectNode node in await loadObjectTree(context, withScenes: true))
        if (isOffered(node.id)) node,
    ];
    if (!context.mounted) return;
    final TextEditingController nameController = TextEditingController();
    String selectedId = '';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => FramedDialog(
          title: const Text('Lien vers...'),
          content: SizedBox(
            width: 300,
            height: 400,
            child: Column(
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(hintText: 'Nom affiché'),
                ),
                Expanded(
                  child: ObjectTreeList(
                    tree: tree,
                    selectedId: selectedId,
                    onTap: (node) => setState(() => selectedId = node.id),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () {
                try {
                  _insertLink(nameController.text, selectedId);
                  Navigator.pop(dialogContext);
                } catch (e) {
                  ScaffoldMessenger.of(
                    dialogContext,
                  ).showSnackBar(SnackBar(content: Text(errorMessage(e))));
                }
              },
              child: const Text('Insérer'),
            ),
          ],
        ),
      ),
    );
  }

  //////////////////////////////////////////////////////
  //              MOTS DU DICTIONNAIRE                //
  //////////////////////////////////////////////////////

  /// Bouton « Mot du dictionnaire » : fenêtre de choix d'un mot (voir
  /// showWordPicker). « Insérer » place le mot choisi dans le texte (voir
  /// _insertWord).
  Future<void> _showWordPicker(BuildContext context) async {
    // Sélection mémorisée AVANT la fenêtre (l'éditeur perd le focus)
    final TextSelection selection = controller.selection;
    final DictionaryWord? word = (await showWordPicker(context, confirmLabel: 'Insérer'))?.word;
    if (word != null) _insertWord(selection, word); // (null : annulé)
  }

  /// Place le mot du dictionnaire [word] dans le texte, à [selection] :
  /// - du texte est sélectionné (ex. « elfes ») : c'est CE texte qui
  ///   devient cliquable, relié au mot (ex. « elfe ») ;
  /// - rien de sélectionné : le mot est écrit tel qu'il est dans le
  ///   dictionnaire, à la place du curseur.
  /// Dans les deux cas, le repère ✦ (en indice, cliquable lui aussi) est
  /// ajouté juste après. Le tout est un lien `https://word_…` (voir
  /// DictionaryLinks) : en lecture, un clic ouvre la définition.
  void _insertWord(TextSelection selection, DictionaryWord word) {
    final LinkAttribute link = LinkAttribute('https://${word.id}');

    // Curseur invalide (éditeur jamais cliqué) : à la fin du texte
    final int documentEnd = controller.document.length - 1;
    int start = selection.isValid ? selection.start : documentEnd;
    int end = selection.isValid ? selection.end : documentEnd;
    if (start > end) (start, end) = (end, start); // sélection faite à l'envers

    // Rien de sélectionné : on écrit le mot du dictionnaire
    if (start == end) {
      controller.replaceText(start, 0, word.name, null);
      end = start + word.name.length;
    }

    // Le texte (sélectionné ou écrit) devient le lien vers le mot
    controller.formatText(start, end - start, link);

    // Le repère ✦ juste après : même lien, en indice ; curseur après lui
    const String marker = DictionaryLinks.marker;
    controller.replaceText(end, 0, marker, TextSelection.collapsed(offset: end + marker.length));
    controller.formatText(end, marker.length, link);
    controller.formatText(end, marker.length, Attribute.subscript);

    // Le texte tapé ENSUITE ne doit être ni en indice, ni un lien : on
    // retire ces deux styles « en attente » au curseur
    controller.formatSelection(Attribute.clone(Attribute.subscript, null));
    controller.formatSelection(Attribute.clone(Attribute.link, null));
  }


  //////////////////////////////////////////////////////
  //                     IMAGES                       //
  //////////////////////////////////////////////////////

  /// Insère une image à la position du curseur :
  /// 1. choix du fichier ;
  /// 2. recadrage libre (le cadre couvre d'abord toute l'image) ;
  /// 3. copie réduite (1600 px max) dans le dossier de l'appli ;
  /// 4. insertion dans le texte, à sa taille naturelle.
  Future<void> _insertImage(BuildContext context) async {
    // Position du curseur mémorisée AVANT les dialogues (l'éditeur perd
    // le focus pendant ce temps)
    final TextSelection selection = controller.selection;

    final String? path = await pickAndCropImage(context);
    if (path == null) return; // annulé

    // Curseur invalide (éditeur jamais cliqué) : à la fin du texte
    final int documentEnd = controller.document.length - 1;
    final int start = selection.isValid ? selection.start : documentEnd;
    final int end = selection.isValid ? selection.end : documentEnd;

    // Remplace la sélection éventuelle par l'image ; curseur juste après
    controller.replaceText(
      start,
      end - start,
      BlockEmbed.image(path),
      TextSelection.collapsed(offset: start + 1),
    );
  }

  /// Insère un lien interne dans le document Quill, à la position du curseur.
  void _insertLink(String nom, String id) {
    controller.replaceText(
      controller.selection.baseOffset,
      controller.selection.extentOffset - controller.selection.baseOffset,
      nom,
      TextSelection.collapsed(
        offset: controller.selection.baseOffset + nom.length,
      ),
    );
    controller.formatText(
      controller.selection.baseOffset - nom.length,
      nom.length,
      LinkAttribute('https://$id'),
    );
  }
}


//////////////////////////////////////////////////////
//           PLACE DES BOUTONS SUR LA BARRE         //
//////////////////////////////////////////////////////

/// Les boutons possibles d'une barre.
enum _Slot {
  undo, redo, fontFamily, fontSize,
  bold, italic, underline, strike, inlineCode, subscript, superscript,
  color, background, clearFormat,
  alignLeft, alignCenter, alignRight, header, codeBlock,
  numberedList, bulletList, checkList, quote, indentMore, indentLess,
  urlLink, internalLink, dictionaryWord, image, search, banner,
}

/// Une place : quel bouton, et son centre en pixels de l'image de barre.
typedef _SlotPlace = ({_Slot slot, double x, double y, bool isDropdown});

/// Un bouton prêt à poser : centre et taille en pixels de l'image de barre.
typedef _Placed = ({double x, double y, double width, double height, Widget child});

/// Mise en page des barres, en pixels de l'image (3840 × 300 px).
///
/// L'image est VIERGE et la même pour les 4 barres : tout est calculé ici.
/// Chaque ligne est une suite de GROUPES de boutons collés les uns aux
/// autres, avec un séparateur gris entre deux groupes ; la ligne entière
/// est centrée sur la barre. Ajouter ou retirer un bouton d'un groupe
/// recentre donc tout, tout seul.
class _ToolbarLayout {
  _ToolbarLayout._();

  /// L'image de la barre, et sa taille.
  static const String barImage = 'text_tool_barre.png';
  static const double imageWidth = 3840;
  static const double imageHeight = 300;

  /// Centre vertical des deux lignes : à égale distance du milieu de la
  /// barre (y = 150 ; l'intérieur sombre va de 39 à 261).
  static const double _row1 = 93;
  static const double _row2 = 207;

  /// Largeur d'une place : petit bouton, et menu déroulant (deux places).
  static const double _slot = 138;
  static const double _dropdownSlot = 2 * _slot;

  /// Les séparateurs gris (dessinés par le code, voir _buildToolbar).
  static const double separatorWidth = 3;
  static const double separatorHeight = 64;
  static const Color separatorColor = Color(0xFF858585);

  /// Réduction des petits boutons : 85 %, pour laisser un peu d'air entre
  /// eux (leurs places font ~138 px, comme leur partie visible).
  static const double _reduction = 0.85;

  /// Taille à l'écran (en pixels de l'image de barre) de la partie
  /// VISIBLE des boutons vides (voir _ButtonBackground) :
  /// - petit (icônes) : 138 × 89 → 117 × 76 ;
  /// - grand (police, taille, titre) : 272 × 89, taille réelle (sa place
  ///   entre deux séparateurs fait ~276 px).
  static double get buttonWidth => _ButtonBackground.smallVisible.width * _reduction;
  static double get buttonHeight => _ButtonBackground.smallVisible.height * _reduction;
  static double get dropdownWidth => _ButtonBackground.largeVisible.width;
  static double get dropdownHeight => _ButtonBackground.largeVisible.height;

  // ── Les groupes de chaque ligne, de gauche à droite ──

  /// Ligne 1 : la même sur les 4 barres.
  static const List<List<_Slot>> _row1Groups = [
    [_Slot.undo, _Slot.redo],
    [_Slot.fontFamily],
    [_Slot.fontSize],
    [
      _Slot.bold, _Slot.italic, _Slot.underline, _Slot.strike,
      _Slot.inlineCode, _Slot.subscript, _Slot.superscript,
      _Slot.color, _Slot.background, _Slot.clearFormat,
    ],
    [_Slot.alignLeft, _Slot.alignCenter, _Slot.alignRight],
    [_Slot.header],
    [_Slot.codeBlock],
  ];

  static const List<_Slot> _lists = [_Slot.numberedList, _Slot.bulletList, _Slot.checkList];
  static const List<_Slot> _quoteAndIndent = [_Slot.quote, _Slot.indentMore, _Slot.indentLess];

  /// Ligne 2 : selon la barre. Le mot du dictionnaire vient juste après
  /// les liens.
  static List<List<_Slot>> _row2Groups(TextToolbarKind kind) => switch (kind) {
        TextToolbarKind.note => const [
            _lists,
            _quoteAndIndent,
            [_Slot.urlLink, _Slot.internalLink, _Slot.dictionaryWord, _Slot.image],
            [_Slot.search],
            [_Slot.banner],
          ],
        TextToolbarKind.pinText => const [
            _lists,
            _quoteAndIndent,
            [_Slot.urlLink, _Slot.internalLink, _Slot.dictionaryWord],
          ],
        TextToolbarKind.textZone => const [
            _lists,
            [_Slot.quote],
          ],
        TextToolbarKind.fixedText => const [
            [_Slot.numberedList, _Slot.bulletList],
            [_Slot.checkList, _Slot.quote],
          ],
      };

  // ── Calcul des places ──

  /// Les boutons posés sur le GRAND bouton vide.
  static bool _isDropdown(_Slot slot) =>
      slot == _Slot.fontFamily || slot == _Slot.fontSize || slot == _Slot.header;

  /// Largeur de la place d'un bouton.
  static double _widthOf(_Slot slot) => _isDropdown(slot) ? _dropdownSlot : _slot;

  /// Une ligne centrée sur la barre, à la hauteur [y] : la place de chaque
  /// bouton, et le centre de chaque séparateur.
  static _RowLayout _centeredRow(List<List<_Slot>> groups, double y) {
    // Largeur de toute la ligne → son début, pour qu'elle soit centrée
    double total = 0;
    for (final List<_Slot> group in groups) {
      for (final _Slot slot in group) {
        total += _widthOf(slot);
      }
    }
    double x = (imageWidth - total) / 2;

    final List<_SlotPlace> places = [];
    final List<Offset> separators = [];
    for (final List<_Slot> group in groups) {
      // Un séparateur avant chaque groupe, sauf le premier
      if (places.isNotEmpty) separators.add(Offset(x, y));
      for (final _Slot slot in group) {
        final double width = _widthOf(slot);
        places.add((slot: slot, x: x + width / 2, y: y, isDropdown: _isDropdown(slot)));
        x += width; // place suivante
      }
    }
    return (places: places, separators: separators);
  }

  /// Les deux lignes de la barre [kind]. [hasBanner] : le bouton bannière
  /// existe-t-il ? (Sinon son groupe est retiré, et la ligne recentrée.)
  static _RowLayout layout(TextToolbarKind kind, {required bool hasBanner}) {
    final _RowLayout first = _centeredRow(_row1Groups, _row1);
    final _RowLayout second = _centeredRow([
      for (final List<_Slot> group in _row2Groups(kind))
        if (hasBanner || !group.contains(_Slot.banner)) group,
    ], _row2);
    return (
      places: [...first.places, ...second.places],
      separators: [...first.separators, ...second.separators],
    );
  }
}

/// Des places de boutons, et les centres des séparateurs.
typedef _RowLayout = ({List<_SlotPlace> places, List<Offset> separators});


//////////////////////////////////////////////////////
//               FOND D'UN BOUTON (PNG)             //
//////////////////////////////////////////////////////

/// Le bouton vide dessiné, petit (icônes) ou grand (police, taille,
/// titre), qui remplit exactement la place qu'on lui donne.
///
/// Dans les images, la partie visible du bouton n'est PAS au centre (des
/// marges transparentes inégales autour). On cale donc la partie
/// VISIBLE sur la place, l'image entière débordant un peu (sans effet :
/// ces marges sont transparentes).
class _ButtonBackground extends StatelessWidget {
  final bool large;
  final AppTheme theme;

  /// small_empty_button.png : 205 × 127, partie visible x 4 → 142,
  /// y 27 → 116 (138 × 89).
  static const Size smallImage = Size(205, 127);
  static const Rect smallVisible = Rect.fromLTRB(4, 27, 142, 116);

  /// large_empty_button.png : 298 × 104, partie visible x 13 → 285,
  /// y 11 → 100 (272 × 89, même hauteur que le petit).
  static const Size largeImage = Size(298, 104);
  static const Rect largeVisible = Rect.fromLTRB(13, 11, 285, 100);

  const _ButtonBackground({required this.large, required this.theme});

  @override
  Widget build(BuildContext context) {
    final Size image = large ? largeImage : smallImage;
    final Rect visible = large ? largeVisible : smallVisible;
    final String asset = large ? 'large_empty_button.png' : 'small_empty_button.png';

    return LayoutBuilder(
      builder: (context, box) {
        // Pixels d'écran pour 1 pixel de l'image du bouton
        final double f = box.maxWidth / visible.width;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -visible.left * f,
              top: -visible.top * f,
              width: image.width * f,
              height: image.height * f,
              child: Image.asset(themedAsset(asset, theme), fit: BoxFit.fill),
            ),
          ],
        );
      },
    );
  }
}


//////////////////////////////////////////////////////
//               UN MENU DÉROULANT                  //
//////////////////////////////////////////////////////

/// Place d'un menu déroulant (police, taille, titre) : le grand bouton
/// vide, et le menu de Quill par-dessus, construit par [builder] avec la
/// couleur de son texte : gris clair, ou blanc au survol (comme les
/// icônes des autres boutons).
class _DropdownSlot extends StatefulWidget {
  final AppTheme theme;
  final Widget Function(Color color) builder;

  const _DropdownSlot({required this.theme, required this.builder});

  @override
  State<_DropdownSlot> createState() => _DropdownSlotState();
}

class _DropdownSlotState extends State<_DropdownSlot> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _ButtonBackground(large: true, theme: widget.theme),
          Center(
            child: widget.builder(_hovered ? Colors.white : _BarButton.iconColor),
          ),
        ],
      ),
    );
  }
}


//////////////////////////////////////////////////////
//                 UN BOUTON DE BARRE               //
//////////////////////////////////////////////////////

/// Un bouton de barre : le petit bouton vide (small_empty_button.png)
/// avec une icône Flutter par-dessus.
/// - [selected] (style actif : gras, liste…) : cercle derrière l'icône,
///   de la couleur des bandes (violet, ou crème en thème clair) ;
/// - [onPressed] null : bouton grisé (ex. rien à annuler).
/// Le clic ne prend pas le focus : l'éditeur garde le curseur.
class _BarButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  /// Pixels d'écran pour 1 pixel de l'image de barre.
  final double scale;
  final AppTheme theme;

  /// Couleur des icônes (gris clair, comme les séparateurs).
  static const Color iconColor = Color(0xFFD0D0DA);

  const _BarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.selected,
    required this.scale,
    required this.theme,
  });

  @override
  State<_BarButton> createState() => _BarButtonState();
}

class _BarButtonState extends State<_BarButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null;
    final double s = widget.scale;

    // Icône : grisée si inactive, blanche au survol
    final Color color = !enabled
        ? _BarButton.iconColor.withValues(alpha: 0.3)
        : (_hovered ? Colors.white : _BarButton.iconColor);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Le petit bouton vide
              _ButtonBackground(large: false, theme: widget.theme),
              // L'icône, dans un cercle violet si le style est actif
              Center(
                child: Container(
                  // Cercle à peine plus petit que la hauteur visible du
                  // bouton (≈ 75 px de l'image de barre)
                  width: 74 * s,
                  height: 74 * s,
                  decoration: widget.selected
                      ? BoxDecoration(
                          color: AppColors.band(widget.theme),
                          shape: BoxShape.circle,
                        )
                      : null,
                  alignment: Alignment.center,
                  child: Icon(widget.icon, size: 56 * s, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
