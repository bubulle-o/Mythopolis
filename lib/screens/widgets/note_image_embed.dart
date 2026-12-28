import 'dart:io';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/utils/decode_size.dart';
import 'package:mythopolis/utils/enum.dart';


//////////////////////////////////////////////////////
//            AFFICHAGE DES IMAGES DES NOTES        //
//////////////////////////////////////////////////////

/// Dit à Quill comment afficher une image insérée dans une note
/// (remplace l'affichage de flutter_quill_extensions).
///
/// Dans le texte (Delta JSON), une image est :
///   {"insert": {"image": "chemin du fichier"}, "attributes": {"width": "420"}}
/// "width" = largeur choisie avec les poignées, en pixels écran. Sans
/// "width" : taille naturelle de l'image.
///
/// Dans tous les cas, l'image ne dépasse jamais la largeur du texte et
/// n'est jamais déformée (la hauteur suit la largeur).
///
/// En édition : un clic sur l'image la sélectionne (cadre + poignées aux
/// coins). On tire un coin pour la redimensionner. Suppr ou Retour
/// arrière la supprime (c'est une sélection normale pour Quill).
class NoteImageEmbedBuilder extends EmbedBuilder {
  /// Focus de l'éditeur : redonné au clic sur l'image, pour que
  /// Suppr / Retour arrière agissent bien sur elle.
  final FocusNode? focusNode;

  const NoteImageEmbedBuilder({this.focusNode});

  @override
  String get key => BlockEmbed.imageType; // "image"

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    return _NoteImage(
      controller: embedContext.controller,
      node: embedContext.node,
      readOnly: embedContext.readOnly,
      focusNode: focusNode,
    );
  }
}


class _NoteImage extends StatefulWidget {
  final QuillController controller;
  final Embed node;
  final bool readOnly;
  final FocusNode? focusNode;

  const _NoteImage({
    required this.controller,
    required this.node,
    required this.readOnly,
    required this.focusNode,
  });

  @override
  State<_NoteImage> createState() => _NoteImageState();
}

class _NoteImageState extends State<_NoteImage> {

  // Pour mesurer la taille réelle de l'image à l'écran
  final GlobalKey _imageKey = GlobalKey();

  /// Largeur pendant qu'on tire une poignée (null = pas de glissement).
  /// Enregistrée dans la note seulement au lâcher : un seul Ctrl+Z
  /// annule tout le redimensionnement.
  double? _dragWidth;

  /// Largeur disponible (celle du texte), mise à jour à chaque layout.
  double _maxWidth = double.infinity;

