// ── DICTIONNAIRE ── (pas de bandeau « ////// » en tout début de
// fichier : Dart le prendrait pour la doc de la bibliothèque)

/// Un dictionnaire (« Langue elfique », « Termes de magie »…) : une liste
/// de mots, chacun avec sa définition (voir DictionaryWord).
///
/// Les dictionnaires ne sont PAS rangés dans les dossiers : ils sont tous
/// dans l'onglet « Dictionnaires » de l'accueil.
/// En base : table `dictionaries`, ses mots dans `dictionaryWords`.
class Dictionary {
  /// ID au format « dictionary_00001 ».
  final String id;

  /// Nom affiché.
  final String name;

  /// Couleur de la plume de l'icône (ARGB en entier, ou le nombre d'une
  /// texture : voir IconTextures). null = couleur par défaut du thème.
  /// (L'encrier, lui, n'est jamais colorié.)
  final int? color;

  const Dictionary({required this.id, required this.name, this.color});

  /// Ligne de la table dictionaries → dictionnaire.
  factory Dictionary.fromMap(Map<String, Object?> map) => Dictionary(
        id: map['id'] as String,
        name: map['name'] as String,
        color: map['color'] as int?,
      );

  /// Dictionnaire → ligne de la table dictionaries.
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'color': color};
}


//////////////////////////////////////////////////////
//                 MOT DU DICTIONNAIRE              //
//////////////////////////////////////////////////////

/// Un mot de vocabulaire d'un dictionnaire, avec UNE définition.
///
/// Un mot à deux définitions, ce sont deux DictionaryWord de même [name] :
/// chacun a son ID (on peut citer l'un ou l'autre), sa prononciation, son
/// type et son genre. La page du dictionnaire les réunit sous un seul mot.
///
/// Dans un texte (note, zone de texte, rubrique, pin, autre définition),
/// un mot du dictionnaire est un lien interne `https://word_00012`, suivi
/// du repère ✦ en indice (voir QuillToolbar). En lecture, un clic dessus
/// ouvre une petite fenêtre avec la définition (voir word_popup.dart).
class DictionaryWord {
  /// ID au format « word_00001 ».
  final String id;

  /// Le dictionnaire qui contient le mot.
  final String parentDictionary;

  /// Le mot lui-même (« elfe »).
  final String name;

  /// La définition (obligatoire) : texte mis en forme (Delta JSON de
  /// Quill), qui peut contenir des liens et d'autres mots du dictionnaire.
  final String definition;

  /// Facultatif : la prononciation, écrite librement (ex. « ɛlf »),
  /// affichée entre crochets : [ɛlf]. null = pas de prononciation.
  final String? pronunciation;

  /// Facultatif : le type du mot, écrit librement (ex. « nom », « verbe »,
  /// « locution »), affiché en italique. null = pas de type.
  final String? wordType;

  /// Facultatif : le genre (pour un nom). null = pas de genre.
  final WordGender? gender;

  /// Le numéro de cette définition, quand le mot en a plusieurs : 1 pour la
  /// première ajoutée, 2 pour la suivante… null s'il n'en a qu'une. Pas
  /// rangé en base : calculé à la lecture (voir DictionaryService).
  final int? definitionNumber;

  const DictionaryWord({
    required this.id,
    required this.parentDictionary,
    required this.name,
    required this.definition,
    this.pronunciation,
    this.wordType,
    this.gender,
    this.definitionNumber,
  });

  /// Ligne de la table dictionaryWords → mot.
  factory DictionaryWord.fromMap(Map<String, Object?> map, {int? definitionNumber}) =>
      DictionaryWord(
        id: map['id'] as String,
        parentDictionary: map['parentDictionary'] as String,
        name: map['name'] as String,
        definition: map['definition'] as String? ?? '',
        pronunciation: map['pronunciation'] as String?,
        wordType: map['wordType'] as String?,
        gender: WordGender.fromCode(map['gender'] as String?),
        definitionNumber: definitionNumber,
      );

  /// Le numéro de la définition en indice (« ₂ ») ; vide s'il n'y en a pas.
  /// (Ce sont des caractères « indice » : pas besoin de style.)
  String get definitionMark {
    const String digits = '₀₁₂₃₄₅₆₇₈₉';
    final String number = definitionNumber?.toString() ?? '';
    return number.split('').map((d) => d.isEmpty ? '' : digits[int.parse(d)]).join();
  }

  /// Le mot tel qu'il est montré dans les listes : « elfe₂ ». (Dans les
  /// textes, c'est [name] qui est écrit, sans numéro.)
  String get displayName => '$name$definitionMark';

  /// Mot → ligne de la table dictionaryWords.
  Map<String, Object?> toMap() => {
        'id': id,
        'parentDictionary': parentDictionary,
        'name': name,
        'definition': definition,
        'pronunciation': pronunciation,
        'wordType': wordType,
        'gender': gender?.code,
      };

  /// Le type et le genre abrégé, comme dans un vrai dictionnaire (ex.
  /// « nom m. »). Vide s'il n'y a ni l'un ni l'autre. (Affiché en
  /// italique après la prononciation : voir WordHeading.)
  String get typeAndGender {
    final List<String> parts = [];
    if (wordType != null) parts.add(wordType!);
    if (gender != null) parts.add(gender!.abbreviation);
    return parts.join(' ');
  }
}


/// Ce qu'on remplit dans la fenêtre d'un mot (voir WordEditDialog) :
/// tout le mot, sauf ses IDs. Les champs facultatifs vides valent null.
typedef WordDraft = ({
  String name,
  String definition,
  String? pronunciation,
  String? wordType,
  WordGender? gender,
});


//////////////////////////////////////////////////////
//                 GENRE D'UN MOT                   //
//////////////////////////////////////////////////////

/// Le genre d'un nom. [code] est ce qui est rangé en base ; [label] le
/// nom dans le menu ; [abbreviation] ce qui est affiché dans l'entrée.
enum WordGender {
  masculine('m', 'masculin', 'm.'),
  feminine('f', 'féminin', 'f.'),
  both('mf', 'masculin et féminin', 'm. et f.'),
  neuter('n', 'neutre', 'n.');

  final String code;
  final String label;
  final String abbreviation;

  const WordGender(this.code, this.label, this.abbreviation);

  /// Code rangé en base → genre (null si vide ou inconnu).
  static WordGender? fromCode(String? code) {
    for (final WordGender gender in values) {
      if (gender.code == code) return gender;
    }
    return null;
  }
}
