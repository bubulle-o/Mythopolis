import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/icon_style.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/screens/widgets/color_choice_dialog.dart' show kNoColor;
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/utils/icon_catalog.dart';


//////////////////////////////////////////////////////
//              ICÔNE D'UN ÉVÈNEMENT                //
//////////////////////////////////////////////////////

/// L'icône d'un évènement ou d'une scène : un des dessins de pins des cartes
/// ([design]). Toutes ses parties coloriables prennent la couleur [color] ;
/// les autres gardent leurs propres couleurs.
class EventIcon extends StatelessWidget {
  final String design;
  final int color;
  final double size;

  const EventIcon({super.key, required this.design, required this.color, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final int count = IconCatalog.colorCount(ObjectKind.pin, design);
    return ObjectIcon(
      kind: ObjectKind.pin,
      style: IconStyle(design, [
        // Le fond des pins est caché : de la même couleur que le dessin, il
        // le rendrait illisible
        for (int i = 0; i < count; i++)
          IconCatalog.canBeTransparent(ObjectKind.pin, design, i) ? kNoColor.toARGB32() : color,
      ]),
      size: size,
    );
  }
}


//////////////////////////////////////////////////////
//             FENÊTRE CHOIX DE L'ICÔNE             //
//////////////////////////////////////////////////////

/// La même fenêtre, pour l'icône de [scene].
Future<({String? icon})?> showSceneIconPicker(BuildContext context, Scene scene) =>
    showEventIconPicker(
      context,
      current: scene.icon,
      color: scene.color ?? Colors.white.toARGB32(),
      title: 'Icône de la scène',
      help: "Dans les calendriers, elle a la couleur de la scène (blanche sans couleur). "
          "Sur la frise, elle est en blanc, si la scène n'a pas d'image.",
    );

/// Fenêtre avec « Aucune » puis tous les dessins de pins, dans la couleur
/// [color] ; l'icône actuelle [current] est encadrée. [title] et [help] : le
/// titre, et à quoi elle sert (au départ, pour un évènement).
/// Retourne le choix (icon = null pour « Aucune »), ou null si annulé.
Future<({String? icon})?> showEventIconPicker(
  BuildContext context, {
  required String? current,
  required int color,
  String title = "Icône de l'évènement",
  String help = "Elle remplace le nom dans le calendrier, si l'évènement "
      "ne dure qu'un jour. Sur plusieurs jours, elle est devant le nom.",
}) {
  return showDialog<({String? icon})>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: Text(title),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(help),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final String? design in [null, ...IconCatalog.designs(ObjectKind.pin)])
                    Tooltip(
                      message: design == null ? 'Aucune' : IconCatalog.label(design),
                      child: InkWell(
                        onTap: () => Navigator.pop(dialogContext, (icon: design)),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          width: 60,
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: design == current
                                  ? MenuLook.accent(dialogContext)
                                  : MenuLook.theme(dialogContext).dividerColor,
                              width: design == current ? 3 : 1,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: design == null
                              ? const Icon(Icons.block, size: 28)
                              : EventIcon(design: design, color: color, size: 44),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Annuler'),
        ),
      ],
    ),
  );
}
