import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/note_image_embed.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/utils/text_textures.dart';


//////////////////////////////////////////////////////
//             TEXTE AUTOUR D'UN ENCADRÉ            //
//////////////////////////////////////////////////////

/// L'encadré [box] à droite ; à gauche, [header] puis le texte [text], qui
/// reprend toute la largeur sous l'encadré. Page étroite : l'encadré est
/// au-dessus.
///
/// Quill ne sait pas faire passer un texte autour d'un objet. Alors :
/// 1. le texte entier est d'abord affiché dans la colonne de gauche ;
/// 2. on cherche la première ligne affichée sous le bas de l'encadré ;
/// 3. le texte est coupé là, en deux : le début reste à gauche, la fin est
///    dessous, sur toute la largeur.
/// (Limite : on ne peut pas sélectionner le début et la fin ensemble.)
class TextAroundBox extends StatefulWidget {
  final Widget header;

  /// Le texte (null = pas de texte). Doit être le MÊME objet tant que le
  /// texte ne change pas : un nouveau relance la mesure.
  final Delta? text;
  final Widget box;

  /// Largeur de l'encadré, et espace entre lui et le texte.
  static const double boxWidth = 340;
  static const double gap = 28;

  /// En dessous de cette largeur, l'encadré est au-dessus du texte.
  static const double minWidth = 700;

  const TextAroundBox({super.key, required this.header, required this.text, required this.box});

  @override
  State<TextAroundBox> createState() => _TextAroundBoxState();
}

class _TextAroundBoxState extends State<TextAroundBox> {
  // Pour mesurer le texte et l'encadré à l'écran
  final GlobalKey<EditorState> _editorKey = GlobalKey<EditorState>();
  final GlobalKey _boxKey = GlobalKey();

  /// Largeur pour laquelle le texte a été coupé.
  double? _width;

  /// Le début (à côté) et la fin (dessous) ; null = vide. Valables
  /// seulement si [_isSplit].
  bool _isSplit = false;
  Delta? _beside;
  Delta? _below;

  @override
  void didUpdateWidget(covariant TextAroundBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _isSplit = false; // à mesurer
  }

  /// Mesure le texte affiché en entier à gauche, puis le coupe.
  Future<void> _split(Delta text, double width) async {
    final BuildContext? editorContext = _editorKey.currentContext;
    if (!mounted || editorContext == null) return;

    // Les images du texte doivent être chargées : leur hauteur compte
    final List<Element> images = [];
    void findImages(Element element) {
      if (element.widget is Image) images.add(element);
      element.visitChildren(findImages);
    }
    editorContext.visitChildElements(findImages);
    if (images.isNotEmpty) {
      await Future.wait([
        for (final Element image in images)
          // Image introuvable : l'erreur est ignorée
          precacheImage((image.widget as Image).image, image, onError: (_, _) {}),
      ]);
      await WidgetsBinding.instance.endOfFrame; // affichées à leur taille
    }

    // Le texte ou la largeur ont changé pendant l'attente : une autre
    // mesure est déjà prévue
    if (!mounted || _isSplit || text != widget.text || width != _width) return;
    final int at = _findCut(text);
    final int length = Document.fromDelta(text).length;
    setState(() {
      _isSplit = true;
      _beside = at == 0 ? null : _start(text, at);
      _below = at >= length ? null : text.slice(at);
    });
  }

