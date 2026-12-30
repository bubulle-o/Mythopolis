import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_quill/flutter_quill.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/map_pin.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/screens/widgets/graphism_manager.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/utils/icon_catalog.dart';


//////////////////////////////////////////////////////
//                  ICÔNE D'UN PIN                  //
//////////////////////////////////////////////////////

/// Dessin d'un pin : son design (images `pin_<design>_<n>.png`, même
/// système que les dossiers, voir IconCatalog), colorié.
/// Carré de [size] pixels ; le point désigné est le milieu du bas, ou le
/// CENTRE pour une icône globale (elle n'a pas de pointe) : voir [rectAt].
class PinIcon extends StatelessWidget {
  final IconStyle style;
  final double size;

  const PinIcon({super.key, required this.style, required this.size});

  /// La place du dessin de [pin] quand il désigne le point [point].
  static Rect rectAt(Offset point, MapPin pin) {
    final double size = pin.size.pixels;
    final bool centered = IconCatalog.globalIcon(pin.iconDesign) != null;
    return Rect.fromLTWH(
      point.dx - size / 2,
      centered ? point.dy - size / 2 : point.dy - size,
      size,
      size,
    );
  }

  @override
  Widget build(BuildContext context) =>
      ObjectIcon(kind: ObjectKind.pin, style: style, size: size);
}


//////////////////////////////////////////////////////
//            FENÊTRE NOM + TEXTE D'UN PIN          //
//////////////////////////////////////////////////////

/// Résultat de la fenêtre : le nom et le texte (Delta JSON, null si vide).
typedef PinText = ({String name, String? content});

/// Fenêtre pour écrire le nom (obligatoire) et le texte (facultatif) d'un
/// pin. Le texte a la barre de mise en forme des notes, avec les liens
/// internes, sans les images. Retourne null si annulé.
class PinTextDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final String? initialContent;

  const PinTextDialog({
    super.key,
    required this.title,
    this.initialName = '',
    this.initialContent,
  });

  static Future<PinText?> show(
    BuildContext context, {
    required String title,
    String initialName = '',
    String? initialContent,
  }) {
    return showDialog<PinText>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) => PinTextDialog(
        title: title,
        initialName: initialName,
        initialContent: initialContent,
      ),
    );
  }

  @override
  State<PinTextDialog> createState() => _PinTextDialogState();
}

