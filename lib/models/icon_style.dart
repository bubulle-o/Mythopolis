/// Apparence de l'icône d'un objet (dossier, fiche, carte, template) :
/// - [design] : le nom du design (ex. « default », « sun »), c'est-à-dire
///   la partie du nom des images entre le type et le numéro de couche
///   (folder_default_1.png → « default ») ;
/// - [colors] : la couleur de chaque couche coloriable (ARGB en entier),
///   de la couche du FOND (la 1re) à celle de DEVANT (la dernière).
///
/// Une liste de couleurs trop courte (ex. vide) n'est pas une erreur : les
/// couches sans couleur prennent un dégradé de gris (voir object_icons).
class IconStyle {
  final String design;
  final List<int> colors;

  const IconStyle(this.design, this.colors);


  //////////////////////////////////////////////////////
  //              ENREGISTREMENT EN BASE              //
  //////////////////////////////////////////////////////

  /// Couleurs → texte pour la base, séparées par des virgules
  /// (ex. « 4294967295,4282400832 »).
  static String encodeColors(List<int> colors) => colors.join(',');

  /// Texte de la base → couleurs. Texte absent ou vide → liste vide.
  /// (Un morceau illisible est ignoré.)
  static List<int> decodeColors(Object? text) {
    if (text is! String || text.isEmpty) return const [];
    return text.split(',').map(int.tryParse).whereType<int>().toList();
  }
}
