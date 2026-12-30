import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';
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
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// L'intérieur d'un dictionnaire, présenté comme un vrai dictionnaire :
/// - même fond que la lecture des notes (parchemin sombre répété) ;
/// - les mots de A à Z, groupés par lettre, chaque groupe ouvert par une
///   grande lettrine dorée (A, B, C…) ;
/// - chaque entrée : « **elfe** [ɛlf] *nom m.* » (voir WordHeading), puis
///   la définition dessous (ses liens et mots✦ sont cliquables) ;
/// - un mot à plusieurs définitions n'est écrit qu'une fois, avec ses
///   définitions numérotées dessous (1., 2.…).
///
/// En haut à droite, deux boutons : rechercher un mot, ajouter une entrée.
/// Clic droit (ou appui long) sur une entrée : Modifier / Ajouter une
/// définition / Supprimer.
class DictionaryScreen extends StatefulWidget {
  final Dictionary dictionary;

  const DictionaryScreen({super.key, required this.dictionary});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  /// Dictionnaire du tutoriel : lecture seule (ni « + », ni clic droit).
  bool get _isLocked => isTutorialId(widget.dictionary.id);

  /// Les mots du dictionnaire, de A à Z (null : pas encore lus).
  List<DictionaryWord>? _words;

  /// La définition de chaque mot, prête à afficher en lecture seule :
  /// ID du mot → son contrôleur Quill. Refaits à chaque relecture.
  final Map<String, QuillController> _definitions = {};

