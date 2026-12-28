import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/graphism_manager.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/rating.dart';
import 'package:mythopolis/models/rating_zone.dart';
import 'package:mythopolis/screens/widgets/rating_zone_widget.dart';
import 'package:mythopolis/services/rating_service.dart';
import 'package:mythopolis/utils/rating_images.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Menu de choix d'une jauge, en deux étapes :
/// 1. le TYPE (aperçu vide + plein + nom), ou « + » (nouvelle jauge) ;
/// 2. la COULEUR (sautée s'il n'y en a qu'une, ex. jauge personnalisée).
/// Le jaune est la couleur par défaut : aperçu du type et premier choix.
/// Retourne l'ID de la jauge choisie (Rating.id), ou null si annulé.
class RatingPickerDialog extends StatefulWidget {
  const RatingPickerDialog({super.key});

  static Future<String?> show(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (context) => const RatingPickerDialog(),
    );
  }

  @override
  State<RatingPickerDialog> createState() => _RatingPickerDialogState();
}

class _RatingPickerDialogState extends State<RatingPickerDialog> {

  // Toutes les jauges, regroupées par type : { "rond": [jaune, rouge…] }
  late final Future<Map<String, List<Rating>>> _ratingsByType = _loadRatings();

  // Type choisi à l'étape 1 (null = on est à l'étape 1)
  String? _selectedType;


  //////////////////////////////////////////////////////
  //                   CHARGEMENT                     //
  //////////////////////////////////////////////////////

  /// Charge les jauges et les regroupe par type, jaune en premier.
  Future<Map<String, List<Rating>>> _loadRatings() async {
    final List<Rating> ratings = await RatingService().getAllRatings();
    final Map<String, List<Rating>> byType = {};
    for (final Rating rating in ratings) {
      byType.putIfAbsent(rating.name, () => []).add(rating);
    }
    for (final List<Rating> colors in byType.values) {
      colors.sort((a, b) {
        // La couleur par défaut d'abord, puis ordre alphabétique
        if (a.color == RatingService.defaultColor) return -1;
        if (b.color == RatingService.defaultColor) return 1;
        return (a.color ?? '').compareTo(b.color ?? '');
      });
    }
    return byType;
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    final String? type = _selectedType;

    return FramedDialog(
      title: Row(
        children: [
          // Étape 2 : flèche pour revenir au choix du type
          if (type != null)
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() => _selectedType = null),
            ),
          Text(type == null ? 'Choisir une jauge' : 'Couleur : $type'),
        ],
      ),
      content: SizedBox(
        width: 520,
        height: 420,
        child: FutureBuilder<Map<String, List<Rating>>>(
          future: _ratingsByType,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Erreur : ${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final byType = snapshot.data!;
            return type == null
                ? _buildTypeGrid(byType)
                : _buildColorGrid(byType[type] ?? []);
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    );
  }

  /// Étape 1 : la case « + » (nouvelle jauge), puis un aperçu par type
  /// (couleurs par défaut, vide + plein).
  Widget _buildTypeGrid(Map<String, List<Rating>> byType) {
    final List<String> types = byType.keys.toList();

    return _grid(
      itemCount: types.length + 1,
      itemBuilder: (index) {
        // 1re case : « + »
        if (index == 0) {
          return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _createCustomRating,
              child: const Center(child: Icon(Icons.add, size: 40)),
            ),
          );
        }
        final String type = types[index - 1];
        final List<Rating> colors = byType[type]!;
        return _RatingTile(
          rating: colors.first, // jaune si disponible (tri plus haut)
          label: type,
          showEmpty: true,
          onTap: () {
            // Une seule couleur : pas d'étape 2
            if (colors.length == 1) {
              Navigator.pop(context, colors.first.id);
            } else {
              setState(() => _selectedType = type);
            }
          },
        );
      },
    );
  }

  /// Étape 2 : une case par couleur du type choisi.
  Widget _buildColorGrid(List<Rating> colors) {
    return _grid(
      itemCount: colors.length,
      itemBuilder: (index) {
        final Rating rating = colors[index];
        return _RatingTile(
          rating: rating,
          label: rating.color ?? (rating.isTintable ? 'à colorier' : rating.name),
          showEmpty: false,
          onTap: () => Navigator.pop(context, rating.id),
        );
      },
    );
  }

  /// Grille commune aux deux étapes.
  Widget _grid({required int itemCount, required Widget Function(int) itemBuilder}) {
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 130,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.9,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) => itemBuilder(index),
    );
  }

  /// « + » : crée une jauge (voir showRatingCreator) et la choisit.
  Future<void> _createCustomRating() async {
    final String? id = await showRatingCreator(context);
    if (id != null && mounted) Navigator.pop(context, id);
  }
}


//////////////////////////////////////////////////////
//                CASE D'UNE JAUGE                  //
//////////////////////////////////////////////////////

/// Case cliquable : image vide si [showEmpty], image pleine, et un nom.
class _RatingTile extends StatelessWidget {
  final Rating rating;
  final String label;
  final bool showEmpty;
  final VoidCallback onTap;

  const _RatingTile({
    required this.rating,
    required this.label,
    required this.showEmpty,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Expanded(
                child: FutureBuilder<RatingImages>(
                  future: RatingImages.load(rating.id),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const SizedBox.shrink();
                    final images = snapshot.data!;
                    // Jauge à colorier : aperçu avec les couleurs par défaut
                    Widget icon(bool filled) => RatingIcon(
                          images: images,
                          filled: filled,
                          fillColor: const Color(RatingZone.defaultFillColor),
                          outlineColor: const Color(RatingZone.defaultOutlineColor),
                          emptyColor: const Color(RatingZone.defaultEmptyColor),
                          fit: BoxFit.contain,
                        );
                    // L'icône vide, puis la pleine (fond + contour
                    // superposés, voir RatingIcon)
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (showEmpty) ...[
                          Flexible(child: icon(false)),
                          const SizedBox(width: 4),
                        ],
                        Flexible(child: icon(true)),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}

