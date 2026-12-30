import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/screens/widgets/framed_page.dart';
import 'package:mythopolis/utils/sorting.dart';


//////////////////////////////////////////////////////
//             RÉSULTATS D'UNE RECHERCHE            //
//////////////////////////////////////////////////////

/// Les résultats d'une recherche (accueil et dossiers), en trois parties :
/// 1. « Noms » : trouvés par leur nom ;
/// 2. « Étiquettes » : trouvés par une étiquette ;
/// 3. « Dans les textes » : trouvés dans un de leurs textes, avec un extrait.
/// Un objet n'est montré qu'une fois, dans la première partie qui convient.
/// Une partie vide n'a pas de titre.
class SearchResultsGrid extends StatelessWidget {
  /// Les objets trouvés, déjà triés.
  final List<Object> results;

  final String query;

  /// Étiquettes de chaque objet : ID → ses étiquettes.
  final Map<String, List<Tag>> tags;

  /// Hauteur d'une case, sans l'extrait.
  final double cellHeight;

  final Widget Function(Object item) tileBuilder;

  const SearchResultsGrid({
    super.key,
    required this.results,
    required this.query,
    required this.tags,
    required this.cellHeight,
    required this.tileBuilder,
  });

  /// Place de l'extrait sous le nom (4 petites lignes).
  static const double _excerptHeight = 68;

  @override
  Widget build(BuildContext context) {
    final List<Object> byName = [], byTag = [], byText = [];
    for (final Object item in results) {
      if (matchesSearch(nameOf(item), query)) {
        byName.add(item);
      } else if (matchingTags(tags[idOf(item)], query).isNotEmpty) {
        byTag.add(item);
      } else {
        byText.add(item);
      }
    }

    return SectionedItemGrid(sections: [
      if (byName.isNotEmpty) _section('Noms', byName, cellHeight),
      if (byTag.isNotEmpty) _section('Étiquettes', byTag, cellHeight),
      if (byText.isNotEmpty) _section('Dans les textes', byText, cellHeight + _excerptHeight),
    ]);
  }

  GridSection _section(String title, List<Object> items, double height) => (
        title: title,
        itemCount: items.length,
        cellHeight: height,
        itemBuilder: (context, index) => tileBuilder(items[index]),
      );
}