  /// Vrai si l'image est sélectionnée (affiche cadre et poignées).
  bool _selected = false;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _selected = _computeSelected();
  }

  @override
  void didUpdateWidget(covariant _NoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    _selected = _computeSelected();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  /// À chaque changement de sélection : on ne reconstruit que si l'image
  /// vient d'être sélectionnée ou désélectionnée.
  void _onControllerChanged() {
    final bool selected = _computeSelected();
    if (selected != _selected && mounted) setState(() => _selected = selected);
  }


  //////////////////////////////////////////////////////
  //                  ÉTAT DE L'IMAGE                 //
  //////////////////////////////////////////////////////

  /// Position de l'image dans le document (une image compte pour 1
  /// caractère).
  int get _offset => widget.node.documentOffset;

  /// Sélectionnée = la sélection de l'éditeur couvre exactement l'image.
  bool _computeSelected() {
    // parent null = image retirée du document (en cours de suppression)
    if (widget.readOnly || widget.node.parent == null) return false;
    final TextSelection selection = widget.controller.selection;
    return selection.start == _offset && selection.end == _offset + 1;
  }

  /// Largeur enregistrée dans la note (null = taille naturelle).
  double? get _storedWidth {
    final value = widget.node.style.attributes[Attribute.width.key]?.value;
    return value == null ? null : double.tryParse(value.toString());
  }

  /// Alignement du paragraphe (bouton gauche / centre / droite de la barre).
  Alignment get _alignment {
    final value = widget.node.parent?.style.attributes[Attribute.align.key]?.value;
    return switch (value) {
      'center' => Alignment.center,
      'right' => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
  }


  //////////////////////////////////////////////////////
  //                     ACTIONS                      //
  //////////////////////////////////////////////////////

  /// Clic sur l'image : on la sélectionne (comme un caractère).
  void _select() {
    widget.focusNode?.requestFocus();
    widget.controller.updateSelection(
      TextSelection(baseOffset: _offset, extentOffset: _offset + 1),
      ChangeSource.local,
    );
  }

  /// Début du glissement d'une poignée : on part de la largeur affichée.
  void _startResize() {
    final Size? size = _imageKey.currentContext?.size;
    if (size == null) return;
    setState(() => _dragWidth = size.width);
  }

  /// Glissement : [dx] pixels vers la droite. [fromRight] : poignée de
  /// droite (tirer à droite agrandit) ou de gauche (tirer à gauche agrandit).
  void _resize(double dx, bool fromRight) {
    final double? current = _dragWidth;
    if (current == null) return;
    final double max = _maxWidth;
    final double min = kNoteImageMinWidth < max ? kNoteImageMinWidth : max;
    setState(() {
      _dragWidth = (current + (fromRight ? dx : -dx)).clamp(min, max);
    });
  }

  /// Lâcher : la largeur est enregistrée dans le texte de la note.
  void _endResize() {
    final double? width = _dragWidth;
    if (width == null) return;
    widget.controller.formatText(
      _offset,
      1,
      WidthAttribute(width.round().toString()),
    );
    // On garde l'image sélectionnée après le redimensionnement
    widget.controller.updateSelection(
      TextSelection(baseOffset: _offset, extentOffset: _offset + 1),
      ChangeSource.local,
    );
    setState(() => _dragWidth = null);
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final String path = widget.node.value.data.toString();

    return LayoutBuilder(
      builder: (context, constraints) {
        _maxWidth = constraints.maxWidth;

        // Largeur voulue : pendant un glissement, sinon celle enregistrée,
        // toujours limitée à la largeur du texte
        final double? wanted = _dragWidth ?? _storedWidth;
        final double? width = wanted?.clamp(0, _maxWidth).toDouble();

        // Largeur de DÉCODAGE (mémoire, voir decodeWidth) : celle
        // enregistrée, sinon la largeur du texte (l'image ne la dépasse
        // jamais). PAS celle du glissement : pendant qu'on tire une
        // poignée, l'image n'est pas redécodée à chaque pas (elle peut être
        // un peu floue) ; elle l'est au lâcher, une fois la largeur
        // enregistrée. Une image plus petite n'est jamais agrandie.
        final double shown = (_storedWidth ?? _maxWidth).clamp(0, _maxWidth).toDouble();
        final int? cacheWidth = shown.isFinite && shown > 0
            ? decodeWidth(context, shown, maxWidth: kNoteImageMaxSide)
            : null;

        // Sans largeur : taille naturelle, plafonnée à la largeur du texte
        final Widget image = ConstrainedBox(
          key: _imageKey,
          constraints: BoxConstraints(maxWidth: _maxWidth),
          child: Image.file(
            File(path),
            width: width,
            cacheWidth: cacheWidth,
            gaplessPlayback: true, // pas de clignotement quand on la redécode
            fit: BoxFit.contain, // jamais déformée
            filterQuality: FilterQuality.medium,
            // Image introuvable : image « introuvable », à la largeur
            // choisie (200 px si aucune)
            errorBuilder: (context, error, stackTrace) => ImageNotFound(width: width ?? 200),
          ),
        );

        // Lecture : l'image seule
        if (widget.readOnly) {
          return Align(alignment: _alignment, child: image);
        }

        // Édition : clic = sélection ; si sélectionnée, cadre + poignées
        return Align(
          alignment: _alignment,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: _select,
              child: Stack(
                children: [
                  image,
                  if (_selected) ..._buildSelectionDecorations(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Cadre bleu autour de l'image + une poignée à chaque coin.
  List<Widget> _buildSelectionDecorations() {
    final Color color = Theme.of(context).colorScheme.primary;

    return [
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: color, width: 2)),
          ),
        ),
      ),
      for (final Alignment corner in const [
        Alignment.topLeft, Alignment.topRight,
        Alignment.bottomLeft, Alignment.bottomRight,
      ])
        Align(
          alignment: corner,
          child: _buildCornerHandle(corner, color),
        ),
    ];
  }

  /// Poignée d'un coin : petit carré qu'on tire pour redimensionner.
  Widget _buildCornerHandle(Alignment corner, Color color) {
    final bool fromRight = corner.x > 0;
    return MouseRegion(
      // Haut-gauche / bas-droite : flèche "\" ; les deux autres : "/"
      cursor: corner.x == corner.y
          ? SystemMouseCursors.resizeUpLeftDownRight
          : SystemMouseCursors.resizeUpRightDownLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => _startResize(),
        onPanUpdate: (details) => _resize(details.delta.dx, fromRight),
        onPanEnd: (_) => _endResize(),
        onPanCancel: () => setState(() => _dragWidth = null),
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: color, width: 2),
          ),
        ),
      ),
    );
  }
}
