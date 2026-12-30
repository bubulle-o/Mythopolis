import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/services/calendar_event_service.dart';
import 'package:mythopolis/services/calendar_link_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/scene_dates.dart';
import 'package:mythopolis/utils/sorting.dart';
import 'package:sqflite/sqflite.dart';

/// Un participant d'une autre scène, qu'on peut reprendre.
typedef ReusableParticipant = ({SceneParticipant participant, String sceneName});

/// Service des participants des scènes : lire, enregistrer, enlever,
/// reprendre d'une autre scène, calculer l'âge.
class SceneParticipantService {

  static final SceneParticipantService _instance = SceneParticipantService._internal();
  factory SceneParticipantService() => _instance;
  SceneParticipantService._internal();


  //////////////////////////////////////////////////////
  //                     LECTURE                      //
  //////////////////////////////////////////////////////

  /// Les participants de la scène [sceneId], dans l'ordre d'ajout.
  Future<List<SceneParticipant>> getParticipants(String sceneId) async {
    final db = await DatabaseHelper().database;
    return _withLinks(
        db, await db.query('sceneParticipants', where: 'sceneId = ?', whereArgs: [sceneId], orderBy: 'id'));
  }

  /// Les lignes [rows] → des participants, avec leurs liens.
  Future<List<SceneParticipant>> _withLinks(
      DatabaseExecutor db, List<Map<String, Object?>> rows) async {
    return [
      for (final row in rows)
        SceneParticipant.fromMap(row, [
          for (final link in await db.query('sceneParticipantLinks',
              where: 'participantId = ?', whereArgs: [row['id']], orderBy: 'position'))
            link['objectId'] as String,
        ]),
    ];
  }

  /// Ceux qu'on peut reprendre pour la scène [sceneId] : les participants
  /// des autres scènes de ses frises, de A à Z. Sans ceux qui y sont déjà
  /// (même nom) ; la même personne dans plusieurs scènes n'y est qu'une
  /// fois, sauf si son image, sa naissance ou ses liens sont différents.
  Future<List<ReusableParticipant>> getReusable(String sceneId) async {
    final db = await DatabaseHelper().database;
    final rows = sortRows(await db.rawQuery('''
      SELECT p.*, scenes.name AS sceneName FROM sceneParticipants p
      JOIN scenes ON scenes.id = p.sceneId
      WHERE p.sceneId != ? AND p.sceneId IN (
        SELECT sceneId FROM sceneTimelines WHERE timelineId IN (
          SELECT timelineId FROM sceneTimelines WHERE sceneId = ?))
    ''', [sceneId, sceneId]));
    final Set<String> seen = {
      for (final participant in await getParticipants(sceneId)) participant.name.toLowerCase(),
    };
    final List<SceneParticipant> participants = await _withLinks(db, rows);
    return [
      for (int i = 0; i < rows.length; i++)
        if (participants[i] case final SceneParticipant p
            when !seen.contains(p.name.toLowerCase()) &&
                seen.add([
                  p.name.toLowerCase(),
                  p.imagePath,
                  ...ParticipantBirth.toMap(p.birth).values,
                  ...p.links,
                ].join('\n')))
          (participant: p.reused, sceneName: rows[i]['sceneName'] as String),
    ];
  }


  //////////////////////////////////////////////////////
  //             ENREGISTREMENT, SUPPRESSION          //
  //////////////////////////////////////////////////////

  /// Enregistre [participant] dans la scène [sceneId] : nouveau s'il n'a pas
  /// d'ID, sinon remplace l'ancien (tout ou rien).
  Future<void> save(String sceneId, SceneParticipant participant) async {
    if (participant.name.trim().isEmpty) throw Exception('Le nom du participant est vide.');
    final db = await DatabaseHelper().database;
    await db.transaction((txn) => _write(txn, sceneId, participant));
  }

  /// Écrit le participant et ses liens.
  Future<void> _write(Transaction txn, String sceneId, SceneParticipant participant) async {
    int? id = participant.id;
    if (id == null) {
      id = await txn.insert('sceneParticipants', {'sceneId': sceneId, ...participant.toMap()});
    } else {
      await txn.update('sceneParticipants', participant.toMap(),
          where: 'id = ?', whereArgs: [id]);
      await txn.delete('sceneParticipantLinks', where: 'participantId = ?', whereArgs: [id]);
    }
    for (int i = 0; i < participant.links.length; i++) {
      await txn.insert('sceneParticipantLinks',
          {'participantId': id, 'position': i, 'objectId': participant.links[i]});
    }
  }

  /// Enlève [participant] de sa scène. Son image, si plus rien ne l'utilise,
  /// est supprimée au prochain démarrage (voir StorageMaintenance), comme
  /// celles des évènements.
  Future<void> delete(SceneParticipant participant) async {
    final db = await DatabaseHelper().database;
    await db.delete('sceneParticipants', where: 'id = ?', whereArgs: [participant.id]);
  }

