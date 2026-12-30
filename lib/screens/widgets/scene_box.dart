import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/scene.dart';
import 'package:mythopolis/models/scene_field.dart';
import 'package:mythopolis/models/scene_participant.dart';
import 'package:mythopolis/models/scene_time.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/screens/widgets/event_icon.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/object_picker.dart';
import 'package:mythopolis/screens/widgets/rubric_gauge_bar.dart';
import 'package:mythopolis/screens/widgets/scene_field_editor.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/internal_links.dart';


//////////////////////////////////////////////////////
//               ENCADRÉ D'UNE SCÈNE                //
//////////////////////////////////////////////////////

// À droite de la page d'une scène :
// - SceneBox : l'encadré en lecture, dans le cadre orné (OrnateFrame) ;
// - SceneBoxEditor : le même, à remplir ;
// - SceneAppearanceEditor : « Apparence » (icône et frise), en édition, dans
//   le cadre des menus (MenuFrame).

/// Autour du contenu d'« Apparence ».
const EdgeInsets _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 14);

/// Le nom de la frise d'une [position], entre parenthèses ; rien si la scène
/// n'est que sur une frise.
String _timelineOf(ScenePlacement placement, ScenePosition position) {
  if (placement.timelines.length < 2) return '';
  final Timeline timeline =
      placement.timelines.firstWhere((timeline) => timeline.id == position.timelineId);
  return ' (${timeline.name})';
}

/// Les lignes de l'encadré, de haut en bas : chaque ligne personnalisée de
/// [fields] à sa place (voir SceneField.slot) parmi les cinq lignes de base.
/// null = une ligne de base.
List<SceneField?> _orderOf(List<SceneField> fields) => [
      for (int slot = 0; slot <= SceneField.lastSlot; slot++) ...[
        ...fields.where((field) => field.slot == slot),
        if (slot < SceneField.lastSlot) null,
      ],
    ];

/// L'encadré en lecture. Une ligne vide n'est pas montrée ; le statut l'est
/// toujours, même « ? ».
class SceneBox extends StatelessWidget {
  final Scene scene;

  /// Son temps et ses positions.
  final ScenePlacement placement;

  /// L'objet relié au lieu (null = aucun).
  final ObjectNode? placeNode;

  final List<SceneParticipant> participants;

  /// Un clic sur le nom d'un participant.
  final ValueChanged<SceneParticipant> onOpenParticipant;

  /// Les lignes personnalisées.
  final List<SceneField> fields;

  /// Avec son cadre ? (Pas dans une fenêtre, qui a déjà le sien.)
  final bool isFramed;

  const SceneBox({
    super.key,
    this.isFramed = true,
    required this.scene,
    required this.placement,
    required this.placeNode,
    required this.participants,
    required this.onOpenParticipant,
    required this.fields,
  });

  @override
  Widget build(BuildContext context) {
    // Les lignes de base, prises une par une à leur tour
    final Iterator<Widget?> baseLines = _buildBaseLines(context).iterator;
    final List<Widget?> lines = [
      for (final SceneField? field in _orderOf(fields))
        if (field != null)
          _buildField(context, field)
        else
          (baseLines..moveNext()).current,
    ];
    final Widget column = Column(spacing: 10, children: [...lines.nonNulls]);
    return isFramed ? OrnateFrame(child: column) : column;
  }

