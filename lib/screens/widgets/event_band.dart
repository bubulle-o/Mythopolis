import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar_event.dart';


//////////////////////////////////////////////////////
//             BANDE D'UN ÉVÈNEMENT                 //
//////////////////////////////////////////////////////

/// La petite bande d'un évènement : sa couleur, et son nom (blanc ou noir
/// selon la couleur). Un clic appelle [onTap].
///
/// Un évènement de plusieurs jours a une seule bande par semaine. Ses bouts
/// sont ronds là où il commence ([isStart]) et finit ([isEnd]) vraiment ;
/// droits s'il continue la semaine d'avant ou d'après.
class EventBand extends StatelessWidget {
  /// Hauteur de la bande, espace du dessous compris.
  static const double height = 22;

  final CalendarEvent event;
  final VoidCallback onTap;
  final bool isStart;
  final bool isEnd;

  const EventBand({
    super.key,
    required this.event,
    required this.onTap,
    this.isStart = true,
    this.isEnd = true,
  });

  /// La couleur d'un texte lisible sur [color].
  static Color textOn(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : Colors.black;

  @override
  Widget build(BuildContext context) {
    final Color color = Color(event.color);
    final BorderRadius corners = BorderRadius.horizontal(
      left: isStart ? const Radius.circular(4) : Radius.zero,
      right: isEnd ? const Radius.circular(4) : Radius.zero,
    );
    return Container(
      height: height,
      // Un bout rond ne touche pas le bord de sa case
      padding: EdgeInsets.fromLTRB(isStart ? 2 : 0, 0, isEnd ? 2 : 0, 2),
      child: Material(
        color: color,
        borderRadius: corners,
        child: InkWell(
          onTap: onTap,
          borderRadius: corners,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                event.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: textOn(color), fontSize: 13, height: 1.1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