  /// Copie tous les participants de la scène [from] dans la scène [to], en
  /// entier (scène dupliquée).
  Future<void> copyAll(String from, String to) async {
    final List<SceneParticipant> participants = await getParticipants(from);
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final SceneParticipant p in participants) {
        await _write(
          txn,
          to,
          SceneParticipant(
            name: p.name,
            imagePath: p.imagePath,
            role: p.role,
            effect: p.effect,
            typedAge: p.typedAge,
            birth: p.birth,
            links: p.links,
          ),
        );
      }
    });
  }


  //////////////////////////////////////////////////////
  //                 NAISSANCE ET ÂGE                 //
  //////////////////////////////////////////////////////

  /// La naissance [chosen] sous forme d'évènement : celui du calendrier, ou,
  /// pour une simple date, un évènement sans nom, jamais enregistré (il sert
  /// au calcul). null : elle n'existe plus.
  Future<CalendarEvent?> _eventOf(ParticipantBirth chosen) async {
    if (chosen.eventId case final String id) return CalendarEventService().getEvent(id);
    final CalendarDate date = chosen.date!;
    return CalendarEvent(
      parentCalendar: chosen.calendarId!,
      name: '',
      start: date,
      end: date,
      repeat: EventRepeat.everyYear,
      isBirth: true,
    );
  }

  /// Ce qu'on sait de la naissance [chosen] pour la scène [scene] :
  /// - [label] : « 12 Janvier, an 3 », dans son calendrier ; avec le nom si
  ///   elle y est notée : « Aria, 12 Janvier, an 3 » ;
  /// - [age] : l'âge au début de la scène, « 24 ans » ou « 24 ou 25 ans »
  ///   si la date est incomplète. null : la scène n'a pas de date, est avant
  ///   la naissance, ou leurs calendriers ne sont pas associés.
  /// Retourne null si la naissance n'existe plus. Tout est recalculé à
  /// chaque fois : une naissance corrigée corrige l'âge.
  Future<({String label, String? age})?> loadBirth(Scene scene, ParticipantBirth chosen) async {
    final CalendarEvent? birth = await _eventOf(chosen);
    if (birth == null) return null;
    final String birthCalendar = birth.parentCalendar;
    final CalendarMath there =
        CalendarMath(await CalendarService().loadSettings(birthCalendar));
    final String day = there.dateLabel(there.dayNumberOfDate(birth.start));
    final String label = birth.name.isEmpty ? day : '${birth.name}, $day';

    final start = scene.time?.start;
    final String? sceneCalendar = scene.time?.calendarId;
    if (start == null || sceneCalendar == null) return (label: label, age: null);

    // L'âge se compte dans le calendrier de la scène, comme les
    // anniversaires dans le calendrier regardé
    final CalendarMath here;
    final int birthDay;
    if (birthCalendar == sceneCalendar) {
      here = there;
      birthDay = there.lifeOf(birth).birth.firstDay;
    } else {
      here = CalendarMath(await CalendarService().loadSettings(sceneCalendar));
      final RelatedCalendar? related =
          (await CalendarLinkService().loadNetwork(sceneCalendar))
              .related
              .where((other) => other.calendar.id == birthCalendar)
              .firstOrNull;
      if (related == null) return (label: label, age: null);
      birthDay = related.lifeOf(birth, here).birth.firstDay;
    }
    return (label: label, age: here.ageLabel(birthDay, start));
  }


  //////////////////////////////////////////////////////
  //        CALENDRIER OU MOIS QU'ON SUPPRIME         //
  //////////////////////////////////////////////////////

  // Seulement les simples dates : une naissance notée dans un calendrier
  // suit son évènement.

  /// Combien de participants sont nés à une date du calendrier [calendarId]
  /// ([monthId] : seulement dans ce mois) ?
  Future<int> countBirthDays(String calendarId, {int? monthId}) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'sceneParticipants',
      columns: ['id'],
      where: monthId == null ? 'birthCalendar = ?' : 'birthCalendar = ? AND birthMonth = ?',
      whereArgs: [calendarId, ?monthId],
    );
    return rows.length;
  }

  /// Le mois [monthId] va être supprimé : ces dates passent au 1er jour du
  /// mois [nextId], comme celles des rubriques.
  Future<void> moveOutOfMonth(
    String calendarId,
    int monthId, {
    required int nextId,
    required int yearShift,
  }) async {
    final db = await DatabaseHelper().database;
    await db.rawUpdate(
      'UPDATE sceneParticipants SET birthYear = birthYear + ?, birthMonth = ?, birthDay = 1 '
      'WHERE birthCalendar = ? AND birthMonth = ?',
      [yearShift, nextId, calendarId, monthId],
    );
  }

  /// Vide ces dates : le calendrier [calendarId] va être supprimé (dans la
  /// même transaction). Les participants restent.
  Future<void> clearBirthDays(Transaction txn, String calendarId) => txn.update(
      'sceneParticipants', ParticipantBirth.toMap(null),
      where: 'birthCalendar = ?', whereArgs: [calendarId]);
}
