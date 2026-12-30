import 'dart:isolate';
import 'dart:math' as math;

import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/placeholder.dart';
import 'package:mythopolis/utils/plain_text.dart';
import 'package:mythopolis/utils/sorting.dart';

/// Un texte dans lequel on peut chercher : l'objet qui le contient, le texte
/// simple, et sa [key] (sans majuscules ni accents, voir searchKey).
typedef SearchableText = ({String objectId, String text, String key});

/// Un extrait de texte autour du mot trouvé : « …le », « dragon »,
/// « s'envola vers… ».
typedef SearchExcerpt = ({String before, String found, String after});

/// Recherche dans l'INTÉRIEUR des textes (accueil et dossiers).
///
/// 1. [loadTexts] lit tous les textes, une fois, au début d'une recherche ;
/// 2. [find] cherche dedans, en mémoire, à chaque lettre tapée.
///
/// Où l'on cherche :
/// - note : son texte ;
/// - scène : texte, résumé, lieu, participants (nom, rôle, effet), lignes de
///   texte ajoutées ;
/// - fiche : ses zones de texte remplies, et les choix de ses menus ;
/// - rubrique : ses champs de texte, et les choix de ses menus ;
/// - carte : le nom et le texte de ses épingles ;
/// - mot du dictionnaire : sa définition ;
/// - évènement : description, lieu, participants écrits.
class TextSearchService {
  static final TextSearchService _instance = TextSearchService._internal();
  factory TextSearchService() => _instance;
  TextSearchService._internal();

  /// On cherche dans les textes à partir de 2 lettres (avec une seule, on
  /// trouverait presque tout).
  static const int _minLength = 2;

  // Longueur d'un extrait, avant et après le mot trouvé
  static const int _lettersBefore = 25;
  static const int _lettersAfter = 60;


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Tous les textes de l'appli, prêts pour [find].
  Future<List<SearchableText>> loadTexts() async {
    final db = await DatabaseHelper().database;
    // Une seule requête : id = l'objet trouvé, text = un de ses textes,
    // example = le texte d'exemple de la zone (fiches seulement).
    // Les textes fixes d'une fiche (isLocked) ne comptent pas : ils sont les
    // mêmes dans toutes les fiches d'une template.
    final rows = await db.rawQuery('''
      SELECT id, content AS text, NULL AS example FROM notes

      UNION ALL SELECT id, content, NULL FROM scenes
      UNION ALL SELECT id, summary, NULL FROM scenes
      UNION ALL SELECT id, place, NULL FROM scenes
      UNION ALL SELECT sceneId, name, NULL FROM sceneParticipants
      UNION ALL SELECT sceneId, role, NULL FROM sceneParticipants
      UNION ALL SELECT sceneId, effect, NULL FROM sceneParticipants
      UNION ALL SELECT sceneId, value, NULL FROM sceneFields WHERE type = 'text'

      UNION ALL SELECT pages.parentSheet, textZones.content,
          COALESCE(textZones.placeholder, ?)
        FROM textZones JOIN pages ON pages.id = textZones.parentPage
        WHERE pages.parentSheet IS NOT NULL AND textZones.isLocked = 0
      UNION ALL SELECT pages.parentSheet, zoneChoices.label, NULL
        FROM zoneChoices
        JOIN choiceZones ON choiceZones.id = zoneChoices.parentZone
        JOIN pages ON pages.id = choiceZones.parentPage
        WHERE pages.parentSheet IS NOT NULL AND zoneChoices.isSelected = 1

      UNION ALL SELECT v.rubricId, v.value, NULL
        FROM rubricValues v JOIN rubricFields f ON f.id = v.fieldId
        WHERE f.type IN ('text', 'plainText')
      UNION ALL SELECT v.rubricId, c.label, NULL
        FROM rubricValues v
        JOIN rubricFields f ON f.id = v.fieldId
        JOIN rubricChoices c ON c.id = v.value
        WHERE f.type = 'choice'

      UNION ALL SELECT parentMap, name, NULL FROM pins
      UNION ALL SELECT parentMap, content, NULL FROM pins

      UNION ALL SELECT id, definition, NULL FROM dictionaryWords

      UNION ALL SELECT id, description, NULL FROM calendarEvents
      UNION ALL SELECT id, place, NULL FROM calendarEvents
      UNION ALL SELECT parentEvent, value, NULL FROM calendarEventItems
        WHERE kind = 'participantText'
    ''', [placeholderDelta()]);

    final List<(String, String, String?)> raw = [
      for (final row in rows)
        if (row['text'] != null)
          (row['id'] as String, row['text'] as String, row['example'] as String?),
    ];
    return _prepareAside(raw);
  }

