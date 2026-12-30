import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/dictionary.dart';
import 'package:mythopolis/models/folder.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/rubric.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/sheet_template.dart';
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
/// dictionnaire, calendriers, évènements, frises, templates de rubrique et
/// de fiche.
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
      CalendarEvent() => 9,
      Timeline() => 10,
      RubricTemplate() => 11,
      SheetTemplate() => 12,
      _ => 13,
    };

/// Nom d'un objet de l'appli, quel que soit son type ('' si inconnu).
String nameOf(Object item) => switch (item) {
      final Folder f => f.name,
      final Note n => n.name,
      final Sheet s => s.name,
      final Rubric r => r.name,
      final MapModel m => m.name,
      final Scene s => s.name,
      final Dictionary d => d.name,
      final DictionaryWord w => w.name,
      final Calendar c => c.name,
      final CalendarEvent e => e.name,
      final Timeline t => t.name,
      final RubricTemplate t => t.name,
      final SheetTemplate t => t.name,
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
/// des majuscules ni des accents (« écurie » se range avec les « e »). À
/// égalité (définitions d'un même mot…) : le premier créé d'abord.
int _compareNames(Object a, Object b) {
  final int byName = compareText(nameOf(a), nameOf(b));
  return byName != 0 ? byName : idOf(a).compareTo(idOf(b));
}

/// Compare deux textes comme dans un dictionnaire français : sans tenir
/// compte des majuscules ni des accents. Sert aussi à ranger les mots des
/// dictionnaires de A à Z.
///
/// Les nombres sont comparés EN ENTIER, pas chiffre par chiffre :
/// « Chapitre 2 » passe donc avant « Chapitre 10 ».
int compareText(String a, String b) {
  final String textA = searchKey(a), textB = searchKey(b);
  int i = 0, j = 0; // où on en est dans chaque texte
  while (i < textA.length && j < textB.length) {
    final String numberA = _numberAt(textA, i), numberB = _numberAt(textB, j);
    if (numberA.isNotEmpty && numberB.isNotEmpty) {
      // Un nombre des deux côtés : le plus petit d'abord
      final int byNumber = _compareNumbers(numberA, numberB);
      if (byNumber != 0) return byNumber;
      i += numberA.length;
      j += numberB.length;
    } else {
      // Sinon : lettre par lettre
      final int byLetter = textA[i].compareTo(textB[j]);
      if (byLetter != 0) return byLetter;
      i++;
      j++;
    }
  }
  // Un des textes est fini : celui-là d'abord (« elfe » avant « elfes »)
  final int byRest = (textA.length - i).compareTo(textB.length - j);
  // Encore à égalité (« 1 » et « 01 ») : ordre habituel
  return byRest != 0 ? byRest : textA.compareTo(textB);
}

/// Les chiffres qui se suivent dans [text], à partir de la place [start]
/// ('' si ce n'est pas un chiffre).
String _numberAt(String text, int start) {
  int end = start;
  // 48 à 57 : les codes des caractères « 0 » à « 9 »
  while (end < text.length && text.codeUnitAt(end) >= 48 && text.codeUnitAt(end) <= 57) {
    end++;
  }
  return text.substring(start, end);
}

/// Compare deux nombres écrits en chiffres. Sans les convertir en `int` :
/// un nombre très long n'y tiendrait pas.
int _compareNumbers(String a, String b) {
  // Les zéros du début ne comptent pas (« 007 » = « 7 »)
  final RegExp zeros = RegExp('^0+');
  final String numberA = a.replaceFirst(zeros, ''), numberB = b.replaceFirst(zeros, '');
  // Plus de chiffres = plus grand. Autant de chiffres : ordre habituel
  return numberA.length != numberB.length
      ? numberA.length - numberB.length
      : numberA.compareTo(numberB);
}

/// Trie des lignes de la base d'après leur colonne `name`, comme
/// [compareText] (SQLite, lui, met « 10 » avant « 2 » et « É » après « Z »).
/// Même nom : d'après leur `id`. Retourne une NOUVELLE liste.
List<Map<String, Object?>> sortRows(List<Map<String, Object?>> rows) => [...rows]
  ..sort((a, b) {
    final int byName = compareText(a['name'] as String, b['name'] as String);
    return byName != 0 ? byName : (a['id'] as Comparable).compareTo(b['id']);
  });

/// Vrai si [name] contient [query], sans tenir compte des majuscules ni
/// des accents (« ecu » trouve « Écurie »). Recherche vide : tout passe.
bool matchesSearch(String name, String query) {
  final String wanted = searchKey(query.trim());
  return wanted.isEmpty || searchKey(name).contains(wanted);
}

/// Les étiquettes de [tags] dont le nom contient [query] (mêmes règles
/// que matchesSearch). Recherche vide : AUCUNE (on n'affiche les
/// étiquettes sous le nom que si on les cherche).
List<Tag> matchingTags(List<Tag>? tags, String query) {
  if (query.trim().isEmpty || tags == null) return const [];
  return tags.where((tag) => matchesSearch(tag.name, query)).toList();
}

/// ID d'un objet de l'appli, quel que soit son type ('' si inconnu).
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
      final CalendarEvent e => e.id,
      final Timeline t => t.id,
      final RubricTemplate t => t.id,
      final SheetTemplate t => t.id,
      _ => '',
    };

/// Nom (ou texte) en minuscules, sans accents. Sert aussi à la recherche
/// dans les textes (voir TextSearchService).
String searchKey(String name) {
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
