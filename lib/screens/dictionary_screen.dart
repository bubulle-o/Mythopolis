import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_menu.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/word_edit_dialog.dart';
import 'package:mythopolis/screens/widgets/word_heading.dart';
import 'package:mythopolis/services/dictionary_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// L'intérieur d'un dictionnaire, présenté comme un vrai dictionnaire :
/// - même fond que la lecture des notes (parchemin sombre répété) ;
/// - les mots de A à Z, groupés par lettre, chaque groupe ouvert par une
///   grande lettrine dorée (A, B, C…) ;
/// - chaque entrée : « **elfe** [ɛlf] *nom m.* » (voir WordHeading), puis
///   la définition dessous (ses liens et mots✦ sont cliquables).
///
/// En haut à droite, deux boutons : rechercher un mot, ajouter une entrée.
/// Clic droit (ou appui long) sur une entrée : Modifier / Supprimer.
class DictionaryScreen extends StatefulWidget {
  final Dictionary dictionary;

  const DictionaryScreen({super.key, required this.dictionary});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  /// Les mots du dictionnaire, de A à Z (null : pas encore lus).
  List<DictionaryWord>? _words;

  /// La définition de chaque mot, prête à afficher en lecture seule :
  /// ID du mot → son contrôleur Quill. Refaits à chaque relecture.
  final Map<String, QuillController> _definitions = {};

  /// Recherche : barre ouverte ou non, et son texte.
  bool _searchOpen = false;
  String _query = '';

  /// Le fond et le texte sont toujours en thème sombre, comme les notes
  /// (voir NoteReadScreen).
  static const AppTheme _readTheme = AppTheme.dark;


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  @override
  void initState() {
    super.initState();
    _loadWords();
  }

  /// (Re)lit les mots en base et prépare leurs définitions.
  Future<void> _loadWords() async {
    final List<DictionaryWord> words = await DictionaryService().getWords(widget.dictionary.id);
    if (!mounted) return;
    setState(() {
      _disposeDefinitions();
      for (final DictionaryWord word in words) {
        _definitions[word.id] = QuillController(
          document: word.definition.isNotEmpty
              ? Document.fromJson(jsonDecode(word.definition))
              : Document(),
          selection: const TextSelection.collapsed(offset: 0),
          readOnly: true,
        );
      }
      _words = words;
    });
  }

  /// Libère les contrôleurs des définitions.
  void _disposeDefinitions() {
    for (final QuillController controller in _definitions.values) {
      controller.dispose();
    }
    _definitions.clear();
  }