  /// Une ligne personnalisée (null : vide). Un clic sur une photo la montre
  /// en grand.
  Widget? _buildField(BuildContext context, SceneField field) {
    if (field.label case final String label) {
      return _buildLine(
        context,
        field.name,
        field.type != RubricFieldType.gauge
            ? Text(label)
            // Jauge : « 7/10 », et dessous la barre des rubriques, plus fine
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(label),
                  RubricGaugeBar(
                    value: int.tryParse(field.value!) ?? 0,
                    max: field.gaugeMax,
                    height: 14,
                  ),
                ],
              ),
      );
    }
    final String? path = field.value;
    if (field.type != RubricFieldType.photo || path == null) return null;
    return _buildLine(
      context,
      field.name,
      // Hauteur fixe : le texte autour de l'encadré ne bouge pas quand la
      // photo arrive
      SizedBox(
        height: 120,
        child: Align(
          alignment: Alignment.topLeft,
          child: InkWell(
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
              cacheHeight: 240, // décodée petite : moins de mémoire
              errorBuilder: imageNotFoundBuilder,
            ),
          ),
        ),
      ),
    );
  }

  /// Les cinq lignes de base, dans l'ordre (null : vide, pas montrée).
  List<Widget?> _buildBaseLines(BuildContext context) {
    final ObjectNode? node = placeNode;
    // Lieu relié sans texte : le nom de l'objet
    final String? place = scene.place ?? node?.name;
    final String? time = placement.label;
    return [
      time == null ? null : _buildLine(context, 'Temps', Text(time)),
      _buildLine(context, 'Statut', Text(scene.status.label)),
      placement.positions.isEmpty
          ? null
          : _buildLine(
              context,
              'Position',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  // Un clic ouvre l'autre scène
                  for (final ScenePosition position in placement.positions)
                    InkWell(
                      onTap: () => openObject(context, position.otherId),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: '${position.kind.label} : '),
                        TextSpan(
                          text: position.otherName,
                          style: const TextStyle(decoration: TextDecoration.underline),
                        ),
                        TextSpan(text: _timelineOf(placement, position)),
                      ])),
                    ),
                ],
              ),
            ),
      place == null
          ? null
          : _buildLine(
              context,
              'Lieu',
              // Souligné et cliquable s'il est relié à un objet
              InkWell(
                onTap: node == null ? null : () => openObject(context, node.id),
                child: Text(
                  place,
                  style: TextStyle(decoration: node == null ? null : TextDecoration.underline),
                ),
              ),
            ),
      participants.isEmpty
          ? null
          : _buildLine(
              context,
              'Participants',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  // Souligné et cliquable s'il a plus qu'un nom
                  for (final SceneParticipant participant in participants)
                    InkWell(
                      onTap: participant.isOnlyName
                          ? null
                          : () => onOpenParticipant(participant),
                      child: Text(
                        participant.name,
                        style: TextStyle(
                          decoration:
                              participant.isOnlyName ? null : TextDecoration.underline,
                        ),
                      ),
                    ),
                ],
              ),
            ),
    ];
  }

  /// Une ligne : son nom, en or, puis [value].
  Widget _buildLine(BuildContext context, String name, Widget value) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88, // « Participants » tient sur une ligne
            child: Text(name, style: TextStyle(color: MenuLook.accent(context))),
          ),
          Expanded(child: value),
        ],
      );
}


//////////////////////////////////////////////////////
//               ENCADRÉ, EN ÉDITION                //
//////////////////////////////////////////////////////

/// L'encadré à remplir : le temps, le statut, les positions, le lieu (écrit,
/// et relié à un objet si on veut, comme pour un évènement), et les
/// participants (un nom à écrire ; un clic dessus ouvre le reste). Puis les
/// lignes personnalisées, que la poignée ≡ déplace où l'on veut.
class SceneBoxEditor extends StatelessWidget {
  final Scene scene;
  final ScenePlacement placement;
  final TextEditingController place;
  final ObjectNode? placeNode;

  /// Le crayon du temps.
  final VoidCallback onEditTime;

  /// Le « + » des positions (reçoit la place du bouton, pour son menu), et
  /// leur croix.
  final ValueChanged<Rect> onAddPosition;
  final ValueChanged<ScenePosition> onRemovePosition;

  final ValueChanged<SceneStatus> onStatus;

  /// Le texte du lieu a changé.
  final VoidCallback onPlaceTyped;

  /// « Relier » et la croix de l'objet relié.
  final VoidCallback onPickPlace;
  final VoidCallback onRemovePlace;

  final List<SceneParticipant> participants;

  /// Le nom en train d'être écrit ; Entrée ou « + » l'ajoute.
  final TextEditingController participantName;
  final VoidCallback onAddParticipant;

  /// « Reprendre d'une autre scène » (null : la scène n'est sur aucune
  /// frise, le bouton n'est pas montré).
  final VoidCallback? onReuseParticipant;

