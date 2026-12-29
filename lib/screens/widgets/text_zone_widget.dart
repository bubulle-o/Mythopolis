import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/models/text_zone.dart';
import 'package:mythopolis/screens/widgets/dashed_border_painter.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/placeholder.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//              WIDGET RÉUTILISABLE                 //
//////////////////////////////////////////////////////

/// Une zone de texte posée sur la page d'une template.
///
/// À placer dans un Stack de la taille du canvas (pixels du canvas).
/// Les coordonnées de la zone sont stockées en FRACTIONS de la page
/// (0 → 1) : x = 0.5 veut dire "au milieu", quelle que soit la taille.
///
/// Comportement :
/// - clic          → sélectionne la zone (bordure + 8 poignées)
/// - glisser       → déplace la zone
/// - poignées      → redimensionne (coins = 2 côtés, bords = 1 côté)
/// - double-clic   → mode édition (voir ci-dessous)
/// - clic droit    → menu Supprimer
///
/// La zone reste toujours entièrement dans la page.
///
/// Deux sortes de zones, selon [TextZone.isLocked] :
/// - ZONE DE TEXTE (isLocked = false) : contient le placeholder, sera
///   remplie dans la fiche. En édition, on ne change que le STYLE, d'un
///   bloc pour tout le texte (la barre agit sur "tout sélectionné").
///   Au repos : bordure en pointillés.
/// - TEXTE FIXE (isLocked = true) : texte identique sur toutes les fiches.
///   En édition, on tape le contenu librement et on formate la sélection,
///   comme dans un traitement de texte. Au repos : bordure en trait plein.
class TextZoneWidget extends StatefulWidget {
  final TextZone zone;

  /// Taille du canvas en pixels (ex. 1240 × 1754 pour un A4).
  final Size canvasSize;

  /// Nombre de pixels du canvas pour 1 pixel d'écran. Le canvas est
  /// réduit pour tenir dans la fenêtre : sans ce facteur, les poignées
  /// et bordures deviendraient minuscules.
  final double uiScale;

  final bool isSelected;
  final bool isEditing;
  /// false : rendu final (lecture de fiche), sans cadre ni pointillés.
  final bool decorated;
  /// true (template) : on déplace, redimensionne, règle le style.
  /// false (fiche) : la zone est fixe.
  final bool canEditLayout;
  /// true (fiche en édition) : on tape directement dans une zone de texte
  /// (pas dans un texte fixe, qui reste celui de la template).
  final bool canEditContent;

  final VoidCallback onSelect;
  /// Double-clic : donne à l'écran le controller à brancher sur la barre.
  final ValueChanged<QuillController> onStartEditing;
  /// Fin d'un déplacement / redimensionnement, en fractions de la page.
  final ValueChanged<Rect> onRectChanged;
  /// Le style a changé : nouveau contenu en Delta JSON, à sauvegarder.
  final ValueChanged<String> onContentChanged;
  /// Clic droit : position de la souris (écran). Le menu est affiché par
  /// PageCanvas, commun à toutes les zones.
  final ValueChanged<Offset> onContextMenu;

  const TextZoneWidget({
    super.key,
    required this.zone,
    required this.canvasSize,
    required this.uiScale,
    required this.isSelected,
    required this.isEditing,
    this.decorated = true,
    this.canEditLayout = true,
    this.canEditContent = false,
    required this.onSelect,
    required this.onStartEditing,
    required this.onRectChanged,
    required this.onContentChanged,
    required this.onContextMenu,
  });

  @override
  State<TextZoneWidget> createState() => _TextZoneWidgetState();
}

class _TextZoneWidgetState extends State<TextZoneWidget> {

  // Contrôleur Quill de la zone : sert à l'affichage ET au formatage.
  late QuillController _controller;
  StreamSubscription<DocChange>? _changesSubscription;

  // Focus et défilement de l'éditeur. Créés UNE fois ici : QuillEditor.basic
  // en recréerait de nouveaux à chaque build, et le focus serait perdu.
  final FocusNode _editorFocus = FocusNode();
  final ScrollController _editorScroll = ScrollController();