  @override
  void dispose() {
    _disposeDefinitions();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    // Couleurs Material du thème sombre pour tout l'écran (comme les notes)
    return Theme(
      data: kDarkThemeData,
      child: Scaffold(
        appBar: AppBar(
          leading: const QuietBackButton(), // retour sans infobulle
          // Recherche ouverte : la barre de recherche prend la place du nom
          title: _searchOpen ? _buildSearchField() : OrnateTitle(widget.dictionary.name),
          flexibleSpace: const BandBackground(), // haut de l'image des bandes
          actions: [
            // Rechercher un mot (re-clic : ferme et efface la recherche)
            IconButton(
              icon: Icon(_searchOpen ? Icons.close : Icons.search),
              tooltip: _searchOpen ? 'Fermer la recherche' : 'Rechercher un mot',
              onPressed: _toggleSearch,
            ),
            // Ajouter une entrée
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Ajouter une entrée',
              onPressed: _addWord,
            ),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  /// La barre de recherche (dans la barre du haut).
  Widget _buildSearchField() {
    return TextField(
      autofocus: true,
      decoration: const InputDecoration(hintText: 'Rechercher un mot', border: InputBorder.none),
      onChanged: (text) => setState(() => _query = text),
    );
  }

  /// Loupe : ouvre la recherche, ou la ferme et l'efface.
  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _query = '';
    });
  }

  /// Le contenu : rond de chargement, puis les entrées sur le fond.
  Widget _buildBody() {
    final List<DictionaryWord>? words = _words;
    if (words == null) return const Center(child: CircularProgressIndicator());

    // Mots qui correspondent à la recherche (tous si pas de recherche)
    final List<DictionaryWord> shown =
        words.where((w) => matchesSearch(w.name, _query)).toList();

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: Container(
          // Le fond couvre au moins tout l'écran, même avec peu de mots
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          // Même fond que les notes : image à la largeur de la fenêtre,
          // répétée vers le bas
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(themedAsset('scroll_background.jpg', _readTheme)),
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              repeat: ImageRepeat.repeatY,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 24),
          // Texte clair (Quill lit sa couleur dans DefaultTextStyle)
          child: DefaultTextStyle(
            style: kDarkThemeData.textTheme.bodyMedium!,
            child: shown.isEmpty ? _buildEmptyMessage(words.isEmpty) : _buildEntries(shown),
          ),
        ),
      ),
    );
  }

  /// Message quand il n'y a rien à montrer.
  Widget _buildEmptyMessage(bool noWordAtAll) {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Center(
        child: Text(
          noWordAtAll
              ? 'Ce dictionnaire est vide.\nAjoute une entrée avec le bouton + en haut à droite.'
              : 'Aucun mot ne correspond à la recherche.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //              ENTRÉES PAR LETTRE                  //
  //////////////////////////////////////////////////////

  /// Les entrées, groupées par lettre : une lettrine, puis ses mots.
  /// (Les mots sont déjà de A à Z : un nouveau groupe commence dès que la
  /// lettre change.)
  Widget _buildEntries(List<DictionaryWord> words) {
    final List<Widget> children = [];
    String? currentLetter;
    for (final DictionaryWord word in words) {
      final String letter = _letterOf(word.name);
      if (letter != currentLetter) {
        currentLetter = letter;
        children.add(_buildLetter(letter));
      }
      children.add(_buildEntry(word));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  /// La lettre sous laquelle ranger un mot : sa 1re lettre, en majuscule,
  /// sans accent (« écureuil » → E). Pas une lettre (chiffre, symbole) :
  /// « # ».
  String _letterOf(String name) {
    if (name.isEmpty) return '#';
    final String first = name.substring(0, 1);
    // compareText ignore accents et majuscules : on cherche la lettre A-Z
    // « égale » à la 1re lettre du mot
    for (int code = 'A'.codeUnitAt(0); code <= 'Z'.codeUnitAt(0); code++) {
      final String letter = String.fromCharCode(code);
      if (compareText(first, letter) == 0) return letter;
    }
    return '#';
  }

  /// La lettrine d'un groupe : grande lettre dorée, police des titres,
  /// soulignée d'un trait doré.
  Widget _buildLetter(String letter) {
    final Color gold = AppColors.accent(_readTheme);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            letter,
            style: TextStyle(color: gold, fontSize: 44, fontFamily: MenuLook.titleFont),
          ),
          Container(height: 2, color: gold.withValues(alpha: 0.6)),
        ],
      ),
    );
  }

  /// Une entrée : l'en-tête (mot, prononciation, type), puis la
  /// définition, un peu en retrait. Clic droit / appui long : menu.
  Widget _buildEntry(DictionaryWord word) {
    final QuillController? definition = _definitions[word.id];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) => _showWordMenu(word, details.globalPosition),
      onLongPressStart: (details) => _showWordMenu(word, details.globalPosition),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WordHeading(word: word, nameSize: 20),
            if (definition != null)
              Padding(
                padding: const EdgeInsets.only(left: 24, top: 4),
                child: QuillEditor.basic(
                  controller: definition,
                  config: QuillEditorConfig(
                    scrollable: false, // c'est la page qui défile
                    showCursor: false,
                    // Couleurs texturées (doré, marbres) du texte
                    customStyleBuilder: textTextureStyle,
                    // Liens : autre mot (sa définition), note, web…
                    onLaunchUrl: (url) => openLink(context, url),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }


  //////////////////////////////////////////////////////
  //          AJOUTER / MODIFIER / SUPPRIMER          //
  //////////////////////////////////////////////////////

  /// Bouton + : fenêtre d'une nouvelle entrée, puis relecture des mots.
  Future<void> _addWord() async {
    await WordEditDialog.show(
      context,
      title: 'Nouvelle entrée',
      onSubmit: (draft) => DictionaryService().createWord(widget.dictionary.id, draft),
    );
    await _loadWords();
  }

  /// Menu du clic droit sur une entrée, à l'endroit du clic.
  void _showWordMenu(DictionaryWord word, Offset position) {
    showObjectMenu(
      context,
      // Pas d'icône à éclairer : un « rectangle » réduit au point cliqué
      iconRect: Rect.fromLTWH(position.dx, position.dy, 0, 0),
      actions: [
        (icon: Icons.edit, label: 'Modifier', onTap: () => _editWord(word)),
        (icon: Icons.delete, label: 'Supprimer', onTap: () => _deleteWord(word)),
      ],
    );
  }

  /// « Modifier » : la même fenêtre, préremplie, puis relecture des mots.
  Future<void> _editWord(DictionaryWord word) async {
    await WordEditDialog.show(
      context,
      title: "Modifier l'entrée",
      initial: word,
      onSubmit: (draft) => DictionaryService().updateWord(word, draft),
    );
    await _loadWords();
  }

  /// « Supprimer » : confirmation, suppression, relecture des mots.
  Future<void> _deleteWord(DictionaryWord word) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text('Supprimer « ${word.name} » ?'),
        content: const Text('Là où ce mot est cité, il redeviendra du texte simple. '
            'Cette action est irréversible.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await DictionaryService().deleteWord(word.id);
    await _loadWords();
  }
}
