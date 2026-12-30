import 'dart:convert';

import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/dictionary_links.dart';

//////////////////////////////////////////////////////
//          LIENS VERS DES OBJETS SUPPRIMÉS          //
//////////////////////////////////////////////////////

/// Transforme en texte simple les liens internes qui pointent vers un
/// objet qui n'existe plus (dossier, note, fiche, rubrique, carte ou mot
/// du dictionnaire supprimé). Pour un mot du dictionnaire, le repère ✦
/// qui le suit est retiré aussi.
///
/// Pourquoi : les IDs sont réutilisés (« le plus grand + 1 ») ; un lien
/// vers une note supprimée ouvrirait sinon la prochaine note créée avec
/// le même ID. Le texte du lien reste, seul le lien est retiré (comme à
/// l'import, voir ImportService._fixQuill).
///
/// Retire aussi les étiquettes des objets supprimés (table objectTags), et
/// les enlève des favoris (table favorites).
///
/// Appelé :
/// - après chaque suppression (dossier — avec tout son contenu —, note,
///   fiche, rubrique, carte) ;
/// - au démarrage, par le ménage (StorageMaintenance), en filet de
///   sécurité.
class LinkCleaner {
  LinkCleaner._();

  /// Un ID d'objet vers lequel un lien interne peut pointer.
  /// (word_… : un mot du dictionnaire.)
  static final RegExp _internalId = RegExp(r'^(folder|note|sheet|map|rubric|scene|word)_(tuto_)?\d+$');

  /// Tous les IDs des objets qui peuvent être la cible d'un lien (ou
  /// porter des étiquettes), en SQL. (Les mots du dictionnaire n'ont pas
  /// d'étiquettes, mais ils sont la cible de liens.)
  static const String _existingIds = '''
    SELECT id FROM folders UNION SELECT id FROM notes
    UNION SELECT id FROM sheets UNION SELECT id FROM maps
    UNION SELECT id FROM rubrics UNION SELECT id FROM scenes
    UNION SELECT id FROM dictionaryWords
  ''';

  /// Les textes Quill (Delta JSON) de l'appli qui peuvent contenir des
  /// liens : texte des notes et des scènes, zones de texte (contenu et placeholder des
  /// templates), bulles des pins, définitions des mots du dictionnaire,
  /// descriptions des évènements.
  static const List<(String table, String column)> _textColumns = [
    ('notes', 'content'),
    ('scenes', 'content'),
    ('sceneParticipants', 'effect'),
    ('textZones', 'content'),
    ('textZones', 'placeholder'),
    ('pins', 'content'),
    ('dictionaryWords', 'definition'),
    ('calendarEvents', 'description'),
  ];

  /// Retire tous les liens vers des objets qui n'existent plus.
  static Future<void> removeDeadLinks() async {
    final db = await DatabaseHelper().database;

    // Tous les IDs qui existent encore (cibles possibles d'un lien)
    final rows = await db.rawQuery(_existingIds);
    final Set<String> existing = rows.map((row) => row['id'] as String).toSet();

    for (final (table, column) in _textColumns) {
      // Seulement les textes qui contiennent au moins un lien
      final texts = await db.rawQuery(
        "SELECT id, $column AS text FROM $table WHERE $column LIKE '%https://%'",
      );
      for (final row in texts) {
        final String? cleaned =
            _withoutLinks(row['text'] as String, (id) => !existing.contains(id));
        if (cleaned == null) continue; // rien à changer
        await db.update(table, {column: cleaned}, where: 'id = ?', whereArgs: [row['id']]);
      }
    }

    // Valeurs des rubriques (à part : leur ligne n'a pas de colonne « id »,
    // elle est repérée par la rubrique, le champ ET la ligne de tableau)
    final values = await db.rawQuery(
      "SELECT rubricId, fieldId, rowId, value FROM rubricValues WHERE value LIKE '%https://%'",
    );
    for (final row in values) {
      final String? cleaned =
          _withoutLinks(row['value'] as String, (id) => !existing.contains(id));
      if (cleaned == null) continue; // rien à changer
      await db.update('rubricValues', {'value': cleaned},
          where: 'rubricId = ? AND fieldId = ? AND rowId = ?',
          whereArgs: [row['rubricId'], row['fieldId'], row['rowId']]);
    }

    // Évènements : participants et liens supprimés retirés ; un lieu garde
    // son texte, sans lien
    await db.rawDelete("DELETE FROM calendarEventItems WHERE kind IN ('participant', 'link') "
        'AND value NOT IN ($_existingIds)');
    await db.rawUpdate('UPDATE calendarEvents SET placeTarget = NULL '
        'WHERE placeTarget IS NOT NULL AND placeTarget NOT IN ($_existingIds)');
    // Pareil pour le lieu d'une scène
    await db.rawUpdate('UPDATE scenes SET placeTarget = NULL '
        'WHERE placeTarget IS NOT NULL AND placeTarget NOT IN ($_existingIds)');
    // Et les liens de ses participants
    await db.rawDelete(
        'DELETE FROM sceneParticipantLinks WHERE objectId NOT IN ($_existingIds)');
    // Et la fiche (ou note, rubrique) d'une naissance
    await db.rawUpdate('UPDATE calendarEvents SET birthTarget = NULL '
        'WHERE birthTarget IS NOT NULL AND birthTarget NOT IN ($_existingIds)');

    // Étiquettes posées sur des objets qui n'existent plus : retirées.
    // (Même raison que pour les liens : l'ID d'un objet supprimé sera
    // réutilisé, et le nouvel objet hériterait sinon de ses étiquettes.)
    await db.rawDelete('DELETE FROM objectTags WHERE objectId NOT IN ($_existingIds)');
    // Pareil pour les favoris
    await db.rawDelete('DELETE FROM favorites WHERE objectId NOT IN ($_existingIds)');
  }

  /// Le texte [content] (Delta JSON) sans ses liens internes dont l'ID
  /// vérifie [isDead]. Retourne null si rien n'a changé (ou si ce n'est
  /// pas du Delta JSON).
  static String? _withoutLinks(String content, bool Function(String id) isDead) {
    final Object? ops;
    try {
      ops = jsonDecode(content);
    } catch (_) {
      return null;
    }
    if (ops is! List) return null;

    bool changed = false;
    // Repères ✦ des mots du dictionnaire supprimés : retirés du texte
    final List<Object?> markersToRemove = [];
    for (final Object? op in ops) {
      if (op is! Map || op['attributes'] is! Map) continue;
      final Map attributes = op['attributes'] as Map;
      final Object? link = attributes['link'];
      if (link is! String || !link.startsWith('https://')) continue;

      final String id = link.substring('https://'.length);
      if (!_internalId.hasMatch(id) || !isDead(id)) continue; // lien web ou vivant

      changed = true;
      // Le ✦ d'un mot supprimé n'a plus de sens : il part entièrement
      if (DictionaryLinks.isWordId(id) && DictionaryLinks.isMarkerOp(op)) {
        markersToRemove.add(op);
        continue;
      }
      attributes.remove('link'); // le texte reste, sans lien
      if (attributes.isEmpty) op.remove('attributes');
    }
    ops.removeWhere(markersToRemove.contains);
    return changed ? jsonEncode(ops) : null;
  }
}
