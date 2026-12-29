import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/utils/icon_textures.dart';


//////////////////////////////////////////////////////
//             BANDE D'UN ÉVÈNEMENT                 //
//////////////////////////////////////////////////////

/// La petite bande d'un évènement : sa couleur, et son nom (blanc ou noir
/// selon la couleur), précédé de son icône s'il en a une. Un clic appelle
/// [onTap].
///
/// Un évènement de plusieurs jours a une seule bande par semaine. Ses bouts
/// sont ronds là où il commence ([isStart]) et finit ([isEnd]) vraiment ;
/// droits s'il continue la semaine d'avant ou d'après.
class EventBand extends StatelessWidget {
  /// Hauteur de la bande, espace du dessous compris.
  static const double height = 22;

  final EventSpan span;
  final VoidCallback onTap;
  final bool isStart;
  final bool isEnd;

  const EventBand({
    super.key,
    required this.span,
    required this.onTap,
    this.isStart = true,
    this.isEnd = true,
  });

  /// La couleur unie de [color] : une scène peut avoir une texture (doré,
  /// marbre) au lieu d'une couleur.
  static Color plainOf(int color) => Color(IconTextures.of(color)?.plain ?? color);

  /// [child] posé sur la texture de [color] ; une vraie couleur : juste
  /// [child] (c'est le Material autour qui est coloré).
  static Widget withTexture(int color, Widget child) {
    final IconTexture? texture = IconTextures.of(color);
    if (texture == null) return child;
    return Ink(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: ResizeImage(AssetImage(texture.asset), width: 512),
          fit: BoxFit.cover,
        ),
      ),
      child: child,
    );
  }

  /// La couleur d'un texte lisible sur [color].
  static Color textOn(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : Colors.black;

  @override
  Widget build(BuildContext context) {
    final CalendarEvent event = span.event;
    final Color color = plainOf(event.color);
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
        clipBehavior: Clip.antiAlias, // la texture suit les bouts ronds
        child: withTexture(event.color, InkWell(
          onTap: onTap,
          borderRadius: corners,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  // Son icône, en marbre clair ou sombre : comme le nom, ce
                  // qui se voit le mieux sur la couleur de la bande
                  if (event.icon != null) ...[
                    EventIcon(
                      design: event.icon!,
                      color: textOn(color) == Colors.white
                          ? IconTextures.lightMarble.value
                          : IconTextures.darkMarble.value,
                      size: 18,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      span.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: textOn(color), fontSize: 13, height: 1.1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        )),
      ),
    );
  }
}