  // Rectangle (pixels du canvas) pendant un geste en cours.
  // null = pas de geste : on affiche la position enregistrée.
  // On ne sauvegarde qu'à la fin du geste, pas à chaque pixel.
  Rect? _gestureRect;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _createController();
    // Fiche en édition : quand on clique dans la zone, l'écran branche la
    // barre Quill complète sur son controller
    _editorFocus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant TextZoneWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Nouvelle version de la zone venue de la base (après sauvegarde) :
    // le geste est terminé, on reprend la position enregistrée.
    if (!identical(oldWidget.zone, widget.zone)) {
      _gestureRect = null;
    }

    // Passage lecture ↔ édition : le controller dépend du mode (lecture
    // seule, règles de saisie) → on le recrée.
    final bool modeChanged = oldWidget.canEditLayout != widget.canEditLayout ||
        oldWidget.canEditContent != widget.canEditContent;

    // Contenu modifié ailleurs que par ce controller → on le recrée.
    // (Quand c'est NOUS qui avons sauvegardé, le contenu est identique.)
    // Jamais pendant l'édition (mode format, ou saisie en cours) : le
    // controller est branché sur la barre, et certaines actions font
    // plusieurs sauvegardes d'affilée → la base peut renvoyer un état
    // intermédiaire. Pendant l'édition, c'est le controller qui fait foi.
    final bool contentChanged = !widget.isEditing &&
        !oldWidget.isEditing &&
        !_editorFocus.hasFocus &&
        widget.zone.content != _currentContentJson();

    if (modeChanged || contentChanged) {
      _disposeController();
      _createController();
    } else if (oldWidget.isEditing && !widget.isEditing && _isFilling && _plainText.isEmpty) {
      // Fin de l'édition d'une zone de fiche laissée vide : le placeholder
      // revient, avec son design
      _restorePlaceholder();
    }

