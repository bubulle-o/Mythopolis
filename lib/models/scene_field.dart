import 'package:mythopolis/utils/enum.dart';

// ── LIGNE PERSONNALISÉE ── (de l'encadré d'une scène)

/// Une ligne ajoutée à l'encadré d'une scène : « Météo : Orage ». Son nom,
/// son type (voir [types]) et sa valeur.
///
/// Elle se place où l'on veut dans l'encadré, même entre deux lignes de
/// base : voir [slot].
/// En base : table `sceneFields` (supprimée avec sa scène).
class SceneField {
  /// null : pas encore enregistrée.
  final int? id;

  final String name;
  final RubricFieldType type;

  /// Ce qui est rempli (null = vide), écrit selon le type :
  /// - texte, nombre, jauge (x) : tel quel ;
  /// - photo : le chemin du fichier ;
  /// - date : « année;mois;jour » (voir RubricDateService).
  final String? value;

  /// Nombre : son unité (null = aucune).
  final String? unit;

  /// Jauge : son maximum.
  final int gaugeMax;

  /// Date : le calendrier où elle est écrite (null : il a été supprimé).
  final String? calendarId;

  /// Combien de lignes de base (temps, statut, position, lieu,
  /// participants) sont au-dessus d'elle : de 0 (tout en haut) à
  /// [lastSlot] (tout en bas).
  final int slot;

  /// Date : en toutes lettres. Pas en base : calculée à la lecture.
  final String? dateLabel;

  /// Les types possibles : ceux des rubriques, sauf le menu déroulant.
  static const List<RubricFieldType> types = [
    RubricFieldType.text,
    RubricFieldType.number,
    RubricFieldType.photo,
    RubricFieldType.gauge,
    RubricFieldType.date,
  ];

  static const int lastSlot = 5;
  static const int defaultGaugeMax = 10;
  static const int maxGaugeMax = 999999;

  const SceneField({
    this.id,
    required this.name,
    required this.type,
    this.value,
    this.unit,
    this.gaugeMax = defaultGaugeMax,
    this.calendarId,
    this.slot = lastSlot,
    this.dateLabel,
  });

  /// La valeur en toutes lettres : « Orage », « 12 km », « 7/10 »,
  /// « 3 Janvier, an 3 ». null : vide (ou une photo).
  String? get label => switch (type) {
        _ when value == null => null,
        RubricFieldType.photo => null,
        RubricFieldType.date => dateLabel,
        RubricFieldType.gauge => '$value/$gaugeMax',
        RubricFieldType.number => unit == null ? value : '$value $unit',
        _ => value,
      };

  /// Ligne de la table sceneFields → ligne de l'encadré.
  factory SceneField.fromMap(Map<String, Object?> map, {String? dateLabel}) => SceneField(
        id: map['id'] as int,
        name: map['name'] as String,
        type: RubricFieldType.values.byName(map['type'] as String),
        value: map['value'] as String?,
        unit: map['unit'] as String?,
        gaugeMax: map['gaugeMax'] as int,
        calendarId: map['calendarId'] as String?,
        slot: map['slot'] as int,
        dateLabel: dateLabel,
      );

  /// Ses réglages, pour la table : sans sa valeur ni sa place.
  Map<String, Object?> settingsToMap() => {
        'name': name,
        'type': type.name,
        'unit': unit,
        'gaugeMax': gaugeMax,
        'calendarId': calendarId,
      };
}