  /// Un clic sur un nom, et sa croix.
  final ValueChanged<SceneParticipant> onEditParticipant;
  final ValueChanged<SceneParticipant> onRemoveParticipant;

  /// Les lignes personnalisées, et leurs gestes (voir SceneFieldEditor).
  final List<SceneField> fields;
  final void Function(SceneField field, String? value) onFieldValue;
  final ValueChanged<SceneField> onPickField;
  final ValueChanged<SceneField> onEditField;
  final ValueChanged<SceneField> onRemoveField;

  /// Une ligne a été déplacée : le nouvel ordre (null = ligne de base).
  final ValueChanged<List<SceneField?>> onMoveField;

  /// « Ajouter une ligne », et « Reprendre les lignes d'une autre scène »
  /// (null : sur aucune frise, pas montré).
  final VoidCallback onAddField;
  final VoidCallback? onReuseFields;

  const SceneBoxEditor({
    super.key,
    required this.scene,
    required this.placement,
    required this.place,
    required this.placeNode,
    required this.onEditTime,
    required this.onAddPosition,
    required this.onRemovePosition,
    required this.onStatus,
    required this.onPlaceTyped,
    required this.onPickPlace,
    required this.onRemovePlace,
    required this.participants,
    required this.participantName,
    required this.onAddParticipant,
    required this.onReuseParticipant,
    required this.onEditParticipant,
    required this.onRemoveParticipant,
    required this.fields,
    required this.onFieldValue,
    required this.onPickField,
    required this.onEditField,
    required this.onRemoveField,
    required this.onMoveField,
    required this.onAddField,
    required this.onReuseFields,
  });

