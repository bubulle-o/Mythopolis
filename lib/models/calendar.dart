// ── CALENDRIER ── (pas de bandeau « ////// » en tout début de
// fichier : Dart le prendrait pour la doc de la bibliothèque)

/// Un calendrier inventé (« Calendrier de l'Empire »…) : ce qu'il faut pour
/// l'afficher dans une liste. Ses réglages (heures, semaine, mois…) sont à
/// part : voir CalendarSettings.
///
/// Comme les dictionnaires, les calendriers ne sont PAS rangés dans les
/// dossiers : ils sont tous dans l'onglet « Chronologie » de l'accueil.
/// En base : table `calendars`.
class Calendar {
  /// ID au format « calendar_00001 ».
  final String id;

  /// Nom affiché.
  final String name;

  /// Couleur de l'icône, sur la bande du haut (ARGB en entier, ou le nombre
  /// d'une texture : voir IconTextures). null = couleur par défaut (doré).
  final int? color;

  const Calendar({required this.id, required this.name, this.color});

  /// Ligne de la table calendars → calendrier.
  factory Calendar.fromMap(Map<String, Object?> map) => Calendar(
        id: map['id'] as String,
        name: map['name'] as String,
        color: map['color'] as int?,
      );

  /// Calendrier → sa part de la ligne de la table calendars (les réglages
  /// font le reste : voir CalendarSettings.toMap).
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'color': color};
}


//////////////////////////////////////////////////////
//                    RÉGLAGES                      //
//////////////////////////////////////////////////////

// Les classes ci-dessous sont MODIFIABLES (champs sans « final ») : l'écran
// des réglages les change directement, puis enregistre le tout
// (voir CalendarService.saveSettings).

/// Tous les réglages d'un calendrier.
class CalendarSettings {
  /// Nombre d'heures dans un jour, et de minutes dans une heure.
  int hoursPerDay;
  int minutesPerHour;

  /// Les jours de la semaine, dans l'ordre (au moins un).
  List<CalendarWeekday> weekdays;

  /// true : le 1er jour de chaque mois est toujours le 1er jour de la
  /// semaine ; false : la semaine continue d'un mois à l'autre.
  bool weekRestarts;

  /// Les semaines du mois ont-elles un nom (« Fer », « Feu »…) ? Sans effet
  /// si la semaine continue d'un mois à l'autre (voir
  /// CalendarMath.showWeekNames) ; le choix est quand même gardé.
  bool hasWeekNames;

  /// Les noms choisis, les mêmes pour tous les mois : le premier est celui
  /// de la 1re semaine… Il peut en manquer (« Semaine 3 ») ou y en avoir
  /// trop (gardés en réserve). Voir CalendarMath.weekName.
  List<String> weekNames;

  /// Les mois ET les jours hors mois, dans l'ordre de l'année (au moins un
  /// vrai mois).
  List<CalendarMonth> months;

  /// La règle des années bissextiles (null = pas d'année bissextile). Le
  /// mois qui reçoit le jour en plus est celui marqué hasLeapDay.
  LeapRule? leapRule;

  /// Les ères, de la plus ancienne à la plus récente (peut être vide).
  List<CalendarEra> eras;

  /// Le nom des années avant l'an 1 (« av. J.-C. »). Vide = pas de nom.
  String nameBeforeYearOne;

  /// Les saisons, dans l'ordre où elles ont été ajoutées (peut être vide).
  List<CalendarSeason> seasons;

  CalendarSettings({
    required this.hoursPerDay,
    required this.minutesPerHour,
    required this.weekdays,
    this.weekRestarts = false,
    this.hasWeekNames = false,
    List<String>? weekNames,
    required this.months,
    this.leapRule,
    List<CalendarEra>? eras,
    this.nameBeforeYearOne = '',
    List<CalendarSeason>? seasons,
  })  : weekNames = weekNames ?? [],
        eras = eras ?? [],
        seasons = seasons ?? [];

  /// Nombre de jours d'une année normale (jours hors mois compris).
  int get daysPerYear => months.fold(0, (total, month) => total + month.days);

  /// Nombre de vrais mois (sans les jours hors mois).
  int get monthCount => months.where((month) => month.isMonth).length;

