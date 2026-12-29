import 'package:mythopolis/models/calendar.dart';

// ── NAISSANCE D'UN PARTICIPANT ──

/// La naissance d'un participant, qui sert à calculer son âge. L'un ou
/// l'autre :
/// - une simple date d'un calendrier (on a cliqué sur un jour) ;
/// - une naissance déjà notée dans un calendrier : si on la corrige là-bas,
///   l'âge suit.
class ParticipantBirth {
  /// Naissance d'un calendrier : l'ID de l'évènement (null : simple date).
  final String? eventId;

  /// Simple date : son calendrier et le jour.
  final String? calendarId;
  final CalendarDate? date;

  const ParticipantBirth.event(String this.eventId)
      : calendarId = null,
        date = null;

  const ParticipantBirth.day(String this.calendarId, CalendarDate this.date) : eventId = null;

  /// Lit les colonnes d'un participant (null : pas de naissance).
  static ParticipantBirth? fromMap(Map<String, Object?> map) {
    if (map['birthId'] case final String id) return ParticipantBirth.event(id);
    final Object? calendarId = map['birthCalendar'];
    final int? year = map['birthYear'] as int?;
    if (calendarId is! String || year == null) return null;
    return ParticipantBirth.day(calendarId, (
      year: year,
      monthId: map['birthMonth'] as int,
      day: map['birthDay'] as int,
    ));
  }

  /// Les colonnes d'un participant ([birth] null : toutes vides).
  static Map<String, Object?> toMap(ParticipantBirth? birth) => {
        'birthId': birth?.eventId,
        'birthCalendar': birth?.calendarId,
        'birthYear': birth?.date?.year,
        'birthMonth': birth?.date?.monthId,
        'birthDay': birth?.date?.day,
      };
}


// ── PARTICIPANT ── (d'une scène)

/// Quelqu'un qui participe à une scène. Seul son nom est obligatoire.
///
/// Chaque scène a ses propres participants : la même personne dans deux
/// scènes, ce sont deux participants (on peut reprendre l'un pour créer
/// l'autre : voir [reused]).
/// En base : table `sceneParticipants` ; ses liens, `sceneParticipantLinks`.
class SceneParticipant {
  /// null : pas encore enregistré.
  final int? id;

  final String name;

  /// Chemin de son image (null = aucune).
  final String? imagePath;

  /// Son rôle dans la scène (texte court, null = aucun).
  final String? role;

  /// Ce que la scène change pour lui : texte mis en forme (Delta JSON de
  /// Quill). null = rien d'écrit.
  final String? effect;

  /// Son âge écrit à la main : il passe avant l'âge calculé (null = aucun).
  final String? typedAge;

  /// Sa naissance (null = aucune).
  final ParticipantBirth? birth;

  /// Ses liens : IDs d'objets de l'appli.
  final List<String> links;

  const SceneParticipant({
    this.id,
    required this.name,
    this.imagePath,
    this.role,
    this.effect,
    this.typedAge,
    this.birth,
    this.links = const [],
  });

  /// Le même, à ajouter à une autre scène : sans ce qui est propre à la
  /// première (rôle, effet, âge écrit).
  SceneParticipant get reused =>
      SceneParticipant(name: name, imagePath: imagePath, birth: birth, links: links);

  /// N'a-t-il qu'un nom ?
  bool get isOnlyName =>
      imagePath == null &&
      role == null &&
      effect == null &&
      typedAge == null &&
      birth == null &&
      links.isEmpty;

  /// Ligne de la table sceneParticipants → participant.
  factory SceneParticipant.fromMap(Map<String, Object?> map, List<String> links) =>
      SceneParticipant(
        id: map['id'] as int,
        name: map['name'] as String,
        imagePath: map['imagePath'] as String?,
        role: map['role'] as String?,
        effect: map['effect'] as String?,
        typedAge: map['typedAge'] as String?,
        birth: ParticipantBirth.fromMap(map),
        links: links,
      );

  /// Participant → ligne de la table, sans son ID ni sa scène.
  Map<String, Object?> toMap() => {
        'name': name,
        'imagePath': imagePath,
        'role': role,
        'effect': effect,
        'typedAge': typedAge,
        ...ParticipantBirth.toMap(birth),
      };
}
