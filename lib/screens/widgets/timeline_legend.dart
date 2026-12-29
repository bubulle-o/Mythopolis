import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/services/timeline_drawing_service.dart';

/// La légende des frises vues ensemble. Pour chacune : une case pour la voir
/// ou non, sa couleur, son nom (un clic l'ouvre seule), et une flèche pour la
/// passer de l'autre côté.
class TimelineLegend extends StatelessWidget {
  final List<Timeline> timelines;
  final ValueChanged<Timeline> onOpen;

  /// La case, et la flèche : la frise, puis ce qu'elle devient.
  final void Function(Timeline timeline, bool isShown) onShow;
  final void Function(Timeline timeline, bool isTop) onMove;

  const TimelineLegend({
    super.key,
    required this.timelines,
    required this.onOpen,
    required this.onShow,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 120), // puis on défile
      color: Colors.black38,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 20,
          children: [for (final Timeline timeline in timelines) _buildTimeline(timeline)],
        ),
      ),
    );
  }

  Widget _buildTimeline(Timeline timeline) {
    final bool isTop = timeline.isTop ?? true;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: timeline.isShown,
          onChanged: (isShown) => onShow(timeline, isShown!),
        ),
        IconColorDot(color: TimelineDrawingService.colorOf(timeline), size: 16),
        Tooltip(
          message: 'Ouvrir cette frise seule',
          child: TextButton(
            onPressed: () => onOpen(timeline),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(timeline.name, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
        // La flèche montre où est la frise ; un clic l'inverse
        IconButton(
          icon: Icon(isTop ? Icons.arrow_upward : Icons.arrow_downward, size: 18),
          tooltip: isTop ? 'Passer en bas' : 'Passer en haut',
          onPressed: () => onMove(timeline, !isTop),
        ),
      ],
    );
  }
}
