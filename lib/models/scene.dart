import 'package:mythopolis/models/scene_time.dart';

/// Où en est une scène. En base : le nom anglais (« planned »).
enum SceneStatus {
  unknown('?'), // au départ
  planned('Prévu'),
  played('Joué'),
  abandoned('Abandonné');

  /// Le nom affiché.
  final String label;
  const SceneStatus(this.label);
}


// ── SCÈNE ──

/// Une scène : un moment de l'histoire. Rangée dans un dossier, comme les
/// notes et les cartes ; elle peut aussi être sur une ou plusieurs frises
/// (table `sceneTimelines`, voir SceneService).
///
/// Son texte est SOIT le sien ([content]), SOIT celui d'une note liée
/// ([noteId]) : jamais les deux. Avec une note liée, la bannière affichée
/// est celle de la note, et [content], [bannerPath] et
/// [bannerOriginalPath] sont vides.
/// En base : table `scenes`.
class Scene {
  /// ID au format « scene_00001 ».
  final String id;

  /// Nom affiché.
  final String name;

  /// ID du dossier qui la contient (toujours un dossier).
  final String parentFolder;

  /// Sa couleur : celle de son icône ET de son nom sur la frise (ARGB en
  /// entier, ou le nombre d'une texture : voir IconTextures). null = icône
  /// de la couleur par défaut du thème, nom de la couleur de la frise.
  final int? color;

  /// Son image personnelle, carrée : dans la pellicule de son icône, et en
  /// rond sur la frise. null = aucune.
  final String? timelineImagePath;

  /// Son dessin (un des dessins de pins, comme pour un évènement) : dans les
  /// calendriers, de sa couleur ; et sur la frise, en blanc, si elle n'a pas
  /// d'image. null = aucun.
  final String? icon;

  /// Dernière modification (création, ouverture), en millisecondes depuis
  /// 1970 : sert au tri.
  final int lastModified;

  /// Résumé court, sans mise en forme. null = aucun.
  final String? summary;

  /// Son propre texte (Delta JSON de Quill, comme une note). Pas lu dans
  /// les listes (voir SceneService._listColumns).
  final String? content;

  /// Sa propre bannière : version recadrée, et image d'origine.
  final String? bannerPath;
  final String? bannerOriginalPath;

  /// ID de la note liée. null = aucune.
  final String? noteId;

  /// Où elle en est (encadré de sa page).
  final SceneStatus status;

  /// Le lieu, écrit librement, et l'objet de l'appli qu'il ouvre (jamais
  /// une scène). null = aucun.
  final String? place;
  final String? placeTarget;

  /// Quand elle se passe (null : pas encore dit).
  final SceneTime? time;

  const Scene({
    required this.id,
    required this.name,
    required this.parentFolder,
    this.color,
    this.lastModified = 0,
    this.summary,
    this.content,
    this.bannerPath,
    this.bannerOriginalPath,
    this.noteId,
    this.status = SceneStatus.unknown,
    this.place,
    this.placeTarget,
    this.time,
    this.timelineImagePath,
    this.icon,
  });

  /// Ligne de la table scenes → scène.
  factory Scene.fromMap(Map<String, Object?> map) => Scene(
        id: map['id'] as String,
        name: map['name'] as String,
        parentFolder: map['parentFolder'] as String,
        color: map['color'] as int?,
        lastModified: map['lastModified'] as int,
        summary: map['summary'] as String?,
        content: map['content'] as String?,
        bannerPath: map['bannerPath'] as String?,
        bannerOriginalPath: map['bannerOriginalPath'] as String?,
        noteId: map['noteId'] as String?,
        // (Pas lu dans les listes : « ? »)
        status: SceneStatus.values.asNameMap()[map['status']] ?? SceneStatus.unknown,
        place: map['place'] as String?,
        placeTarget: map['placeTarget'] as String?,
        time: SceneTime.fromMap(map),
        timelineImagePath: map['timelineImagePath'] as String?,
        icon: map['icon'] as String?,
      );

  /// Scène → ligne de la table scenes.
  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'parentFolder': parentFolder,
        'color': color,
        'lastModified': lastModified,
        'summary': summary,
        'content': content,
        'bannerPath': bannerPath,
        'bannerOriginalPath': bannerOriginalPath,
        'noteId': noteId,
        'status': status.name,
        'place': place,
        'placeTarget': placeTarget,
        ...SceneTime.toMap(time),
        'timelineImagePath': timelineImagePath,
        'icon': icon,
      };
}
