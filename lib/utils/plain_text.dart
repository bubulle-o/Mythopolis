import 'dart:convert';

/// Le texte simple d'un texte mis en forme (Delta JSON de Quill) : sans
/// styles, ni liens, ni images. '' si [content] est vide.
///
/// Sert à montrer le début d'une définition (voir showWordPicker) et à
/// comparer deux définitions à l'import (les IDs des liens changent d'un
/// ordinateur à l'autre : on ne compare que le texte).
String plainTextOf(Object? content) {
  if (content is! String || content.isEmpty) return '';
  try {
    return [
      for (final Object? op in jsonDecode(content) as List)
        if (op is Map && op['insert'] is String) op['insert'],
    ].join().trim();
  } catch (_) {
    return content; // pas du Delta JSON : tel quel
  }
}
