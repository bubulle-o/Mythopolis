import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/models/calendar_link.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/utils/internal_links.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';


//////////////////////////////////////////////////////
//            ÉVÈNEMENT, EN LECTURE                 //
//////////////////////////////////////////////////////

/// Ce qu'on a choisi dans la fenêtre d'un évènement.
enum EventAction { edit, delete }

/// Un évènement en lecture : ses dates, sa répétition, son lieu, ses participants, sa
/// description, ses images et ses liens (seulement ce qui est rempli). Un
/// clic sur un objet l'ouvre, un clic sur une image l'agrandit.
class EventReadDialog extends StatefulWidget {
  final EventSpan span;
  final CalendarMath calendarMath;

  /// L'évènement vient d'un calendrier associé : lequel (null : non). On
  /// montre son nom et la date chez lui ; pour le modifier, il faut ouvrir
  /// ce calendrier.
  final RelatedCalendar? origin;

  const EventReadDialog({
    super.key,
    required this.span,
    required this.calendarMath,
    this.origin,
  });

  /// Ouvre la fenêtre. Retourne le bouton cliqué (null : juste fermée).
  static Future<EventAction?> show(
    BuildContext context, {
    required EventSpan span,
    required CalendarMath calendarMath,
    RelatedCalendar? origin,
  }) =>
      showDialog<EventAction>(
        context: context,
        builder: (context) =>
            EventReadDialog(span: span, calendarMath: calendarMath, origin: origin),
      );

  @override
  State<EventReadDialog> createState() => _EventReadDialogState();
}

class _EventReadDialogState extends State<EventReadDialog> {
  /// La description, en lecture seule (null : il n'y en a pas).
  QuillController? _description;

  /// Les objets de l'appli, par ID (vide : pas encore lus).
  Map<String, ObjectNode> _objects = {};

  @override
  void initState() {
    super.initState();
    final String description = widget.span.event.description;
    if (description.isNotEmpty) {
      _description = QuillController(
        document: Document.fromJson(jsonDecode(description)),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: true,
      );
    }
    loadObjectTree(context).then((tree) {
      if (mounted) setState(() => _objects = {for (final node in tree) node.id: node});
    });
  }

  @override
  void dispose() {
    _description?.dispose();
    super.dispose();
  }

  /// « 30 Cancer, an 3, 8 h », puis « → 2 Lion, an 3, 10 h » s'il finit un
  /// autre jour (le même jour : « 8 h – 10 h » suffit).
  String _dates(EventSpan span, CalendarMath calendarMath) {
    final String first = calendarMath.dateLabel(span.firstDay);
    final String last = calendarMath.dateLabel(span.lastDay);
    // Naissance, mort : juste le jour, jamais l'heure, même vu d'un calendrier
    // associé (minuit sert seulement à trouver quel jour c'est là-bas)
    if (span.event.isBirth) return first;
    final bool oneDay = span.firstDay == span.lastDay;
    // Des jours entiers : pas d'heures. (Un jour entier d'un calendrier
    // associé peut commencer ici en pleine journée.)
    if (span.event.isAllDay && span.from == 0 && span.to == calendarMath.minutesPerDay) {
      return oneDay ? first : '$first\n→ $last';
    }
    final String from = calendarMath.timeLabel(span.from);
    final String to = calendarMath.timeLabel(span.to);
    return oneDay ? '$first, $from – $to' : '$first, $from\n→ $last, $to';
  }

  /// « Naissance : 3 Janvier, an 3 », puis « Mort : … » s'il y en a une,
  /// aux dates de [calendarMath].
  String _lifeDates(EventLife life, CalendarMath calendarMath) {
    final EventSpan? death = life.death;
    return 'Naissance : ${_dates(life.birth, calendarMath)}'
        '${death == null ? '' : '\nMort : ${_dates(death, calendarMath)}'}';
  }