  @override
  Widget build(BuildContext context) {
    final List<SceneField?> order = _orderOf(fields);
    // Les lignes de base, prises une par une à leur tour
    final List<Widget> baseLines = _buildBaseLines(context);
    int base = 0;
    return OrnateFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MovableLines(
            onMove: (from, to) {
              final SceneField? moved = order.removeAt(from);
              onMoveField(order..insert(to, moved));
            },
            children: [
              for (int i = 0; i < order.length; i++)
                if (order[i] case final SceneField field)
                  Padding(
                    key: ValueKey(field.id),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SceneFieldEditor(
                      field: field,
                      index: i,
                      onValue: (value) => onFieldValue(field, value),
                      onPick: () => onPickField(field),
                      onEdit: () => onEditField(field),
                      onRemove: () => onRemoveField(field),
                    ),
                  )
                else
                  Padding(
                    key: ValueKey('base $base'),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: baseLines[base++],
                  ),
            ],
          ),
          TextButton.icon(
            onPressed: onAddField,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Ajouter une ligne'),
          ),
          if (onReuseFields != null)
            TextButton.icon(
              onPressed: onReuseFields,
              icon: const Icon(Icons.playlist_add, size: 18),
              label: const Text("Reprendre les lignes d'une autre scène"),
            ),
        ],
      ),
    );
  }

  /// Les cinq lignes de base, dans l'ordre. Une ligne peut avoir plusieurs
  /// morceaux, l'un sous l'autre.
  List<Widget> _buildBaseLines(BuildContext context) {
    Widget group(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: children,
        );
    return [
      _buildHeader(
        context,
        'Temps',
        value: placement.label,
        button: IconButton(
          tooltip: 'Dire quand elle se passe',
          icon: const Icon(Icons.edit, size: 18),
          onPressed: onEditTime,
        ),
      ),
      DropdownButtonFormField<SceneStatus>(
        initialValue: scene.status,
        decoration: const InputDecoration(labelText: 'Statut'),
        items: [
          for (final SceneStatus status in SceneStatus.values)
            DropdownMenuItem(value: status, child: Text(status.label)),
        ],
        onChanged: (status) {
          if (status != null) onStatus(status);
        },
      ),
      group(
        [
          _buildHeader(
            context,
            'Position',
            // Builder : pour connaître la place du bouton sur l'écran
            button: Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Placer par rapport à une autre scène',
                icon: const Icon(Icons.add, size: 18),
                onPressed: () {
                  final RenderBox box = buttonContext.findRenderObject()! as RenderBox;
                  onAddPosition(box.localToGlobal(Offset.zero) & box.size);
                },
              ),
            ),
          ),
          for (final ScenePosition position in placement.positions)
            Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${position.kind.label} : ${position.otherName}'
                      '${_timelineOf(placement, position)}'),
                ),
                IconButton(
                  tooltip: 'Enlever',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => onRemovePosition(position),
                ),
              ],
            ),
        ],
      ),
      group(
        [
          TextField(
            controller: place,
            decoration: const InputDecoration(labelText: 'Lieu'),
            onChanged: (_) => onPlaceTyped(),
          ),
          if (placeNode case final ObjectNode node)
            ObjectPill(node: node, onRemove: onRemovePlace)
          else
            TextButton.icon(
              onPressed: onPickPlace,
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Relier'),
            ),
        ],
      ),
      group(
        [
          TextField(
            controller: participantName,
            decoration: InputDecoration(
              labelText: 'Participants',
              hintText: 'Écrire un nom',
              suffixIcon: IconButton(
                tooltip: 'Ajouter ce nom',
                icon: const Icon(Icons.add, size: 18),
                onPressed: onAddParticipant,
              ),
            ),
            // Entrée ajoute le nom et garde le curseur, pour le suivant
            onEditingComplete: onAddParticipant,
          ),
          for (final SceneParticipant participant in participants)
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: 'Image, rôle, âge, effet, liens',
                    child: InkWell(
                      onTap: () => onEditParticipant(participant),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                        child: Row(
                          children: [
                            Expanded(child: Text(participant.name)),
                            const Icon(Icons.edit, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Enlever',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => onRemoveParticipant(participant),
                ),
              ],
            ),
          if (onReuseParticipant != null)
            TextButton.icon(
              onPressed: onReuseParticipant,
              icon: const Icon(Icons.group_add_outlined, size: 18),
              label: const Text("Reprendre d'une autre scène"),
            ),
        ],
      ),
    ];
  }

  /// Une ligne avec un bouton au bout : son nom, en or, puis [value].
  Widget _buildHeader(BuildContext context, String name,
          {String? value, required Widget button}) =>
      Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(name, style: TextStyle(color: MenuLook.accent(context))),
          ),
          Expanded(child: Text(value ?? '')),
          button,
        ],
      );
}


/// Des lignes que leur poignée ≡ déplace. L'encadré est souvent plus haut
/// que l'écran : la page défile toute seule quand on tire une ligne vers le
/// bord.
class _MovableLines extends StatefulWidget {
  /// La ligne numéro [from] va à la place [to].
  final void Function(int from, int to) onMove;
  final List<Widget> children;

  const _MovableLines({required this.onMove, required this.children});

  @override
  State<_MovableLines> createState() => _MovableLinesState();
}

class _MovableLinesState extends State<_MovableLines> {
  /// Fait défiler la page, un petit pas à la fois (outil de Flutter).
  late EdgeDraggingAutoScroller _scroller;
  bool _isDragging = false;

  /// La souris, sur l'écran.
  Offset _mouse = Offset.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroller = EdgeDraggingAutoScroller(
      Scrollable.of(context),
      velocityScalar: 20,
      onScrollViewScrolled: _scrollIfNearEdge, // un pas fait : le suivant
    );
  }

  /// Défile si la souris, qui tire une ligne, est à moins de 40 px du bord.
  void _scrollIfNearEdge() {
    if (!_isDragging) return;
    _scroller.startAutoScrollIfNecessary(
        Rect.fromCenter(center: _mouse, width: 1, height: 80));
  }

  @override
  void dispose() {
    _scroller.stopAutoScroll();
    super.dispose();
  }

  void _stop() {
    _isDragging = false;
    _scroller.stopAutoScroll();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerMove: (event) {
        _mouse = event.position;
        _scrollIfNearEdge();
      },
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(), // c'est la page qui défile
        buildDefaultDragHandles: false, // seules les lignes ajoutées ont un ≡
        onReorderStart: (_) => _isDragging = true,
        onReorderItem: widget.onMove,
        children: widget.children,
      ),
    );
  }
}