class _PinTextDialogState extends State<PinTextDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.initialName);
  late final QuillController _textController;

  // Focus et défilement de l'éditeur, créés UNE fois : QuillEditor.basic
  // en recréerait à chaque reconstruction de la fenêtre (à chaque lettre
  // du nom), et l'éditeur perdrait son focus et sa sélection — les
  // boutons de la barre n'agissaient alors plus sur le bon texte.
  final FocusNode _editorFocus = FocusNode();
  final ScrollController _editorScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final String? content = widget.initialContent;
    // Copier-coller sous Windows, sans les images (voir quill_clipboard.dart)
    _textController = TextOnlyQuillController(
      document: (content != null && content.isNotEmpty)
          ? Document.fromJson(jsonDecode(content))
          : Document(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    // Pour (dés)activer « Valider » selon que le nom est rempli
    _nameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _textController.dispose();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  bool get _canSubmit => _nameController.text.trim().isNotEmpty;

  /// Clic sur la barre d'outils alors que le curseur est dans le champ
  /// « Nom » : on donne d'abord le focus à l'éditeur, pour que le style
  /// choisi (gras, police…) s'applique bien au texte du pin.
  void _focusEditorFromToolbar(PointerDownEvent _) {
    if (!_editorFocus.hasFocus) _editorFocus.requestFocus();
  }

  /// Valide : nom + texte (null si le texte est vide).
  void _submit() {
    if (!_canSubmit) return;
    final bool emptyText = _textController.document.toPlainText().trim().isEmpty;
    Navigator.pop<PinText>(context, (
      name: _nameController.text.trim(),
      content: emptyText ? null : jsonEncode(_textController.document.toDelta().toJson()),
    ));
  }

  // (Dialog simple et non AlertDialog : AlertDialog mesure son contenu
  // d'une façon qui perturbe l'éditeur et sa barre d'outils.)
  @override
  Widget build(BuildContext context) {
    // Fenêtre libre, dans le cadre des menus (bord doré, fond sombre)
    return FramedDialog.custom(
      child: SizedBox(
        // Assez large pour que la barre d'outils (image très allongée) ait
        // des boutons lisibles, sans dépasser l'écran
        width: math.min(1200, MediaQuery.sizeOf(context).width * 0.9),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Titre en or, puis le trait doré
              Text(widget.title, style: MenuLook.title(context), textAlign: TextAlign.center),
              const MenuDivider(),
              TextField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nom'),
                onSubmitted: (_) => _submit(), // touche Entrée
              ),
              const SizedBox(height: 16),
              const Text('Texte (facultatif)'),
              const SizedBox(height: 4),
              // Barre des pins (comme les notes, sans image ni recherche)
              Listener(
                onPointerDown: _focusEditorFromToolbar,
                child: QuillToolbar(
                  controller: _textController,
                  kind: TextToolbarKind.pinText,
                ),
              ),
              Container(
                height: 240,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  // Bordure discrète, de la couleur du texte des menus
                  border: Border.all(color: MenuLook.text(context).withValues(alpha: 0.25)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: QuillEditor.basic(
                  controller: _textController,
                  focusNode: _editorFocus,
                  scrollController: _editorScroll,
                  config: const QuillEditorConfig(
                    // Clic n'importe où dans le cadre : le curseur y va
                    expands: true,
                    // Couleurs texturées (doré, marbres) du texte
                    customStyleBuilder: textTextureStyle,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler'),
                  ),
                  TextButton(
                    onPressed: _canSubmit ? _submit : null,
                    child: const Text('Valider'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


//////////////////////////////////////////////////////
//              FENÊTRE APPARENCE D'UN PIN          //
//////////////////////////////////////////////////////

/// Résultat : l'apparence de l'icône (design + couleurs) et la taille.
typedef PinAppearance = ({IconStyle style, PinSize size});

/// Choix du design (le 1er choix est « + » : créer un nouveau design),
/// des couleurs (un rond par couche coloriable) et de la taille.
/// Retourne null si annulé.
class PinAppearanceDialog extends StatefulWidget {
  final MapPin pin;

  const PinAppearanceDialog({super.key, required this.pin});

  static Future<PinAppearance?> show(BuildContext context, MapPin pin) {
    return showDialog<PinAppearance>(
      context: context,
      builder: (context) => PinAppearanceDialog(pin: pin),
    );
  }

  @override
  State<PinAppearanceDialog> createState() => _PinAppearanceDialogState();
}

class _PinAppearanceDialogState extends State<PinAppearanceDialog> {
  late IconStyle _style = widget.pin.iconStyle;
  late PinSize _size = widget.pin.size;

  /// « + » : création d'un design de pin ; s'il est créé, il est choisi.
  Future<void> _createDesign() async {
    final String? design = await showIconCreator(context, ObjectKind.pin);
    if (design == null || !mounted) return;
    setState(() => _style = styleForDesign(ObjectKind.pin, _style, design));
  }

  /// Clic sur le rond de la couche [index] : choix de sa couleur.
  Future<void> _pickColor(int index) async {
    final List<int> colors = resolvedColors(ObjectKind.pin, _style);
    final int? color = await pickIconColor(context,
        title: 'Couleur ${index + 1}',
        current: colors[index],
        allowTransparent: IconCatalog.canBeTransparent(ObjectKind.pin, _style.design, index));
    if (color == null || !mounted) return;
    colors[index] = color;
    setState(() => _style = IconStyle(_style.design, colors));
  }

  @override
  Widget build(BuildContext context) {
    final List<int> colors = resolvedColors(ObjectKind.pin, _style);
    return FramedDialog(
      title: const Text('Apparence de l\'épingle'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Design'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // 1er choix : « + » (nouveau design)
                _buildChoiceBox(
                  tooltip: 'Nouveau design',
                  selected: false,
                  onTap: _createDesign,
                  child: const Icon(Icons.add, size: 32),
                ),
                for (final String design in IconCatalog.designs(ObjectKind.pin))
                  _buildChoiceBox(
                    tooltip: IconCatalog.label(design),
                    selected: design == _style.design,
                    onTap: () => setState(
                        () => _style = styleForDesign(ObjectKind.pin, _style, design)),
                    child: PinIcon(
                        style: styleForDesign(ObjectKind.pin, _style, design), size: 44),
                  ),
              ],
            ),
            // Un rond de couleur par couche coloriable
            if (colors.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Couleurs'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  for (int i = 0; i < colors.length; i++)
                    Tooltip(
                      message: 'Couleur ${i + 1}',
                      child: InkWell(
                        onTap: () => _pickColor(i),
                        customBorder: const CircleBorder(),
                        child: IconColorDot(color: colors[i]),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            const Text('Taille'),
            const SizedBox(height: 8),
            SegmentedButton<PinSize>(
              segments: [
                for (final PinSize size in PinSize.values)
                  ButtonSegment(value: size, label: Text(size.label)),
              ],
              selected: {_size},
              onSelectionChanged: (selection) => setState(() => _size = selection.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => Navigator.pop<PinAppearance>(
            context,
            (style: IconStyle(_style.design, colors), size: _size),
          ),
          child: const Text('Valider'),
        ),
      ],
    );
  }

  /// Une case cliquable (design ou « + ») ; encadrée si choisie.
  Widget _buildChoiceBox({
    required String tooltip,
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) {
    // Choix actuel : bordure de la couleur des choix des menus
    final Color color = MenuLook.accent(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 60,
          height: 60,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? color : MenuLook.theme(context).dividerColor,
              width: selected ? 3 : 1,
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: child,
        ),
      ),
    );
  }
}


//////////////////////////////////////////////////////
//                BULLE DE LECTURE                  //
//////////////////////////////////////////////////////

/// Bulle affichée en lecture quand on clique sur un pin : le nom en
/// titre, puis le texte (s'il y en a), avec sa propre barre de défilement
/// s'il est long. Elle se déroule de haut en bas à l'ouverture.
/// Les liens internes du texte ouvrent la carte / fiche / note visée.
class PinBubble extends StatefulWidget {
  final MapPin pin;
  final double width;
  final double maxHeight;

  const PinBubble({
    super.key,
    required this.pin,
    required this.width,
    required this.maxHeight,
  });

  @override
  State<PinBubble> createState() => _PinBubbleState();
}

class _PinBubbleState extends State<PinBubble> {
  QuillController? _controller; // null : pas de texte
  final ScrollController _scrollController = ScrollController();
  // Focus du texte : donné au clic, pour que Ctrl+C / Ctrl+A marchent
  // (voir FocusOnPointerDown)
  final FocusNode _textFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final String? content = widget.pin.content;
    if (content != null && content.isNotEmpty) {
      _controller = QuillController(
        document: Document.fromJson(jsonDecode(content)),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: true,
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _scrollController.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final QuillController? controller = _controller;

    // Le cadre des menus (bord doré, fond sombre, texte blanc), comme le
    // menu du clic droit sur un dossier
    final Widget card = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: SizedBox(
        width: widget.width,
        child: MenuFrame(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Le nom : doré, police des titres des menus
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Text(widget.pin.name, style: MenuLook.title(context)),
              ),
              if (controller != null) ...[
                // Le trait doré des menus, d'un bord à l'autre
                const MenuDivider(spacing: 2, indent: 12),
                // Flexible : le texte prend la place restante et défile
                Flexible(
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      // Clic sur le texte = focus → copier (Ctrl+C) possible
                      child: FocusOnPointerDown(
                        focusNode: _textFocus,
                        child: QuillEditor.basic(
                          controller: controller,
                          focusNode: _textFocus,
                          config: QuillEditorConfig(
                            scrollable: false, // c'est la bulle qui défile
                            showCursor: false,
                            // Couleurs texturées (doré, marbres) du texte
                            customStyleBuilder: textTextureStyle,
                            onLaunchUrl: (url) => openLink(context, url), // interne ou web
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    // Animation « déroulé » : la bulle s'ouvre de haut en bas en 200 ms
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (context, value, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: value,
          child: child,
        ),
      ),
      child: card,
    );
  }
}