  /// La part des réglages rangée dans la ligne de la table calendars (la
  /// semaine, les mois, les ères et les saisons ont leurs propres tables).
  Map<String, Object?> toMap() => {
        'hoursPerDay': hoursPerDay,
        'minutesPerHour': minutesPerHour,
        'weekRestarts': weekRestarts ? 1 : 0,
        'hasWeekNames': hasWeekNames ? 1 : 0,
        'leapEvery': leapRule?.every,
        'leapExcept': leapRule?.except,
        'leapUnless': leapRule?.unless,
        'nameBeforeYearOne': nameBeforeYearOne,
      };
}

/// Un jour de la semaine.
class CalendarWeekday {
  String name;

  CalendarWeekday(this.name);
}

/// Un mois, ou un jour hors mois (une fête entre deux mois) : les deux se
/// suivent dans la même liste.
class CalendarMonth {
  /// Identifiant du mois dans son calendrier. Il ne change jamais, même si
  /// on renomme ou déplace le mois : les dates s'en servent (voir
  /// CalendarDate).
  final int id;

  String name;

  /// Nombre de jours (toujours 1 pour un jour hors mois).
  int days;

  /// true : un vrai mois ; false : un jour hors mois.
  final bool isMonth;

  /// Jour hors mois : est-ce aussi un jour de la semaine (lundi…) ? Sinon,
  /// la semaine reprend après lui comme s'il n'existait pas.
  /// (Toujours true pour un vrai mois.)
  bool hasWeekday;

  /// Le mois qui reçoit le jour en plus des années bissextiles (un seul
  /// par calendrier).
  bool hasLeapDay;

  /// Couleur du mois (ARGB en entier) : son nom, et le fond des noms des
  /// jours et des semaines. null = doré (voir MonthLook).
  int? color;

  /// Chemin de l'image affichée à gauche du mois (null = aucune).
  String? imagePath;