  /// Recherche : barre ouverte ou non, et son texte.
  bool _searchOpen = false;
  String _query = '';
  final FocusNode _searchFocus = FocusNode();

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
    _searchFocus.dispose();
    super.dispose();
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    return AppShortcuts(
      // Ctrl+F : ouvre la recherche ; déjà ouverte, remet le curseur dedans
      onSearch: _searchOpen ? _searchFocus.requestFocus : _toggleSearch,
      onAdd: _isLocked ? null : _addWord,
      onEscape: _searchOpen ? _toggleSearch : null,
      // Couleurs Material du thème sombre pour tout l'écran (comme les notes)
      child: Theme(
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
                tooltip:
                    _searchOpen ? 'Fermer la recherche (Échap)' : 'Rechercher un mot (Ctrl+F)',
                onPressed: _toggleSearch,
              ),
              // Ajouter une entrée
              if (!_isLocked)
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'Ajouter une entrée (Ctrl+N)',
                  onPressed: _addWord,
                ),
            ],
          ),
          body: _buildBody(),
        ),
      ),
    );
  }

  /// La barre de recherche (dans la barre du haut).
  Widget _buildSearchField() {
    return TextField(
      focusNode: _searchFocus,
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
    for (int i = 0; i < words.length; i++) {
      final DictionaryWord word = words[i];
      final String letter = _letterOf(word.name);
      if (letter != currentLetter) {
        currentLetter = letter;
        children.add(_buildLetter(letter));
      }
      if (word.definitionNumber == null) {
        // Une seule définition : l'en-tête, et elle dessous
        children.add(_buildEntry(word));
      } else {
        // Plusieurs : le mot une seule fois (au-dessus de la 1re), puis
        // chacune avec son numéro. (Elles se suivent dans la liste.)
        if (word.definitionNumber == 1) children.add(_buildSharedName(word));
        children.add(_buildNumberedDefinition(word));
      }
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

  /// Taille du mot dans une entrée (le reste est un peu plus petit).
  static const double _nameSize = 20;

  /// Une entrée à une seule définition : l'en-tête (mot, prononciation,
  /// type), puis la définition, un peu en retrait.
  Widget _buildEntry(DictionaryWord word) {
    return _withWordMenu(
      word,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WordHeading(word: word, nameSize: _nameSize),
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 4),
              child: _buildDefinition(word),
            ),
          ],
        ),
      ),
    );
  }

  /// Le mot tout seul, au-dessus de ses définitions numérotées. Son menu
  /// n'a que « Ajouter une définition » : les autres actions sont dans le
  /// menu de chaque définition.
  Widget _buildSharedName(DictionaryWord word) {
    return _withWordMenu(
      word,
      onlyAdd: true,
      child: Text(
        word.name,
        style: const TextStyle(fontSize: _nameSize, fontWeight: FontWeight.bold),
      ),
    );
  }

  /// Une des définitions d'un mot qui en a plusieurs : son numéro (« 2. »),
  /// puis sa prononciation et son type (s'ils sont remplis) et son texte.
  Widget _buildNumberedDefinition(DictionaryWord word) {
    final bool hasDetails = word.pronunciation != null || word.typeAndGender.isNotEmpty;
    return _withWordMenu(
      word,
      child: Padding(
        padding: const EdgeInsets.only(left: 24, top: 4, bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '${word.definitionNumber}.',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasDetails) WordHeading(word: word, nameSize: _nameSize, showName: false),
                  _buildDefinition(word),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Le texte de la définition de [word], en lecture seule.
  Widget _buildDefinition(DictionaryWord word) {
    return QuillEditor.basic(
      controller: _definitions[word.id]!, // préparé dans _loadWords
      config: QuillEditorConfig(
        scrollable: false, // c'est la page qui défile
        showCursor: false,
        // Couleurs texturées (doré, marbres) du texte
        customStyleBuilder: textTextureStyle,
        // Liens : autre mot (sa définition), note, web…
        onLaunchUrl: (url) => openLink(context, url),
      ),
    );
  }

  /// [child] avec le menu de [word] au clic droit ou à l'appui long.
  Widget _withWordMenu(DictionaryWord word, {bool onlyAdd = false, required Widget child}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) =>
          _showWordMenu(word, details.globalPosition, onlyAdd: onlyAdd),
      onLongPressStart: (details) =>
          _showWordMenu(word, details.globalPosition, onlyAdd: onlyAdd),
      child: child,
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
      onSubmit: (draft) async {
        if (!await _acceptsName(draft.name)) return false;
        await DictionaryService().createWord(widget.dictionary.id, draft);
        return true;
      },
    );
    await _loadWords();
  }

  /// « Ajouter une définition » : la fenêtre d'une entrée, avec le mot déjà
  /// écrit, puis relecture des mots.
  Future<void> _addDefinition(DictionaryWord word) async {
    await WordEditDialog.show(
      context,
      title: 'Nouvelle définition',
      fixedName: word.name,
      onSubmit: (draft) async {
        await DictionaryService().createWord(widget.dictionary.id, draft);
        return true;
      },
    );
    await _loadWords();
  }

  /// Vrai si on peut enregistrer le mot [name] : il n'est pas encore dans ce
  /// dictionnaire, ou on accepte de lui ajouter une définition.
  Future<bool> _acceptsName(String name) async {
    if (await DictionaryService().findWord(widget.dictionary.id, name) == null) return true;
    if (!mounted) return false;
    final bool? accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text('« $name » existe déjà'),
        content: const SizedBox(
          width: 360,
          child: Text('Ce mot est déjà dans ce dictionnaire. Tu peux lui ajouter cette '
              'définition, à la suite de ce qui existe.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ajouter la définition'),
          ),
        ],
      ),
    );
    return accepted ?? false;
  }

  /// Menu du clic droit sur une entrée, à l'endroit du clic. [onlyAdd] :
  /// seulement « Ajouter une définition » (voir _buildSharedName).
  void _showWordMenu(DictionaryWord word, Offset position, {required bool onlyAdd}) {
    if (_isLocked) return; // tutoriel : rien à changer
    showObjectMenu(
      context,
      // Pas d'icône à éclairer : un « rectangle » réduit au point cliqué
      iconRect: Rect.fromLTWH(position.dx, position.dy, 0, 0),
      actions: [
        if (!onlyAdd) (icon: Icons.edit, label: 'Modifier', onTap: () => _editWord(word)),
        (icon: Icons.add, label: 'Ajouter une définition', onTap: () => _addDefinition(word)),
        if (!onlyAdd) (icon: Icons.delete, label: 'Supprimer', onTap: () => _deleteWord(word)),
      ],
    );
  }

  /// « Modifier » : la même fenêtre, préremplie, puis relecture des mots.
  Future<void> _editWord(DictionaryWord word) async {
    await WordEditDialog.show(
      context,
      title: "Modifier l'entrée",
      initial: word,
      onSubmit: (draft) async {
        // Le mot n'a pas changé : rien à demander
        final bool sameName = draft.name.toLowerCase() == word.name.toLowerCase();
        if (!sameName && !await _acceptsName(draft.name)) return false;
        await DictionaryService().updateWord(word, draft);
        return true;
      },
    );
    await _loadWords();
  }

  /// « Supprimer » : confirmation, suppression, relecture des mots. (S'il a
  /// plusieurs définitions, seule [word] est supprimée.)
  Future<void> _deleteWord(DictionaryWord word) async {
    final bool isAlone = word.definitionNumber == null;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => FramedDialog(
        title: Text(isAlone
            ? 'Supprimer « ${word.name} » ?'
            : 'Supprimer la définition ${word.definitionNumber} de « ${word.name} » ?'),
        content: Text('${isAlone ? 'Là où ce mot est cité, il' : 'Là où cette définition est '
            'citée, le mot'} redeviendra du texte simple. Cette action est irréversible.'),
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