    // Sortie du mode édition : on enlève la sélection et le curseur.
    if (oldWidget.isEditing && !widget.isEditing) {
      _editorFocus.unfocus();
      _controller.updateSelection(
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      );
    }
  }

  @override
  void dispose() {
    _editorFocus.removeListener(_onFocusChanged);
    _disposeController();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  /// Texte fixe : contenu modifiable dans la template.
  bool get _isFixedText => widget.zone.isLocked;

  /// Vrai quand on peut taper dans la zone (texte fixe en édition, dans
  /// la template).
  bool get _isTyping => widget.isEditing && _isFixedText;

  /// Fiche en édition, zone de texte : on la remplit.
  bool get _isFilling => widget.canEditContent && !_isFixedText;

  /// Fiche en lecture : ni la mise en page ni le contenu ne changent.
  bool get _isReading => !widget.canEditLayout && !widget.canEditContent;

  /// Le texte actuel de la zone, sans espaces autour.
  String get _plainText => _controller.document.toPlainText().trim();

  /// La zone contient encore exactement le placeholder de la template.
  bool get _hasPlaceholder =>
      _plainText == _placeholderDocument.toPlainText().trim() ||
      _plainText == kPlaceholderText.trim();

  /// Zone "vide" : placeholder ou rien. Invisible en lecture.
  bool get _isEmpty => _plainText.isEmpty || _hasPlaceholder;

  /// Styles Quill des zones de texte : comme ceux de Quill, mais le texte
  /// sans taille choisie fait kCanvasDefaultFontSize (34) au lieu de 16
  /// (16 px est minuscule sur une page de 1240 px de large).
  /// Paragraphes et listes ; le reste (gras, couleurs…) ne change pas.
  /// Les liens restent foncés : la page est blanche, même en thème sombre.
  static DefaultStyles _canvasTextStyles(BuildContext context) {
    final DefaultStyles quill = DefaultStyles.getInstance(context);
    final DefaultTextBlockStyle paragraph = quill.paragraph!;
    final DefaultListBlockStyle lists = quill.lists!;
    TextStyle bigger(TextStyle style) => style.copyWith(fontSize: kCanvasDefaultFontSize);

    return DefaultStyles(
      link: quill.link!.copyWith(color: AppColors.pageLink),
      paragraph: paragraph.copyWith(style: bigger(paragraph.style)),
      lists: DefaultListBlockStyle(
        bigger(lists.style),
        lists.horizontalSpacing,
        lists.verticalSpacing,
        lists.lineSpacing,
        lists.decoration,
        lists.checkboxUIBuilder,
        indentWidthBuilder: lists.indentWidthBuilder,
        numberPointWidthBuilder: lists.numberPointWidthBuilder,
      ),
    );
  }

  /// Crée le controller à partir du contenu stocké (Delta JSON), ou de
  /// [content] s'il est donné (ex. placeholder remis).
  void _createController({String? content}) {
    content ??= widget.zone.content;
    Document document = (content != null && content.isNotEmpty)
        ? Document.fromJson(jsonDecode(content))
        : Document();

    // Fiche en édition : une zone enregistrée vide (ex. quittée pendant
    // un changement de page) s'affiche avec son placeholder
    if (_isFilling && document.toPlainText().trim().isEmpty) {
      document = Document.fromJson(jsonDecode(_placeholderJson));
    }

    _controller = QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
      // Règles de saisie selon le mode :
      // - fiche, zone de texte : dans une zone vide, le texte tapé prend
      //   le design de la template ;
      // - template, zone de texte : refuse toute modification du TEXTE
      //   (frappe, collage, suppression) — le formatage passe par
      //   formatText, qui n'est pas concerné ;
      // - texte fixe : pas de blocage (null).
      onReplaceText: _isFilling
          ? _keepTemplateStyle
          : (_isFixedText ? null : (index, length, data) => false),
      // Lecture : texte sélectionnable et défilable, mais pas modifiable
      readOnly: _isReading,
      // Copier-coller qui marche sous Windows (voir quill_clipboard.dart)
      config: appQuillControllerConfig,
    );

    // Chaque changement (style, ou texte tapé pour un texte fixe) est
    // remonté pour être sauvegardé
    _changesSubscription = _controller.document.changes.listen((_) {
      widget.onContentChanged(_currentContentJson());
    });
  }

  void _disposeController() {
    _changesSubscription?.cancel();
    _controller.dispose();
  }

  /// Contenu actuel du controller, au format stocké en base.
  String _currentContentJson() =>
      jsonEncode(_controller.document.toDelta().toJson());


  //////////////////////////////////////////////////////
  //          SAISIE DANS UNE FICHE (PLACEHOLDER)     //
  //////////////////////////////////////////////////////

  // Le placeholder vient de la template, avec son design. Il est gardé à
  // part (TextZone.placeholder) : on peut toujours le remettre, et le texte
  // tapé dans une zone vide prend son design.

  /// Placeholder de la zone (Delta JSON) ; ancien format : celui par défaut.
  String get _placeholderJson => widget.zone.placeholder ?? placeholderDelta();

  /// Le placeholder en tant que document Quill (lu une seule fois).
  late final Document _placeholderDocument =
      Document.fromJson(jsonDecode(_placeholderJson));

  /// Design "de caractère" du placeholder (police, taille, couleur, gras…).
  /// L'alignement, lui, est porté par le retour à la ligne final, qui reste.
  Style get _placeholderStyle => Style.attr({
        for (final Attribute attribute
            in _placeholderDocument.collectStyle(0, 0).attributes.values)
          if (attribute.isInline) attribute.key: attribute,
      });

  /// Appelé par Quill AVANT chaque modification du texte. Si la zone est
  /// vide, ce qui est tapé prend le design du placeholder (toggledStyle =
  /// style appliqué au prochain texte inséré). La modification passe
  /// toujours (return true).
  bool _keepTemplateStyle(int index, int length, Object? data) {
    if (_plainText.isEmpty) _controller.toggledStyle = _placeholderStyle;
    return true;
  }

  /// Fiche en édition, clic dans la zone (focus) : la barre Quill complète
  /// est branchée sur ce controller ; si la zone contient le placeholder,
  /// elle se vide.
  ///
  /// La SORTIE de la zone n'est pas détectée ici : ouvrir un menu de la
  /// barre (police, couleur…) retire aussi le focus. Elle est détectée
  /// quand l'écran met fin à l'édition (isEditing repasse à false, voir
  /// didUpdateWidget) : clic sur le fond, Échap, Terminer, autre zone…
  void _onFocusChanged() {
    if (!_isFilling || !_editorFocus.hasFocus) return;
    widget.onStartEditing(_controller);
    if (_hasPlaceholder) _clearPlaceholder();
  }

  /// Vide la zone (on garde le retour à la ligne final, qui porte
  /// l'alignement) ; le curseur est prêt avec le design de la template.
  void _clearPlaceholder() {
    _controller.replaceText(
      0,
      _controller.document.length - 1,
      '',
      const TextSelection.collapsed(offset: 0),
    );
    _controller.toggledStyle = _placeholderStyle;
  }

  /// Remet le placeholder d'origine (avec son design) dans la zone et
  /// l'enregistre. Appelé depuis didUpdateWidget (un build suit : pas de
  /// setState).
  void _restorePlaceholder() {
    final String json = _placeholderJson;
    widget.onContentChanged(json);
    _disposeController();
    _createController(content: json);
  }


  //////////////////////////////////////////////////////
  //                   GÉOMÉTRIE                      //
  //////////////////////////////////////////////////////

  /// Position enregistrée, convertie de fractions en pixels du canvas.
  Rect get _savedRect => Rect.fromLTWH(
        widget.zone.topLeftCornerX * widget.canvasSize.width,
        widget.zone.topLeftCornerY * widget.canvasSize.height,
        widget.zone.width * widget.canvasSize.width,
        widget.zone.height * widget.canvasSize.height,
      );

  /// Rectangle affiché : celui du geste en cours, sinon l'enregistré.
  Rect get _rect => _gestureRect ?? _savedRect;

  /// Demi-taille d'une poignée, en pixels du canvas (≈ 6 px à l'écran).
  double get _handleHalf => 6 * widget.uiScale;

  /// Taille minimale d'une zone (≈ 24 px à l'écran).
  double get _minSize => 24 * widget.uiScale;

  /// Déplace la zone sans la faire sortir de la page.
  void _move(Offset delta) {
    final Rect r = _rect;
    final double maxLeft = widget.canvasSize.width - r.width;
    final double maxTop = widget.canvasSize.height - r.height;
    setState(() {
      _gestureRect = Rect.fromLTWH(
        (r.left + delta.dx).clamp(0, maxLeft),
        (r.top + delta.dy).clamp(0, maxTop),
        r.width,
        r.height,
      );
    });
  }

  /// Redimensionne depuis la poignée (ax, ay) :
  /// ax = -1 bord gauche, 1 bord droit, 0 aucun ; idem ay pour haut/bas.
  /// Le bord opposé ne bouge pas. Taille minimale et bords de page respectés.
  void _resize(int ax, int ay, Offset delta) {
    final Rect r = _rect;
    double left = r.left, top = r.top, right = r.right, bottom = r.bottom;
    final double maxW = widget.canvasSize.width;
    final double maxH = widget.canvasSize.height;

    if (ax == -1) left = (left + delta.dx).clamp(0, right - _minSize);
    if (ax == 1) right = (right + delta.dx).clamp(left + _minSize, maxW);
    if (ay == -1) top = (top + delta.dy).clamp(0, bottom - _minSize);
    if (ay == 1) bottom = (bottom + delta.dy).clamp(top + _minSize, maxH);

    setState(() => _gestureRect = Rect.fromLTRB(left, top, right, bottom));
  }

  /// Fin d'un geste : on remonte la nouvelle position en fractions.
  void _commitGesture() {
    final Rect? r = _gestureRect;
    if (r == null) return;
    final Size c = widget.canvasSize;
    widget.onRectChanged(Rect.fromLTWH(
      r.left / c.width,
      r.top / c.height,
      r.width / c.width,
      r.height / c.height,
    ));
  }


  //////////////////////////////////////////////////////
  //                     ACTIONS                      //
  //////////////////////////////////////////////////////

  /// Double-clic : sélectionne tout le texte, puis donne le controller à
  /// l'écran, qui branche la barre Quill dessus.
  /// - zone de texte : la sélection reste "tout", la barre agit sur toute la zone ;
  /// - texte fixe : l'éditeur prend le focus ; taper remplace le texte
  ///   sélectionné, et on peut ensuite sélectionner librement.
  void _startEditing() {
    widget.onSelect();
    _controller.updateSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: _controller.document.length - 1,
      ),
      ChangeSource.local,
    );
    widget.onStartEditing(_controller);

    if (_isFixedText) {
      // L'éditeur ne devient cliquable qu'au prochain build (isEditing) :
      // on attend la fin de l'image en cours pour lui donner le focus.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editorFocus.requestFocus();
      });
    }
  }

  /// Clic droit : sélectionne la zone, puis demande le menu commun.
  void _showContextMenu(TapUpDetails details) {
    widget.onSelect();
    widget.onContextMenu(details.globalPosition);
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // Lecture de fiche : une zone de texte vide (placeholder ou rien)
    // n'apparaît pas
    if (_isReading && !_isFixedText && _isEmpty) {
      return const SizedBox.shrink();
    }

    final double h = _handleHalf;

    // Le widget déborde de la zone de h de chaque côté : les poignées
    // sont à cheval sur la bordure, et Flutter ne détecte les clics QUE
    // dans les limites d'un widget.
    return Positioned.fromRect(
      rect: _rect.inflate(h),
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.all(h),
              child: widget.canEditLayout ? _buildBody() : _buildSheetBody(),
            ),
          ),
          if (widget.canEditLayout && widget.isSelected && !widget.isEditing)
            ..._buildHandles(),
        ],
      ),
    );
  }

  /// Dans une fiche : la zone ne bouge pas, les clics vont directement à
  /// l'éditeur (placer le curseur, sélectionner, défiler, liens).
  /// - zone de texte en édition : pointillés, saisie directe ;
  /// - texte fixe : jamais de bord, non modifiable (celui de la template) ;
  /// - lecture : aucun bord, texte défilable mais pas modifiable.
  Widget _buildSheetBody() {
    final double px = widget.uiScale; // 1 pixel d'écran
    final bool showDashedBorder = widget.decorated && _isFilling;

    return CustomPaint(
      foregroundPainter: showDashedBorder
          ? DashedBorderPainter(
              color: Colors.grey.withValues(alpha: 0.8),
              strokeWidth: px,
              dashLength: 6 * px,
            )
          : null,
      // ClipRect : le texte qui dépasse est coupé (il défile à l'intérieur)
      child: ClipRect(
        child: IgnorePointer(
          // Texte fixe en édition de fiche : ni clic ni saisie
          ignoring: _isFixedText && widget.canEditContent,
          child: MouseRegion(
            cursor: _isFilling ? SystemMouseCursors.text : MouseCursor.defer,
            // Clic sur le texte = focus → en lecture, Ctrl+C / Ctrl+A
            // marchent (en saisie, l'éditeur prenait déjà le focus)
            child: FocusOnPointerDown(
              focusNode: _editorFocus,
              child: QuillEditor.basic(
                controller: _controller,
                focusNode: _editorFocus,
                scrollController: _editorScroll,
                config: QuillEditorConfig(
                  showCursor: _isFilling,
                  padding: EdgeInsets.zero,
                  // Couleurs texturées (doré, marbres) du texte
                  customStyleBuilder: textTextureStyle,
                  // Texte sans taille choisie : 34 px de la page
                  customStyles: _canvasTextStyles(context),
                  // Lien cliqué (lecture) : objet de l'appli, ou site web
                  onLaunchUrl: (url) => openLink(context, url), // interne ou web
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Le texte + la bordure. Capte clic, double-clic, clic droit et glisser.
  /// Pendant la saisie d'un texte fixe, ces gestes sont coupés : les clics
  /// vont à l'éditeur (placer le curseur, sélectionner du texte).
  Widget _buildBody() {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final double px = widget.uiScale; // 1 pixel d'écran

    // Bordure pleine : colorée si sélectionnée, autre couleur en édition.
    // Au repos : trait gris pour un texte fixe ; pour une zone de texte,
    // pas de bordure ici, ce sont les pointillés dessinés plus bas.
    // Sans décorations (lecture de fiche) : ni bordure ni pointillés.
    final Border? border = !widget.decorated
        ? null
        : widget.isEditing
            ? Border.all(color: colors.tertiary, width: 2 * px)
            : widget.isSelected
                ? Border.all(color: colors.primary, width: 2 * px)
                : _isFixedText
                    ? Border.all(color: Colors.grey.withValues(alpha: 0.6), width: px)
                    : null;
    final bool showDashedBorder = widget.decorated && border == null;

    // En saisie : aucun geste ici (null), tout va à l'éditeur
    final bool gesturesOn = !_isTyping;

    return GestureDetector(
      onTap: gesturesOn ? widget.onSelect : null,
      onDoubleTap: gesturesOn ? _startEditing : null,
      onSecondaryTapUp: gesturesOn ? _showContextMenu : null,
      // Pas de déplacement en mode édition (on règle le style / le texte)
      onPanStart: widget.isEditing ? null : (_) => widget.onSelect(),
      onPanUpdate: widget.isEditing ? null : (d) => _move(d.delta),
      onPanEnd: widget.isEditing ? null : (_) => _commitGesture(),
      child: MouseRegion(
        cursor: _isTyping
            ? SystemMouseCursors.text
            : widget.isSelected && !widget.isEditing
                ? SystemMouseCursors.move
                : SystemMouseCursors.click,
        child: CustomPaint(
          // Pointillés par-dessus le texte (zone de texte au repos)
          foregroundPainter: showDashedBorder
              ? DashedBorderPainter(
                  color: Colors.grey.withValues(alpha: 0.8),
                  strokeWidth: px,
                  dashLength: 6 * px,
                )
              : null,
          child: Container(
            decoration: BoxDecoration(
              border: border,
              color: widget.isSelected
                  ? colors.primary.withValues(alpha: 0.06)
                  : null,
            ),
            // ClipRect : le texte qui dépasse de la zone est coupé.
            // IgnorePointer : hors saisie, l'éditeur ne prend ni clic ni
            // focus → impossible de taper ou de perdre la sélection.
            child: ClipRect(
              child: IgnorePointer(
                ignoring: !_isTyping,
                child: QuillEditor.basic(
                  controller: _controller,
                  focusNode: _editorFocus,
                  scrollController: _editorScroll,
                  config: QuillEditorConfig(
                    showCursor: _isTyping,
                    padding: EdgeInsets.zero,
                    // Couleurs texturées (doré, marbres) du texte
                    customStyleBuilder: textTextureStyle,
                    // Texte sans taille choisie : 34 px de la page
                    customStyles: _canvasTextStyles(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Les 8 poignées : 4 coins + 4 milieux de bords.
  List<Widget> _buildHandles() {
    const List<(int, int)> positions = [
      (-1, -1), (0, -1), (1, -1),
      (-1, 0),           (1, 0),
      (-1, 1),  (0, 1),  (1, 1),
    ];
    return [
      for (final (ax, ay) in positions)
        Positioned.fill(
          child: Align(
            alignment: Alignment(ax.toDouble(), ay.toDouble()),
            child: _buildHandle(ax, ay),
          ),
        ),
    ];
  }

  /// Une poignée : petit carré blanc bordé, avec le curseur adapté.
  Widget _buildHandle(int ax, int ay) {
    final double size = 2 * _handleHalf;
    final ColorScheme colors = Theme.of(context).colorScheme;

    return GestureDetector(
      onPanUpdate: (d) => _resize(ax, ay, d.delta),
      onPanEnd: (_) => _commitGesture(),
      child: MouseRegion(
        cursor: _cursorFor(ax, ay),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: colors.primary, width: widget.uiScale),
          ),
        ),
      ),
    );
  }

  /// Curseur de redimensionnement selon la poignée.
  MouseCursor _cursorFor(int ax, int ay) {
    if (ax == 0) return SystemMouseCursors.resizeUpDown;
    if (ay == 0) return SystemMouseCursors.resizeLeftRight;
    // Coins : haut-gauche/bas-droite ou haut-droite/bas-gauche
    return ax == ay
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.resizeUpRightDownLeft;
  }
}