  /// L'endroit du texte où commence la première ligne affichée sous
  /// l'encadré (la longueur du texte : aucune).
  int _findCut(Delta text) {
    final RenderEditor editor = _editorKey.currentState!.renderEditor;
    final RenderBox box = _boxKey.currentContext!.findRenderObject()! as RenderBox;
    final Document document = Document.fromDelta(text);
    // Bas de l'encadré (+ 12 px d'air), vu depuis le haut du texte
    final double bottom =
        editor.globalToLocal(box.localToGlobal(Offset(0, box.size.height))).dy + 12;
    if (bottom <= 0) return 0; // le texte commence déjà plus bas

    // On descend ligne par ligne à partir du bas de l'encadré
    int cut = document.length;
    double y = bottom;
    while (y < editor.size.height) {
      final TextPosition position =
          editor.getPositionForOffset(editor.localToGlobal(Offset(0, y)));
      final Rect caret = editor.getLocalRectForCaret(position);
      if (caret.top + 3 >= bottom) {
        cut = position.offset;
        break;
      }
      y = (caret.bottom > y ? caret.bottom : y) + 3;
    }
    if (cut >= document.length) return document.length;

    // Un élément de liste n'est jamais coupé en deux ; une liste numérotée
    // reste entière (sinon elle recommencerait à 1)
    Line line = document.queryChild(cut).node! as Line;
    final bool startsLine = cut == line.documentOffset;
    if (_listOf(line) != null && !startsLine) cut = line.documentOffset + line.length;
    if (_listOf(line) == 'ordered') {
      final bool startsList = startsLine &&
          (cut == 0 || _listOf(document.queryChild(cut - 1).node! as Line) != 'ordered');
      if (!startsList) {
        while (line.nextLine != null && _listOf(line.nextLine!) == 'ordered') {
          line = line.nextLine!;
        }
        cut = line.documentOffset + line.length;
      }
    }
    return cut;
  }

  /// Le genre de liste de [line] : « ordered » (numérotée), « bullet »…
  /// null = pas une liste.
  String? _listOf(Line line) => line.style.attributes[Attribute.list.key]?.value as String?;

  /// Le début de [text], jusqu'à [cut]. Coupé au milieu d'un paragraphe, il
  /// lui faut une fin de ligne, avec la même mise en forme (alignement…).
  Delta _start(Delta text, int cut) {
    final Delta start = text.slice(0, cut);
    final Object? last = start.last.data;
    if (last is! String || !last.endsWith('\n')) {
      final Line line = Document.fromDelta(text).queryChild(cut).node! as Line;
      start.insert('\n', line.toDelta().last.attributes);
    }
    return start;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final Delta? text = widget.text;

        // Page étroite : tout l'un sous l'autre
        if (width < TextAroundBox.minWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              widget.box,
              const SizedBox(height: 20),
              widget.header,
              if (text != null) ReadOnlyText(key: ObjectKey(text), text: text),
            ],
          );
        }

        if (width != _width) {
          _width = width;
          _isSplit = false;
        }
        if (text != null && !_isSplit) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _split(text, width));
        }
        // Pas encore coupé : le texte entier est à gauche, pour le mesurer
        final Delta? beside = _isSplit ? _beside : text;
        final Delta? below = _isSplit ? _below : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      widget.header,
                      if (text != null && beside != null)
                        ReadOnlyText(
                          key: ObjectKey(beside),
                          text: beside,
                          editorKey: _isSplit ? null : _editorKey,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: TextAroundBox.gap),
                SizedBox(key: _boxKey, width: TextAroundBox.boxWidth, child: widget.box),
              ],
            ),
            if (text != null && below != null)
              ReadOnlyText(key: ObjectKey(below), text: below),
          ],
        );
      },
    );
  }
}


//////////////////////////////////////////////////////
//               TEXTE À LIRE SEULEMENT             //
//////////////////////////////////////////////////////

/// Un texte Quill qu'on peut lire et copier, avec ses liens et ses images.
/// Il prend toute sa hauteur : c'est la page qui défile.
/// (Un autre [text] demande une autre `key`.)
class ReadOnlyText extends StatefulWidget {
  final Delta text;

  /// Pour mesurer le texte affiché (voir TextAroundBox).
  final GlobalKey<EditorState>? editorKey;

  const ReadOnlyText({super.key, required this.text, this.editorKey});

  @override
  State<ReadOnlyText> createState() => _ReadOnlyTextState();
}

class _ReadOnlyTextState extends State<ReadOnlyText> {
  late final QuillController _controller = QuillController(
    document: Document.fromDelta(widget.text),
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: true,
    config: appQuillControllerConfig, // copier sous Windows
  );
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusOnPointerDown(
      focusNode: _focus,
      child: QuillEditor.basic(
        controller: _controller,
        focusNode: _focus,
        config: QuillEditorConfig(
          editorKey: widget.editorKey,
          scrollable: false,
          customStyleBuilder: textTextureStyle, // doré, marbres
          onLaunchUrl: (url) => openLink(context, url),
          embedBuilders: const [NoteImageEmbedBuilder()],
        ),
      ),
    );
  }
}
