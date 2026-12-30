import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/dictionary_service.dart';
import 'package:mythopolis/utils/sorting.dart';

/// Un objet qui cite un autre objet (rétrolien) : son ID, son nom, et
/// son type écrit en clair (« Note », « Fiche », « Carte »).
typedef Backlink = ({String id, String name, String kind});

/// Rétroliens (« Cité par : ») : les objets dont le texte contient un
/// lien interne vers un objet donné.
///
/// Un lien interne est rangé dans le texte Quill (Delta JSON) sous la
/// forme `"link":"https://note_00012"` (voir internal_links.dart). On
/// cherche donc ce morceau de texte, guillemets compris : ainsi
/// « note_00012 » ne trouve pas « note_000123 ».
///
/// Où peut se trouver un lien :
/// - le texte d'une note → « Note : nom » ;
/// - une zone de texte d'une page de fiche → « Fiche : nom » ;
/// - un champ d'une rubrique → « Rubrique : nom » ;
/// - la bulle d'un pin → « Carte : nom » ;
/// - le texte d'une scène → « Scène : nom » (une scène cite aussi sa note
///   liée, son lieu et les liens de ses participants) ;
/// - la description d'un évènement de calendrier → « Évènement : nom » (il
///   cite aussi son lieu, ses participants, ses liens et, pour une
///   naissance, la fiche de la personne) ;
/// - la définition d'un mot du dictionnaire → « Mot : elfe ».
/// (Les templates ne comptent pas : ce ne sont pas des objets rangés.)
class BacklinkService {

  static final BacklinkService _instance = BacklinkService._internal();
  factory BacklinkService() => _instance;
  BacklinkService._internal();

  /// Les objets qui citent l'objet [id] : notes, puis fiches, puis
  /// rubriques, cartes, scènes, évènements et mots, chaque groupe de A à Z.
  /// L'objet lui-même n'est jamais dans la liste (une note qui a un lien
  /// vers elle-même).
  Future<List<Backlink>> citing(String id) async {
    final db = await DatabaseHelper().database;
    // Le morceau de texte cherché, guillemets compris
    final String needle = '"https://$id"';
    // instr(texte, morceau) > 0 : le texte contient le morceau, tel quel
    // (contrairement à LIKE, où « _ » voudrait dire « n'importe quel
    // caractère »)

    // ── Notes : leur texte ──
    final notes = await db.rawQuery('''
      SELECT id, name FROM notes
      WHERE instr(content, ?) > 0 AND id != ?
    ''', [needle, id]);

    // ── Fiches : les zones de texte de leurs pages ──
    // (DISTINCT : une fiche citée dans plusieurs zones n'apparaît qu'une fois)
    final sheets = await db.rawQuery('''
      SELECT DISTINCT sheets.id, sheets.name FROM sheets
      JOIN pages ON pages.parentSheet = sheets.id
      JOIN textZones ON textZones.parentPage = pages.id
      WHERE instr(textZones.content, ?) > 0 AND sheets.id != ?
    ''', [needle, id]);

    // ── Cartes : les bulles de leurs pins ──
    final maps = await db.rawQuery('''
      SELECT DISTINCT maps.id, maps.name FROM maps
      JOIN pins ON pins.parentMap = maps.id
      WHERE instr(pins.content, ?) > 0 AND maps.id != ?
    ''', [needle, id]);

    // ── Rubriques : ce qui est écrit dans leurs champs ──
    final rubrics = await db.rawQuery('''
      SELECT DISTINCT rubrics.id, rubrics.name FROM rubrics
      JOIN rubricValues ON rubricValues.rubricId = rubrics.id
      WHERE instr(rubricValues.value, ?) > 0 AND rubrics.id != ?
    ''', [needle, id]);

    // ── Scènes : leur texte, leur note liée, leur lieu, ou leurs
    //    participants (liens, et texte de l'effet) ──
    final scenes = await db.rawQuery('''
      SELECT id, name FROM scenes
      WHERE (instr(content, ?) > 0 OR noteId = ? OR placeTarget = ? OR id IN (
          SELECT p.sceneId FROM sceneParticipants p
          LEFT JOIN sceneParticipantLinks l ON l.participantId = p.id
          WHERE l.objectId = ? OR instr(p.effect, ?) > 0))
        AND id != ?
    ''', [needle, id, id, id, needle, id]);

    // ── Évènements : leur description, leur lieu, la personne née, leurs
    //    participants ou leurs liens ──
    // (Sans répétition : un ancien évènement, jamais montré, voir
    // CalendarEventService.getEvents)
    final events = await db.rawQuery('''
      SELECT id, name FROM calendarEvents
      WHERE repeatUnit IS NOT NULL
        AND (instr(description, ?) > 0 OR placeTarget = ? OR birthTarget = ? OR id IN (
          SELECT parentEvent FROM calendarEventItems
          WHERE kind IN ('participant', 'link') AND value = ?))
    ''', [needle, id, id, id]);

    // ── Mots du dictionnaire : leur définition ──
    // (Lus par leur service, qui donne le numéro de la définition : « elfe₂ »)
    final words = (await DictionaryService().getAllWords())
        .where((word) => word.id != id && word.definition.contains(needle));

    /// Lignes de la base → rétroliens du type [kind], de A à Z.
    List<Backlink> toLinks(List<Map<String, Object?>> rows, String kind) => [
          for (final row in sortRows(rows))
            (id: row['id'] as String, name: row['name'] as String, kind: kind),
        ];

    return [
      ...toLinks(notes, 'Note'),
      ...toLinks(sheets, 'Fiche'),
      ...toLinks(rubrics, 'Rubrique'),
      ...toLinks(maps, 'Carte'),
      ...toLinks(scenes, 'Scène'),
      ...toLinks(events, 'Évènement'),
      for (final word in words) (id: word.id, name: word.displayName, kind: 'Mot'),
    ];
  }
}
