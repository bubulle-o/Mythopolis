import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/quill_clipboard.dart';
import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/providers/note_provider.dart';
import 'package:mythopolis/screens/note_read_screen.dart';
import 'package:mythopolis/screens/widgets/background_crop_dialog.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/screens/widgets/note_image_embed.dart';
import 'package:mythopolis/screens/widgets/quill_toolbar_editor.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:provider/provider.dart';
import 'dart:async'; // Timer, StreamSubscription (sauvegarde automatique)
import 'dart:ui' show AppExitResponse; // réponse à la fermeture de l'appli
import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:math' as math;


//////////////////////////////////////////////////////
//                   WIDGET PRINCIPAL               //
//////////////////////////////////////////////////////

class NoteEditScreen extends StatefulWidget {
  final Note note;

  const NoteEditScreen({super.key, required this.note});

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends State<NoteEditScreen> {

  // Contrôleur Quill — gère le contenu ET l'historique Ctrl+Z nativement
  late QuillController _quillController;
  // Défilement de la page (bannière + texte), partagé avec l'éditeur
  final ScrollController _scrollController = ScrollController();
  // Focus de l'éditeur, partagé avec l'affichage des images (un clic sur
  // une image redonne le focus à l'éditeur, pour Suppr / Retour arrière)
  final FocusNode _editorFocusNode = FocusNode();
  late Note _currentNote;

  // ── Sauvegarde automatique ──
  // Écoute des modifications du texte (frappe, mise en forme, images…)
  late final StreamSubscription<DocChange> _changesSubscription;
  // Minuteur relancé à chaque modification : la sauvegarde part quand on
  // a arrêté de modifier pendant [_autosaveDelay].
  Timer? _autosaveTimer;
  static const Duration _autosaveDelay = Duration(seconds: 1);
  // true : il y a des modifications pas encore enregistrées
  bool _hasUnsavedChanges = false;

  // Fermeture de la FENÊTRE de l'appli (croix en haut à droite) pendant
  // l'écriture : PopScope n'est pas prévenu (ce n'est pas un « retour »).
  // Cet écouteur l'est : il enregistre la note, PUIS laisse l'appli se
  // fermer (sans rien demander). Sinon la dernière seconde de frappe
  // (avant la sauvegarde automatique) serait perdue.
  late final AppLifecycleListener _exitListener;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    // Ouverture = « dernière modification » (tri des dossiers)
    LastModified.touch('notes', widget.note.id);

    _currentNote = widget.note;

    // Charger le contenu existant ou créer un document vide
    final content = widget.note.content;
    final doc = (content != null && content.isNotEmpty)
        ? Document.fromJson(jsonDecode(content))
        : Document();

    _quillController = QuillController(
      document: doc,
      selection: const TextSelection.collapsed(offset: 0),
      // Copier-coller qui marche sous Windows (voir quill_clipboard.dart)
      config: appQuillControllerConfig,
    );

    // Chaque modification du texte relance le minuteur de sauvegarde
    _changesSubscription = _quillController.document.changes.listen((_) {
      _hasUnsavedChanges = true;
      _autosaveTimer?.cancel();
      _autosaveTimer = Timer(_autosaveDelay, _saveNote);
    });

    // Fermeture de l'appli : enregistrer d'abord (voir _exitListener)
    _exitListener = AppLifecycleListener(
      onExitRequested: () async {
        await _saveNote();
        return AppExitResponse.exit; // puis l'appli se ferme
      },
    );
  }