  @override
  Widget build(BuildContext context) {
    final CalendarEvent event = widget.span.event;
    final CalendarMath calendarMath = widget.calendarMath;
    final Size screen = MediaQuery.sizeOf(context);
    final String? placeTarget = event.placeTarget;
    final RelatedCalendar? origin = widget.origin;
    return FramedDialog(
      title: Text(widget.span.title),
      content: SizedBox(
        width: math.min(480, screen.width * 0.9),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screen.height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Son icône, ou un rond de sa couleur
                _buildLine(
                  event.icon == null
                      ? Icon(Icons.circle, size: 18, color: Color(event.color))
                      : EventIcon(design: event.icon!, color: event.color, size: 18),
                  Text(_dates(widget.span, calendarMath)),
                ),
                // Naissance : ses deux dates, et la fiche de la personne
                if (event.isBirth)
                  _buildLine(
                    const Icon(Icons.cake_outlined, size: 18),
                    Text(_lifeDates(
                      origin?.lifeOf(event, calendarMath) ?? calendarMath.lifeOf(event),
                      calendarMath,
                    )),
                  ),
                if (event.birthTarget case final String target)
                  _buildLine(const Icon(Icons.person_outline, size: 18), _buildPills([target])),
                // Son calendrier, et ses dates là-bas
                if (origin != null)
                  _buildLine(
                    const Icon(Icons.calendar_month, size: 18),
                    Text('${origin.calendar.name}\n'
                        '${event.isBirth ? _lifeDates(origin.calendarMath.lifeOf(event), origin.calendarMath) : _dates(widget.span.original!, origin.calendarMath)}'),
                  ),
                if (!event.isBirth)
                  _buildLine(
                    const Icon(Icons.repeat, size: 18),
                    Text((origin?.calendarMath ?? calendarMath).repeatLabel(event)),
                  ),
                if (event.place.isNotEmpty)
                  _buildLine(
                    const Icon(Icons.place_outlined, size: 18),
                    // Souligné et cliquable s'il est relié à un objet
                    InkWell(
                      onTap: placeTarget == null ? null : () => openObject(context, placeTarget),
                      child: Text(
                        event.place,
                        style: TextStyle(
                          decoration: placeTarget == null ? null : TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                if (event.participants.isNotEmpty || event.writtenParticipants.isNotEmpty)
                  _buildLine(const Icon(Icons.people_outline, size: 18),
                      _buildPills(event.participants, texts: event.writtenParticipants)),
                if (event.links.isNotEmpty)
                  _buildLine(const Icon(Icons.link, size: 18), _buildPills(event.links)),
                if (_description case final QuillController description)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: QuillEditor.basic(
                      controller: description,
                      config: QuillEditorConfig(
                        scrollable: false, // c'est la fenêtre qui défile
                        showCursor: false,
                        // Couleurs texturées (doré, marbres) du texte
                        customStyleBuilder: textTextureStyle,
                        onLaunchUrl: (url) => openLink(context, url),
                      ),
                    ),
                  ),
                if (event.images.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final String path in event.images) _buildImage(path)],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        // (Un évènement du tutoriel ne se modifie pas)
        if (origin == null && !isTutorialId(event.id)) ...[
          TextButton(
            onPressed: () => Navigator.pop(context, EventAction.delete),
            child: const Text('Supprimer'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, EventAction.edit),
            child: const Text('Modifier'),
          ),
        ],
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  /// Une ligne : une icône, puis son contenu.
  Widget _buildLine(Widget icon, Widget content) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [icon, const SizedBox(width: 10), Expanded(child: content)],
        ),
      );

  /// Les objets [ids], en pastilles cliquables, puis les simples [texts].
  Widget _buildPills(List<String> ids, {List<String> texts = const []}) => Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final String id in ids)
            if (_objects[id] case final ObjectNode node)
              ObjectPill(node: node, onTap: () => openObject(context, id)),
          for (final String text in texts) ObjectPill.text(text),
        ],
      );

  /// Une image en petit ; un clic la montre en grand (on peut zoomer).
  Widget _buildImage(String path) {
    return InkWell(
      onTap: () => showDialog(
        context: context,
        builder: (dialogContext) => Dialog(
          child: InteractiveViewer(
            child: Image.file(File(path), errorBuilder: imageNotFoundBuilder),
          ),
        ),
      ),
      child: Image.file(
        File(path),
        height: 120,
        cacheHeight: 240, // décodée petite : moins de mémoire
        errorBuilder: (_, _, _) => const ImageNotFound(width: 120, height: 120),
      ),
    );
  }
}
