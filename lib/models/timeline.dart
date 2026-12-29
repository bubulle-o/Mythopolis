// ── FRISE ── (« timeline » dans le code)

/// Une frise : une suite de scènes reliées dans le temps.
///
/// Comme les calendriers, les frises ne sont PAS rangées dans les
/// dossiers : elles sont toutes dans l'onglet « Chronologie » de l'accueil.
/// En base : table `timelines`.
class Timeline {
  /// ID au format « timeline_00001 ».
  final String id;

  /// Nom affiché.
  final String name;

  /// Couleur de la frise et de son icône (ARGB en entier, ou le nombre
  /// d'une texture : voir IconTextures). null = couleur par défaut du thème.
  final int? color;

  /// ID du calendrier de la frise (null = frise sans calendrier).
  final String? parentCalendar;

  // ── Vue avec les autres frises de son calendrier ──

  /// Au-dessus de la flèche commune, ou en dessous (null = pas encore
  /// choisi : voir TimelineService.getTimelinesWithSides).
  final bool? isTop;

  /// Cochée dans la légende.
  final bool isShown;

  const Timeline({
    required this.id,
    required this.name,
    this.color,
    this.parentCalendar,
    this.isTop,
    this.isShown = true,
  });

  /// Ligne de la table timelines → frise.
  factory Timeline.fromMap(Map<String, Object?> map) => Timeline(
        id: map['id'] as String,
        name: map['name'] as String,
        color: map['color'] as int?,
        parentCalendar: map['parentCalendar'] as String?,
        isTop: map['isTop'] == null ? null : map['isTop'] == 1,
        isShown: map['isShown'] == 1,
      );

  /// Frise → ligne de la table timelines. (SQLite n'a pas de vrai/faux : 1
  /// ou 0.)
  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'color': color,
        'parentCalendar': parentCalendar,
        'isTop': switch (isTop) { null => null, true => 1, false => 0 },
        'isShown': isShown ? 1 : 0,
      };
}
