import 'package:material_ui/material_ui.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/screens/note_edit_screen.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/note_image_embed.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'dart:convert';
import 'dart:io';

import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                   WIDGET PRINCIPAL               //
//////////////////////////////////////////////////////

class NoteReadScreen extends StatefulWidget {
  final Note note;

  const NoteReadScreen({super.key, required this.note});

  @override
  State<NoteReadScreen> createState() => _NoteReadScreenState();
}

class _NoteReadScreenState extends State<NoteReadScreen> {

  // La note COMPLÈTE (avec son texte), relue en base à l'ouverture :
  // widget.note vient souvent d'une liste (grille, recherche), chargée
  // SANS le texte (voir NoteService._listColumns). Null : pas encore lue.
  Note? _note;
  // Contrôleur Quill en lecture seule (null : texte pas encore lu)
  QuillController? _quillController;
  // Focus de l'éditeur : donné au clic sur le texte, pour que Ctrl+C /
  // Ctrl+A marchent en lecture (voir FocusOnPointerDown)
  final FocusNode _editorFocusNode = FocusNode();
  // true : la note n'a pas pu être lue (supprimée entre-temps…)
  bool _loadFailed = false;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // Ouverture = « dernière modification » (tri des dossiers)
    LastModified.touch('notes', widget.note.id);
    _loadNote();
  }

  /// Lit la note complète (texte compris) en base, puis prépare
  /// l'affichage. En attendant : un rond de chargement (voir build).
  Future<void> _loadNote() async {
    try {
      final Note note = await NoteService().loadNote(widget.note.id);

      // Contenu existant, ou document vide
      final String? content = note.content;
      final Document doc = (content != null && content.isNotEmpty)
          ? Document.fromJson(jsonDecode(content))
          : Document();

      if (!mounted) return;
      setState(() {
        _note = note;
        _quillController = QuillController(
          document: doc,
          selection: const TextSelection.collapsed(offset: 0),
          readOnly: true, // lecture seule — l'utilisateur ne peut pas modifier
        );
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void dispose() {
    _quillController?.dispose();
    _editorFocusNode.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  /// Une note (fond + texte) est TOUJOURS en thème sombre, quel que soit
  /// le thème choisi dans les paramètres : fond foncé, texte clair.
  /// (Les images de la bande du haut, elles, suivent encore le thème
  /// choisi : BandBackground lit les paramètres.)
  static const AppTheme _readTheme = AppTheme.dark;

  @override
  Widget build(BuildContext context) {
    // Tout l'écran prend les couleurs Material du thème sombre (texte,
    // icônes, barre du haut). Placé AU-DESSUS du Scaffold : sa surface
    // (Material) reprend alors la couleur de texte du thème sombre.
    // Passer en édition (inactif tant que la note n'est pas lue)
    // Note du tutoriel : lecture seule, sans crayon
    final bool isLocked = isTutorialId(widget.note.id);
    final VoidCallback? edit =
        _note == null || isLocked ? null : () => _goToEditScreen(context);
    return AppShortcuts(
      onToggleEdit: edit,
      child: Theme(
        data: kDarkThemeData,
        child: Scaffold(
          appBar: AppBar(
            leading: const QuietBackButton(), // retour sans infobulle
            title: OrnateTitle(widget.note.name), // nom orné (point + trait)
            flexibleSpace: const BandBackground(), // haut de l'image des bandes
            actions: [
              if (!isLocked)
                IconButton(
                  icon: const Icon(Icons.edit),
                  tooltip: 'Modifier (Ctrl+E)',
                  onPressed: edit,
                ),
            ],
          ),
          body: _buildBody(),
        ),
      ),
    );
  }

  /// Le contenu de l'écran selon l'état de la lecture en base :
  /// - échec → message ;
  /// - pas encore lue → rond de chargement au centre ;
  /// - lue → bannière, texte et fond.
  Widget _buildBody() {
    final Note? note = _note;
    final QuillController? controller = _quillController;
    if (_loadFailed) return const Center(child: Text("Cette note n'existe plus."));
    if (note == null || controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _buildScrollingContent(note, controller);
  }

  /// Bannière, texte et fond défilent ENSEMBLE : c'est le
  /// SingleChildScrollView qui défile, l'éditeur Quill ne défile plus
  /// lui-même (scrollable: false). La bannière disparaît en descendant.
  ///
  /// Le fond est une image à la largeur de la fenêtre, répétée
  /// verticalement bout à bout (ImageRepeat.repeatY) : plus le texte est
  /// long, plus il y a de copies, comme une image infinie. Il commence sous
  /// la bannière. C'est toujours l'image du thème sombre (voir _readTheme).
  Widget _buildScrollingContent(Note note, QuillController controller) {
    const AppTheme theme = _readTheme;
    final bool hasBanner = note.bannerPath != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Hauteur de la bannière : toute la largeur, proportions 8:1
        final double bannerHeight = constraints.maxWidth / kNoteBannerRatio;

        return SingleChildScrollView(
          child: Column(
            children: [
              // Bannière (défile avec le texte), déjà recadrée en 8:1
              if (hasBanner)
                SizedBox(
                  width: double.infinity,
                  height: bannerHeight,
                  child: Image.file(
                    File(note.bannerPath!),
                    fit: BoxFit.cover,
                    // Bannière introuvable : image « introuvable »
                    errorBuilder: imageNotFoundBuilder,
                  ),
                ),
              _buildTextOnBackground(
                // Le fond couvre au moins le reste de l'écran, même
                // quand la note est courte
                minHeight: constraints.maxHeight - (hasBanner ? bannerHeight : 0),
                theme: theme,
                controller: controller,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Le texte de la note sur le fond "parchemin" répété.
  Widget _buildTextOnBackground({
    required double minHeight,
    required AppTheme theme,
    required QuillController controller,
  }) {
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        image: DecorationImage(
          // Image du thème actif (1920 px de large, déjà à la bonne taille)
          image: AssetImage(themedAsset('scroll_background.jpg', theme)),
          fit: BoxFit.fitWidth,           // largeur de la fenêtre
          alignment: Alignment.topCenter, // 1re copie en haut
          repeat: ImageRepeat.repeatY,    // copies vers le bas
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 24),
      // Couleurs du thème sombre pour le texte (clair sur le fond foncé),
      // même si l'appli est en thème clair. Theme ne suffit pas : Quill
      // prend la couleur du texte dans DefaultTextStyle. On la force donc
      // aussi (comme pour la page des fiches, voir page_canvas.dart).
      child: Theme(
        data: kDarkThemeData,
        child: DefaultTextStyle(
          style: kDarkThemeData.textTheme.bodyMedium!,
          // Clic sur le texte = focus → copier (Ctrl+C) possible
          child: FocusOnPointerDown(
            focusNode: _editorFocusNode,
            child: QuillEditor.basic(
              controller: controller,
              focusNode: _editorFocusNode,
              config: QuillEditorConfig(
                scrollable: false, // c'est le SingleChildScrollView qui défile
                // Couleurs texturées (doré, marbres) du texte
                customStyleBuilder: textTextureStyle,
                onLaunchUrl: _handleLinkTap,
                // Nos images (lecture : affichage seul, à la taille choisie)
                embedBuilders: const [NoteImageEmbedBuilder()],
              ),
            ),
          ),
        ),
      ),
    );
  }




  //////////////////////////////////////////////////////
  //                   NAVIGATION                     //
  //////////////////////////////////////////////////////

  /// Navigation vers l'écran d'édition, avec la note COMPLÈTE (texte
  /// compris) lue à l'ouverture. Le bouton n'est actif qu'une fois la
  /// note lue, donc [_note] n'est jamais null ici.
  Future<void> _goToEditScreen(BuildContext context) async{
    final Note? note = _note;
    if (note == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => NoteEditScreen(note: note),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                     LIENS                        //
  //////////////////////////////////////////////////////

  /// Lien cliqué : interne (dossier, note, fiche, carte) ou web
  /// (navigateur, après confirmation). Fonction commune avec les zones de
  /// texte des fiches et les bulles des pins (voir internal_links.dart).
  Future<void> _handleLinkTap(String url) => openLink(context, url);
}