//////////////////////////////////////////////////////
//             « APPARENCE », EN ÉDITION            //
//////////////////////////////////////////////////////

/// L'image, l'icône et la couleur de la scène. Un clic sur le rond choisit ;
/// la croix enlève. (Aussi au clic droit sur la scène : voir
/// object_menu.dart.)
class SceneAppearanceEditor extends StatelessWidget {
  final Scene scene;
  final VoidCallback onPickImage;
  final VoidCallback onRemoveImage;
  final VoidCallback onPickIcon;
  final VoidCallback onRemoveIcon;
  final VoidCallback onPickColor;
  final VoidCallback onRemoveColor;

  /// Taille des trois ronds.
  static const double _circle = 48;

  const SceneAppearanceEditor({
    super.key,
    required this.scene,
    required this.onPickImage,
    required this.onRemoveImage,
    required this.onPickIcon,
    required this.onRemoveIcon,
    required this.onPickColor,
    required this.onRemoveColor,
  });

  @override
  Widget build(BuildContext context) {
    final String? image = scene.timelineImagePath;
    final String? icon = scene.icon;
    final int? color = scene.color;
    return MenuFrame(
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            'Apparence',
            textAlign: TextAlign.center,
            style: MenuLook.title(context).copyWith(fontSize: 18),
          ),
          const Text(
            'Dans les dossiers, les frises et les calendriers',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
          _buildLine(
            circle: image == null
                ? _emptyCircle(context, const Icon(Icons.add_photo_alternate_outlined))
                : ClipOval(
                    child: Image.file(
                      File(image),
                      width: _circle,
                      height: _circle,
                      fit: BoxFit.cover,
                      // Décodée à la taille du rond : nette
                      cacheWidth: (_circle * MediaQuery.devicePixelRatioOf(context)).ceil(),
                      filterQuality: FilterQuality.high,
                      errorBuilder: imageNotFoundBuilder,
                    ),
                  ),
            label: image == null ? 'Aucune image' : 'Image',
            tooltip: "Choisir l'image",
            onPick: onPickImage,
            onRemove: image == null ? null : onRemoveImage,
          ),
          _buildLine(
            circle: icon == null
                ? _emptyCircle(context, const Icon(Icons.add_location_alt_outlined))
                : _emptyCircle(
                    context,
                    EventIcon(
                      design: icon,
                      color: color ?? Colors.white.toARGB32(),
                      size: 28,
                    ),
                  ),
            label: icon == null ? 'Aucune icône' : 'Icône',
            tooltip: "Choisir l'icône",
            onPick: onPickIcon,
            onRemove: icon == null ? null : onRemoveIcon,
          ),
          _buildLine(
            circle: color == null
                ? _emptyCircle(context, const Icon(Icons.palette_outlined))
                : IconColorDot(color: color, size: _circle),
            label: color == null ? 'Aucune couleur' : 'Couleur',
            tooltip: 'Choisir la couleur',
            onPick: onPickColor,
            onRemove: color == null ? null : onRemoveColor,
          ),
        ],
      ),
    );
  }

  /// Un rond vide, avec [icon] au milieu.
  Widget _emptyCircle(BuildContext context, Widget icon) => Container(
        width: _circle,
        height: _circle,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: MenuLook.accent(context)),
        ),
        child: Center(child: icon),
      );

  /// Une ligne : le rond cliquable, son nom, et la croix s'il y a quelque
  /// chose à enlever.
  Widget _buildLine({
    required Widget circle,
    required String label,
    required String tooltip,
    required VoidCallback onPick,
    required VoidCallback? onRemove,
  }) {
    return Row(
      children: [
        Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onPick,
            customBorder: const CircleBorder(),
            child: circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        if (onRemove != null)
          IconButton(
            tooltip: 'Enlever',
            icon: const Icon(Icons.close, size: 18),
            onPressed: onRemove,
          ),
      ],
    );
  }
}