  @override
  void dispose() {
    // On arrête d'écouter et le minuteur (la dernière sauvegarde a été
    // faite en quittant, voir PopScope)
    _exitListener.dispose();
    _autosaveTimer?.cancel();
    _changesSubscription.cancel();
    // OBLIGATOIRE : libérer la mémoire du contrôleur quand l'écran est détruit
    _quillController.dispose();
    _scrollController.dispose();
    _editorFocusNode.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      // Intercepte le retour : on enregistre d'abord les dernières
      // modifications, PUIS on ferme l'éditeur (retour à l'écran d'où la
      // note a été ouverte : l'écran de lecture a été remplacé par
      // l'éditeur, il n'est pas en dessous).
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _saveNote();
        if (context.mounted) Navigator.pop(context);
      },
      // Une note est TOUJOURS en thème sombre (fond foncé, texte clair),
      // quel que soit le thème choisi dans les paramètres, comme en
      // lecture (voir note_read_screen.dart). Placé AU-DESSUS du
      // Scaffold : sa surface reprend alors les couleurs du thème sombre,
      // y compris la couleur du texte utilisée par Quill.
      // (Les images de la bande et de la barre d'outils, elles, suivent
      // encore le thème choisi : elles lisent les paramètres.)
      child: Theme(
        data: kDarkThemeData,
        child: Scaffold(
          // Pas d'AppBar : bande violette dessinée (comme l'éditeur de
          // template), puis la barre d'outils, puis la note
          body: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildEditor()),
            ],
          ),
        ),
      ),
    );
  }

  /// Hauteur, dans l'image de la barre d'outils (300 px de haut), du
  /// trait jaune qui entoure sa partie sombre (y = 33 → 38) : la bande
  /// violette descend jusque-là, derrière la barre.
  static const double _toolbarGoldLineY = 36;

  /// En-tête : la bande violette, puis la barre d'outils.
  /// La bande est à la même échelle que celle de l'éditeur de template
  /// (180 px pour une largeur de 3840), et se prolonge derrière le haut
  /// (transparent) de la barre d'outils, jusqu'à son trait jaune.
  /// Dans la bande :
  /// - à gauche, en jaune : flèche retour (enregistre puis ferme, voir
  ///   PopScope) ;
  /// - au centre : le nom de la note ;
  /// - à droite, en jaune : mode lecture.
  Widget _buildHeader() {
    final AppTheme theme = context.watch<SettingsProvider>().appTheme;
    final Color accent = AppColors.accent(theme);

    return LayoutBuilder(
      builder: (context, constraints) {
        // La barre d'outils fait toute la largeur : 3840 px d'image → écran
        final double s = constraints.maxWidth / 3840;
        final double bandHeight = 180 * s;
        final double iconSize = bandHeight * 0.4;

        return Stack(
          children: [
            // Le fond de la bande (haut de l'image des bandes), jusqu'au
            // trait jaune de la barre
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: bandHeight + _toolbarGoldLineY * s,
              child: const BandBackground(),
            ),
            Column(
              children: [
                // ── La bande : retour, titre, boutons ──
                SizedBox(
                  height: bandHeight,
                  child: Stack(
                    children: [
                      // Titre, centré sur toute la largeur de la bande
                      Center(
                        child: Padding(
                          // Ne passe pas sous les boutons des côtés
                          padding: EdgeInsets.symmetric(horizontal: bandHeight * 2),
                          // Nom orné (point + trait de chaque côté)
                          child: OrnateTitle(
                            _currentNote.name,
                            // Police des grands titres ; 35 % de la bande
                            // (et non 30 %) : les lettres gothiques
                            // paraissent plus petites
                            style: TextStyle(
                              color: AppColors.bandText(theme),
                              fontSize: bandHeight * 0.35,
                              fontFamily: kTitleFont,
                            ),
                          ),
                        ),
                      ),
                      // Retour, à gauche
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          icon: const Icon(Icons.arrow_back),
                          color: accent,
                          iconSize: iconSize,
                          // (pas d'infobulle « Retour »)
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      ),
                      // Mode lecture, à droite (plus de bouton
                      // « Enregistrer » : la note s'enregistre toute seule)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_red_eye_rounded),
                              color: accent,
                              iconSize: iconSize,
                              tooltip: 'Mode lecture',
                              onPressed: () => _goToReadScreen(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // ── La barre d'outils — ne connaît que le controller. Hors
                // de la zone qui défile : toujours visible. Bouton
                // « bannière » en dernier. ──
                QuillToolbar(
                  controller: _quillController,
                  kind: TextToolbarKind.note,
                  onBannerMenu: _showBannerMenu,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// Menu du bouton « bannière » de la barre d'outils, ouvert juste sous
  /// le bouton ([buttonContext] = le bouton cliqué).
  Future<void> _showBannerMenu(BuildContext buttonContext) async {
    final RenderBox button = buttonContext.findRenderObject() as RenderBox;
    final RenderBox screen = Overlay.of(context).context.findRenderObject() as RenderBox;
    // Rectangle du bouton dans l'écran
    final Rect buttonRect = Rect.fromPoints(
      button.localToGlobal(Offset.zero, ancestor: screen),
      button.localToGlobal(button.size.bottomRight(Offset.zero), ancestor: screen),
    );

    // Petit menu dans le cadre des menus (bord doré, fond sombre)
    final String? choice = await showFramedMenu<String>(
      context,
      anchor: buttonRect,
      items: const [
        (value: 'add', icon: Icons.add_photo_alternate_outlined, label: 'Ajouter un bandeau'),
        (value: 'remove', icon: Icons.delete_outline, label: 'Supprimer'),
        (value: 'crop', icon: Icons.crop, label: 'Recadrer'),
      ],
    );
    if (!mounted) return;
    if (choice == 'add') _pickBanner();
    if (choice == 'remove') _removeBanner();
    if (choice == 'crop') _recropBanner();
  }


  //////////////////////////////////////////////////////
  //                    ÉDITEUR                       //
  //////////////////////////////////////////////////////

  /// La zone qui défile (sous la barre d'outils) : la bannière de la note
  /// (si elle existe) et le texte. La bannière défile avec le texte : elle
  /// disparaît quand on descend.
  Widget _buildEditor() {
    const double verticalPadding = 24;

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bool hasBanner = _currentNote.bannerPath != null;
              // Hauteur de la bannière : toute la largeur, proportions 8:1
              final double bannerHeight = constraints.maxWidth / kNoteBannerRatio;
              // Hauteur minimale de l'éditeur : le reste de l'écran sous
              // la bannière, pour qu'un clic n'importe où sous le texte
              // place bien le curseur.
              final double editorMinHeight = math.max(
                0,
                constraints.maxHeight
                    - (hasBanner ? bannerHeight : 0)
                    - 2 * verticalPadding,
              );

              return SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  children: [
                    // Bannière de la note : déjà recadrée en 8:1, elle
                    // est juste réduite / agrandie à la largeur.
                    // (Chaque nouveau recadrage = nouveau nom de fichier,
                    // donc pas d'ancienne image restée en cache.)
                    if (hasBanner)
                      SizedBox(
                        width: double.infinity,
                        height: bannerHeight,
                        child: Image.file(
                          File(_currentNote.bannerPath!),
                          fit: BoxFit.cover,
                          // Bannière introuvable : image « introuvable »
                          errorBuilder: imageNotFoundBuilder,
                        ),
                      ),

                    // Zone d'édition avec marges latérales
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 64,             // marge gauche/droite
                        vertical: verticalPadding,  // marge haut/bas
                      ),
                      child: QuillEditor.basic(
                        controller: _quillController,
                        // MÊME contrôleur que le SingleChildScrollView :
                        // l'éditeur ne défile plus lui-même (scrollable:
                        // false), mais s'en sert pour faire défiler la page
                        // et garder le curseur visible pendant la frappe.
                        scrollController: _scrollController,
                        focusNode: _editorFocusNode,
                        config: QuillEditorConfig(
                          scrollable: false,
                          minHeight: editorMinHeight,
                          // Couleurs texturées (doré, marbres) du texte
                          customStyleBuilder: textTextureStyle,
                          // Nos images : clic = sélection + poignées
                          embedBuilders: [
                            NoteImageEmbedBuilder(focusNode: _editorFocusNode),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }


  ///////////////////////////////////////////////////
  //                 Bannière                      //
  ///////////////////////////////////////////////////

  /// « Ajouter un bandeau » : choix de l'image, recadrage aux proportions
  /// de la bannière (8:1), puis enregistrement (origine + version recadrée).
  Future<void> _pickBanner() async {
    // Provider lu AVANT les attentes (l'écran peut être fermé pendant)
    final noteProvider = context.read<NoteProvider>();
    final XFile? image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null || !mounted) return;

    final CropArea? crop = await _showBannerCrop(image.path);
    if (crop == null) return;
    await _applyBannerChange(() => noteProvider.setBanner(_currentNote.id, image.path, crop));
  }

  /// « Recadrer » : rouvre l'outil sur l'image d'ORIGINE de la bannière.
  Future<void> _recropBanner() async {
    final noteProvider = context.read<NoteProvider>();
    final String? source = NoteService.bannerSourceOf(_currentNote);
    if (source == null) return; // pas de bannière

    final CropArea? crop = await _showBannerCrop(source);
    if (crop == null) return;
    await _applyBannerChange(() => noteProvider.recropBanner(_currentNote.id, crop));
  }

  /// « Supprimer » : retire la bannière.
  Future<void> _removeBanner() async {
    final noteProvider = context.read<NoteProvider>();
    await _applyBannerChange(() => noteProvider.removeBanner(_currentNote.id));
  }

  /// Outil de recadrage (le même que pour les fonds), cadre en 8:1.
  /// Retourne null si annulé.
  Future<CropArea?> _showBannerCrop(String imagePath) {
    return BackgroundCropDialog.show(
      context,
      imagePath: imagePath,
      targetWidth: kNoteBannerFileWidth,
      targetHeight: kNoteBannerFileHeight,
      title: 'Recadrer la bannière',
    );
  }

  /// Lance [change] (modification de la bannière), puis recharge la note
  /// pour l'afficher. En cas d'erreur, un message s'affiche en bas.
  Future<void> _applyBannerChange(Future<void> Function() change) async {
    try {
      await change();
      final Note freshNote = await NoteService().loadNote(_currentNote.id);
      if (!mounted) return;
      setState(() => _currentNote = freshNote);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  //////////////////////////////////////////////////////
  //                  SAUVEGARDE                      //
  //////////////////////////////////////////////////////

  /// SAUVEGARDE AUTOMATIQUE : enregistre le texte (Delta JSON) en base,
  /// sans message. Appelée :
  /// - 1 seconde après la dernière modification (minuteur, voir initState) ;
  /// - en quittant l'éditeur (PopScope) et en passant en lecture.
  /// Ne fait rien s'il n'y a rien de nouveau à enregistrer.
  /// En cas d'erreur, un message s'affiche en bas et les modifications
  /// restent « à enregistrer » (nouvel essai à la prochaine occasion).
  Future<void> _saveNote() async {
    _autosaveTimer?.cancel(); // inutile d'attendre le minuteur : on y va
    if (!_hasUnsavedChanges) return;
    _hasUnsavedChanges = false;
    // Texte pris MAINTENANT (une frappe pendant l'écriture relancera le
    // minuteur et sera enregistrée à la sauvegarde suivante)
    final String content = jsonEncode(_quillController.document.toDelta().toJson());
    try {
      await NoteService().saveContent(_currentNote.id, content);
    } catch (e) {
      _hasUnsavedChanges = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("La note n'a pas pu être enregistrée : $e")),
      );
    }
  }


  //////////////////////////////////////////////////////
  //                   NAVIGATION                     //
  //////////////////////////////////////////////////////

  /// Navigation vers l'écran de lecture
  Future<void> _goToReadScreen(BuildContext context) async {
    await _saveNote();
    Note freshNote = await NoteService().loadNote(_currentNote.id);
    if (!context.mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => NoteReadScreen(note: freshNote),
      ),
    );
  }
}