  /// Sans [id] : un nouveau mois, qui reçoit un identifiant jamais utilisé
  /// (l'heure qu'il est, en millionièmes de seconde).
  CalendarMonth({
    int? id,
    required this.name,
    required this.days,
    this.isMonth = true,
    this.hasWeekday = true,
    this.hasLeapDay = false,
    this.color,
    this.imagePath,
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch;
}

/// Une date d'un calendrier : l'année (0 = l'an 1 avant, voir CalendarMath),
/// l'identifiant du mois et le jour (à partir de 1).
typedef CalendarDate = ({int year, int monthId, int day});

/// Règle des années bissextiles : tous les [every] ans, sauf tous les
/// [except] ans (null = pas d'exception), mais quand même tous les
/// [unless] ans (null = jamais). Vrai monde : 4, 100, 400.
typedef LeapRule = ({int every, int? except, int? unless});

/// Une ère : son nom et l'année où elle commence. Les années continuent
/// d'une ère à l'autre (« an 512, 2e Âge »).
class CalendarEra {
  String name;
  int startYear;

  CalendarEra({required this.name, required this.startYear});
}

/// Une saison : elle commence chaque année à la même date, et dure jusqu'au
/// début de la suivante.
class CalendarSeason {
  String name;

  /// Couleur du trait sur ses jours (ARGB en entier).
  int color;

  /// Le mois où elle commence (CalendarMonth.id), et le jour (à partir de
  /// 1). Si le mois est plus court que ça, elle commence son dernier jour.
  int monthId;
  int day;

  /// L'entrée de dictionnaire qui la décrit (null = aucune).
  String? wordId;

  CalendarSeason({
    required this.name,
    required this.color,
    required this.monthId,
    this.day = 1,
    this.wordId,
  });

  /// Les couleurs données tour à tour aux nouvelles saisons (vert, jaune,
  /// orange, bleu) ; on les change ensuite.
  static const List<int> defaultColors = [0xFF66BB6A, 0xFFFFCA28, 0xFFEF6C00, 0xFF64B5F6];
}


//////////////////////////////////////////////////////
//                     LIMITES                      //
//////////////////////////////////////////////////////

/// Les plus grands nombres acceptés : au-delà, un calendrier ne serait
/// plus lisible (et l'appli ralentirait).
class CalendarLimits {
  CalendarLimits._();

  static const int hoursPerDay = 100;
  static const int minutesPerHour = 1000;
  static const int weekdays = 30;
  static const int months = 100; // jours hors mois compris
  static const int daysPerYear = 10000;
  static const int year = 99999;
  static const int seasons = 30;

  /// Semaines qu'on peut nommer (les suivantes restent « Semaine 101 »…).
  static const int weekNames = 100;
}


//////////////////////////////////////////////////////
//               OPTIONS DE CRÉATION                //
//////////////////////////////////////////////////////

/// Ce qu'on remplit dans la fenêtre « Nouveau calendrier » (voir
/// CreateCalendarDialog). [daysPerYear] est toujours en jours, même si
/// l'année a été saisie en semaines.
typedef CalendarDraft = ({
  String name,
  int hoursPerDay,
  int minutesPerHour,
  int daysPerWeek,
  int monthsPerYear,
  int daysPerYear,
});

/// Les réglages du vrai monde (valeurs de départ d'un nouveau calendrier),
/// et les calculs qui en découlent.
class CalendarDefaults {
  CalendarDefaults._();

  static const int hoursPerDay = 24;
  static const int minutesPerHour = 60;
  static const int daysPerYear = 365;

  static const List<String> weekdayNames = [
    'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche',
  ];

  static const List<String> monthNames = [
    'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin',
    'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre',
  ];

  /// Durée des vrais mois, dans le même ordre.
  static const List<int> monthLengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

  /// Année de 12 mois et 365 jours : ce sont les vrais mois.
  static bool hasRealMonths(int count, int days) =>
      count == monthNames.length && days == daysPerYear;

  /// La durée de chacun des [count] mois d'une année de [days] jours :
  /// - 12 mois et 365 jours : les vrais mois (31, 28, 31…) ;
  /// - sinon, des mois aussi égaux que possible. Les jours en trop vont
  ///   aux premiers mois : 10 mois et 304 jours → 4 mois de 31 jours, puis
  ///   6 mois de 30.
  static List<int> monthLengthsFor(int count, int days) {
    if (hasRealMonths(count, days)) return monthLengths;
    final int base = days ~/ count;     // jours de chaque mois
    final int remaining = days % count; // jours en trop
    return [for (int i = 0; i < count; i++) i < remaining ? base + 1 : base];
  }

  /// Les réglages d'un nouveau calendrier, d'après les options [draft].
  /// Noms : les vrais s'il y a 7 jours / 12 mois, sinon « Jour 1 »,
  /// « Mois 1 »…
  /// Si RIEN n'a été changé (vrai monde), le calendrier a aussi les vraies
  /// années bissextiles et les ères av. / apr. J.-C.
  static CalendarSettings settingsFor(CalendarDraft draft) {
    final int weekdayCount = draft.daysPerWeek;
    final int monthCount = draft.monthsPerYear;
    final List<int> lengths = monthLengthsFor(monthCount, draft.daysPerYear);

    final CalendarSettings settings = CalendarSettings(
      hoursPerDay: draft.hoursPerDay,
      minutesPerHour: draft.minutesPerHour,
      weekdays: [
        for (int i = 0; i < weekdayCount; i++)
          CalendarWeekday(
              weekdayCount == weekdayNames.length ? weekdayNames[i] : 'Jour ${i + 1}'),
      ],
      months: [
        for (int i = 0; i < monthCount; i++)
          CalendarMonth(
            id: i + 1,
            name: monthCount == monthNames.length ? monthNames[i] : 'Mois ${i + 1}',
            days: lengths[i],
          ),
      ],
    );

    final bool isRealWorld = draft.hoursPerDay == hoursPerDay &&
        draft.minutesPerHour == minutesPerHour &&
        weekdayCount == weekdayNames.length &&
        hasRealMonths(monthCount, draft.daysPerYear);
    if (isRealWorld) {
      settings.leapRule = (every: 4, except: 100, unless: 400);
      settings.months[1].hasLeapDay = true; // février
      settings.nameBeforeYearOne = 'av. J.-C.';
      settings.eras.add(CalendarEra(name: 'apr. J.-C.', startYear: 1));
    }
    return settings;
  }
}
