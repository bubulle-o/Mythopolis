import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/utils/enum.dart';

/// Trie le contenu d'un dossier (dossiers, notes, fiches, cartes,
/// mélangés ou non) selon le réglage [mode]. Retourne une NOUVELLE liste.
///
/// - category     : dossiers, puis notes, rubriques, fiches, cartes, scènes ;
///                  chaque groupe de A à Z ;
/// - alphabetical : tout mélangé, de A à Z ;
/// - lastModified : tout mélangé, le plus récent en premier.
List<T> sortItems<T extends Object>(List<T> items, SortMode mode) {
  final List<T> sorted = [...items];
  sorted.sort((a, b) {
    switch (mode) {
      case SortMode.category:
        final int byCategory = _categoryRank(a).compareTo(_categoryRank(b));
        return byCategory != 0 ? byCategory : _compareNames(a, b);
      case SortMode.alphabetical:
        return _compareNames(a, b);
      case SortMode.lastModified:
        final int byDate = _dateOf(b).compareTo(_dateOf(a)); // récent d'abord
        return byDate != 0 ? byDate : _compareNames(a, b);
    }
  });
  return sorted;
}

/// Ordre des catégories : dossiers, notes, rubriques, fiches, cartes,
/// scènes, puis (recherche de l'accueil) dictionnaires, mots du
/// dictionnaire, calendriers et frises.
int _categoryRank(Object item) => switch (item) {
      Folder() => 0,
      Note() => 1,
      Rubric() => 2,
      Sheet() => 3,
      MapModel() => 4,
      Scene() => 5,
      Dictionary() => 6,
      DictionaryWord() => 7,
      Calendar() => 8,
      Timeline() => 9,
      _ => 10,
    };

String _nameOf(Object item) => switch (item) {
      final Folder f => f.name,
      final Note n => n.name,
      final Sheet s => s.name,
      final Rubric r => r.name,
      final MapModel m => m.name,
      final Scene s => s.name,
      final Dictionary d => d.name,
      final DictionaryWord w => w.name,
      final Calendar c => c.name,
      final Timeline t => t.name,
      _ => '',
    };

int _dateOf(Object item) => switch (item) {
      final Folder f => f.lastModified,
      final Note n => n.lastModified,
      final Sheet s => s.lastModified,
      final Rubric r => r.lastModified,
      final MapModel m => m.lastModified,
      final Scene s => s.lastModified,
      _ => 0,
    };

/// Compare deux noms comme on s'y attend en français : sans tenir compte
/// des majuscules ni des accents (« écurie » se range avec les « e »).
int _compareNames(Object a, Object b) => compareText(_nameOf(a), _nameOf(b));

/// Compare deux textes comme dans un dictionnaire français : sans tenir
/// compte des majuscules ni des accents. Sert aussi à ranger les mots des
/// dictionnaires de A à Z.
int compareText(String a, String b) => _sortKey(a).compareTo(_sortKey(b));

/// Vrai si [name] contient [query], sans tenir compte des majuscules ni
/// des accents (« ecu » trouve « Écurie »). Recherche vide : tout passe.
bool matchesSearch(String name, String query) {
  final String wanted = _sortKey(query.trim());
  return wanted.isEmpty || _sortKey(name).contains(wanted);
}

/// Les étiquettes de [tags] dont le nom contient [query] (mêmes règles
/// que matchesSearch). Recherche vide : AUCUNE (on n'affiche les
/// étiquettes sous le nom que si on les cherche).
List<Tag> matchingTags(List<Tag>? tags, String query) {
  if (query.trim().isEmpty || tags == null) return const [];
  return tags.where((tag) => matchesSearch(tag.name, query)).toList();
}

/// ID d'un dossier, d'une note, d'une fiche, d'une rubrique ou d'une
/// carte ('' sinon).
String idOf(Object item) => switch (item) {
      final Folder f => f.id,
      final Note n => n.id,
      final Sheet s => s.id,
      final Rubric r => r.id,
      final MapModel m => m.id,
      final Scene s => s.id,
      final Dictionary d => d.id,
      final DictionaryWord w => w.id,
      final Calendar c => c.id,
      final Timeline t => t.id,
      _ => '',
    };

/// Nom en minuscules, sans accents.
String _sortKey(String name) {
  const Map<String, String> accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i',
    'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u',
    'ç': 'c', 'ñ': 'n', 'ÿ': 'y', 'æ': 'ae', 'œ': 'oe',
  };
  final StringBuffer buffer = StringBuffer();
  for (final String char in name.toLowerCase().split('')) {
    buffer.write(accents[char] ?? char);
  }
  return buffer.toString();
}
