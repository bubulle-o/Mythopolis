import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/timeline_drawing.dart';
import 'package:mythopolis/screens/widgets/timeline_to_place.dart';
import 'package:mythopolis/services/timeline_drawing_service.dart';


//////////////////////////////////////////////////////
//            ONGLET « FRISE » D'UNE SCÈNE          //
//////////////////////////////////////////////////////

/// La frise de [scene], centrée sur elle (voir TimelineDrawing). Sur
/// plusieurs frises : une à la fois, leurs noms en haut pour changer.
/// À lire seulement : la date et les positions se changent dans l'encadré de
/// l'onglet « Scène ».
class SceneTimelineTab extends StatefulWidget {
  final Scene scene;

  /// Les frises de la scène. Une nouvelle liste (même égale) : le dessin est
  /// relu.
  final List<Timeline> timelines;

  /// Enregistre ce qu'on vient d'écrire (le résumé est sur le dessin).
  final Future<void> Function() onSave;

  /// Un clic sur une autre scène.
  final ValueChanged<Scene> onOpen;

  /// Le bouton « Changer de frises » (null : pas de bouton).
  final VoidCallback? onChangeTimelines;

  const SceneTimelineTab({
    super.key,
    required this.scene,
    required this.timelines,
    required this.onSave,
    required this.onOpen,
    required this.onChangeTimelines,
  });

  @override
  State<SceneTimelineTab> createState() => _SceneTimelineTabState();
}

class _SceneTimelineTabState extends State<SceneTimelineTab> {
  /// La frise choisie en haut (null, ou enlevée depuis : la première).
  String? _chosenId;

  /// Ce qu'on dessine, et la frise à qui c'est (null = pas encore lu).
  ({Timeline timeline, TimelineContent content})? _shown;

  /// Compte les lectures : seule la dernière est gardée.
  int _loads = 0;

  /// Espacement régulier, choisi avec le bouton.
  bool _isRegular = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SceneTimelineTab old) {
    super.didUpdateWidget(old);
    if (!identical(old.timelines, widget.timelines)) _load();
  }

  Future<void> _load() async {
    final int load = ++_loads;
    await widget.onSave();
    if (!mounted || load != _loads || widget.timelines.isEmpty) return;
    final Timeline timeline = widget.timelines
            .where((timeline) => timeline.id == _chosenId)
            .firstOrNull ??
        widget.timelines.first;
    final TimelineContent content = await TimelineDrawingService().loadOne(timeline);
    if (!mounted || load != _loads) return;
    setState(() => _shown = (timeline: timeline, content: content));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.timelines.isEmpty) return _buildNoTimeline();
    final shown = _shown;
    if (shown == null) return const SizedBox.shrink(); // lecture en cours

    final (:timeline, :content) = shown;
    final toPlace = content.order.toPlace;
    return Column(
      children: [
        _buildBar(timeline),
        Expanded(
          child: TimelineDrawing(
            // Une autre frise : un nouveau dessin, centré sur la scène
            key: ValueKey(timeline.id),
            order: content.order,
            calendarMath: content.calendarMath,
            // Sans calendrier : toujours régulier
            isRegular: _isRegular || timeline.parentCalendar == null,
            onOpen: widget.onOpen,
            currentId: widget.scene.id,
          ),
        ),
        if (toPlace.isNotEmpty)
          TimelineToPlace(
              scenes: toPlace, onOpen: widget.onOpen, currentId: widget.scene.id),
      ],
    );
  }

  /// En haut : le nom des frises (en doré, celle qu'on voit) et, à droite, le
  /// bouton d'espacement (seulement avec un calendrier).
  Widget _buildBar(Timeline shown) {
    return Container(
      color: Colors.black38,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 12,
              children: [
                for (final Timeline timeline in widget.timelines)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: timeline.id == shown.id ? Colors.amber : Colors.white,
                    ),
                    icon: IconColorDot(
                        color: TimelineDrawingService.colorOf(timeline), size: 16),
                    label: Text(timeline.name),
                    onPressed: () {
                      _chosenId = timeline.id;
                      _load();
                    },
                  ),
              ],
            ),
          ),
          if (shown.parentCalendar != null)
            IconButton(
              icon: Icon(_isRegular ? Icons.schedule : Icons.view_week_outlined),
              tooltip: _isRegular ? 'Espacer selon le vrai temps' : 'Espacer régulièrement',
              onPressed: () => setState(() => _isRegular = !_isRegular),
            ),
        ],
      ),
    );
  }

  Widget _buildNoTimeline() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            const Text("Cette scène n'est sur aucune frise."),
            if (widget.onChangeTimelines != null)
              TextButton.icon(
                onPressed: widget.onChangeTimelines,
                icon: const SmallIcon(timelineIcon),
                label: const Text('Changer de frises'),
              ),
          ],
        ),
      );
}