  /// [_prepare] dans un autre fil (Isolate) : l'appli ne se fige pas, même
  /// avec beaucoup de longs textes. (Fonction à part : l'autre fil ne reçoit
  /// que [raw].)
  static Future<List<SearchableText>> _prepareAside(List<(String, String, String?)> raw) =>
      Isolate.run(() => _prepare(raw));

  /// Textes de la base → textes simples, sans les vides ni les textes
  /// d'exemple des zones pas encore remplies.
  static List<SearchableText> _prepare(List<(String, String, String?)> raw) {
    final List<SearchableText> texts = [];
    for (final (String id, String content, String? example) in raw) {
      final String text = _oneLine(content);
      if (text.isEmpty || (example != null && text == _oneLine(example))) continue;
      texts.add((objectId: id, text: text, key: searchKey(text)));
    }
    return texts;
  }

  /// Le texte simple de [content], sur une seule ligne.
  static String _oneLine(String content) =>
      plainTextOf(content).replaceAll(RegExp(r'\s+'), ' ').trim();


  //////////////////////////////////////////////////////
  //                    RECHERCHE                     //
  //////////////////////////////////////////////////////

  /// Les objets dont un texte contient [query] : leur ID → un extrait autour
  /// du premier endroit trouvé.
  static Map<String, SearchExcerpt> find(List<SearchableText> texts, String query) {
    final String wanted = searchKey(query.trim());
    if (wanted.length < _minLength) return const {};

    final Map<String, SearchExcerpt> found = {};
    for (final SearchableText item in texts) {
      if (found.containsKey(item.objectId)) continue; // un extrait suffit
      final int start = item.key.indexOf(wanted);
      if (start < 0) continue;
      found[item.objectId] = _excerpt(
        item.text,
        _placeInText(item.text, start),
        _placeInText(item.text, start + wanted.length),
      );
    }
    return found;
  }

  /// Une place dans la clé → la même place dans le vrai [text]. Ce n'est pas
  /// toujours le même nombre : « œ » devient « oe » (2 lettres) dans la clé.
  static int _placeInText(String text, int placeInKey) {
    int counted = 0;
    for (int i = 0; i < text.length; i++) {
      if (counted >= placeInKey) return i;
      counted += 'æœÆŒ'.contains(text[i]) ? 2 : 1;
    }
    return text.length;
  }

  /// Coupe [text] autour du mot trouvé (de [from] à [to]), sans couper un mot
  /// en deux ; « … » là où il manque du texte.
  static SearchExcerpt _excerpt(String text, int from, int to) {
    int start = math.max(0, from - _lettersBefore);
    if (start > 0) {
      final int space = text.indexOf(' ', start);
      start = space >= 0 && space < from ? space + 1 : from;
    }
    int end = math.min(text.length, to + _lettersAfter);
    if (end < text.length) {
      final int space = text.lastIndexOf(' ', end);
      if (space >= to) end = space;
    }
    return (
      before: '${start > 0 ? '…' : ''}${text.substring(start, from)}',
      found: text.substring(from, to),
      after: '${text.substring(to, end)}${end < text.length ? '…' : ''}',
    );
  }
}
