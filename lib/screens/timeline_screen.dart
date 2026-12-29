import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/scene_screen.dart';
import 'package:mythopolis/screens/widgets/band_background.dart';
import 'package:mythopolis/screens/widgets/ornate_title.dart';
import 'package:mythopolis/screens/widgets/timeline_drawing.dart';
import 'package:mythopolis/screens/widgets/timeline_legend.dart';
import 'package:mythopolis/screens/widgets/timeline_to_place.dart';
import 'package:mythopolis/services/timeline_drawing_service.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:mythopolis/utils/timeline_order.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// L'intérieur d'une frise : son dessin (voir TimelineDrawing), et dessous
/// les scènes qui n'y sont pas. Un clic sur une scène l'ouvre.
///
/// Ou toutes les frises d'un calendrier ensemble, sur une seule flèche, avec
/// leur légende au-dessus (voir TimelineLegend).
class TimelineScreen extends StatefulWidget {
  /// La frise, ou le calendrier dont on montre les frises (l'autre est null).
  final Timeline? timeline;
  final Calendar? calendar;

  const TimelineScreen({super.key, required Timeline this.timeline}) : calendar = null;

  const TimelineScreen.ofCalendar({super.key, required Calendar this.calendar})
      : timeline = null;

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  /// Les scènes, rangées dans le temps (null = pas encore lues).
  TimelineContent? _content;

  /// Les frises de la légende (vide : une frise seule, sans légende).
  List<Timeline> _timelines = const [];

  /// Compte les lectures : si une autre a commencé entre-temps (deux clics
  /// rapides dans la légende), la plus ancienne est ignorée.
  int _loads = 0;

  bool get _hasCalendar => widget.calendar != null || widget.timeline!.parentCalendar != null;

  /// Espacement régulier ? Sans calendrier, toujours : on ne connaît pas les
  /// vraies distances.
  late bool _isRegular = !_hasCalendar;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final int load = ++_loads;
    final Calendar? calendar = widget.calendar;
    final TimelineContent content;
    List<Timeline> timelines = const [];
    if (calendar == null) {
      content = await TimelineDrawingService().loadOne(widget.timeline!);
    } else {
      timelines = await TimelineService().getTimelinesWithSides(calendar.id);
      content = await TimelineDrawingService().loadTogether(
          timelines.where((timeline) => timeline.isShown).toList(), calendar.id);
    }
    if (!mounted || load != _loads) return;
    setState(() {
      _content = content;
      _timelines = timelines;
    });
  }

  /// Ouvre [screen] ; au retour, tout est relu.
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
    if (mounted) await _load();
  }

  Future<void> _openScene(Scene scene) => _open(SceneScreen(scene: scene));

  @override
  Widget build(BuildContext context) {
    final TimelineContent? content = _content;

    // Toujours en thème sombre, comme les notes et les calendriers
    return Theme(
      data: kDarkThemeData,
      child: Scaffold(
        appBar: AppBar(
          leading: const QuietBackButton(), // retour sans infobulle
          title: OrnateTitle(widget.calendar?.name ?? widget.timeline!.name),
          flexibleSpace: const BandBackground(), // haut de l'image des bandes
          actions: [
            // Passe d'un espacement à l'autre (seulement avec un calendrier)
            if (_hasCalendar)
              IconButton(
                icon: Icon(_isRegular ? Icons.schedule : Icons.view_week_outlined),
                tooltip: _isRegular ? 'Espacer selon le vrai temps' : 'Espacer régulièrement',
                onPressed: () => setState(() => _isRegular = !_isRegular),
              ),
          ],
        ),
        body: Container(
          // Même fond que les notes, sur tout l'écran
          constraints: const BoxConstraints.expand(),
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(themedAsset('scroll_background.jpg', AppTheme.dark)),
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              repeat: ImageRepeat.repeatY,
            ),
          ),
          child: content == null ? null : _buildBody(content), // null : lecture en cours
        ),
      ),
    );
  }

  Widget _buildBody(TimelineContent content) {
    final TimelineOrder order = content.order;
    return Column(
      children: [
        if (_timelines.isNotEmpty)
          TimelineLegend(
            timelines: _timelines,
            onOpen: (timeline) => _open(TimelineScreen(timeline: timeline)),
            onShow: (timeline, isShown) async {
              await TimelineService().setShown(timeline.id, isShown: isShown);
              await _load();
            },
            onMove: (timeline, isTop) async {
              await TimelineService().setSide(timeline.id, isTop: isTop);
              await _load();
            },
          ),
        Expanded(
          child: order.stops.isEmpty && order.toPlace.isEmpty
              ? Center(child: Text(_emptyMessage))
              : TimelineDrawing(
                  order: order,
                  calendarMath: content.calendarMath,
                  isRegular: _isRegular,
                  onOpen: _openScene,
                ),
        ),
        if (order.toPlace.isNotEmpty)
          TimelineToPlace(scenes: order.toPlace, onOpen: _openScene),
      ],
    );
  }

  /// Ce qu'on écrit quand il n'y a rien à dessiner.
  String get _emptyMessage {
    if (widget.calendar == null) return "Cette frise n'a pas encore de scène.";
    if (_timelines.isEmpty) return "Ce calendrier n'a pas encore de frise.";
    return _timelines.any((timeline) => timeline.isShown)
        ? "Ces frises n'ont pas encore de scène."
        : 'Cochez une frise pour la voir.';
  }
}
