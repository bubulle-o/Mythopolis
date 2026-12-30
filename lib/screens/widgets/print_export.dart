import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/models/map_pin.dart';
import 'package:mythopolis/models/note.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/models/sheet.dart';
import 'package:mythopolis/models/timeline.dart';
import 'package:mythopolis/providers/choice_zone_provider.dart';
import 'package:mythopolis/providers/photo_zone_provider.dart';
import 'package:mythopolis/providers/rating_zone_provider.dart';
import 'package:mythopolis/providers/text_zone_provider.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/note_image_embed.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/screens/widgets/page_canvas.dart';
import 'package:mythopolis/screens/widgets/pin_widgets.dart';
import 'package:mythopolis/screens/widgets/timeline_drawing.dart';
import 'package:mythopolis/screens/widgets/widget_capture.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/page_service.dart';
import 'package:mythopolis/services/timeline_drawing_service.dart';
import 'package:mythopolis/services/timeline_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/image_pdf.dart';
import 'package:mythopolis/utils/rating_images.dart';
import 'package:mythopolis/utils/text_textures.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';

// ── EXPORT À IMPRIMER OU À ENVOYER ──
// Une fiche ou une note → un PDF ; une carte ou une frise → une image JPEG.
// Chaque fonction dessine l'objet hors de l'écran (voir captureWidget), avec
// les mêmes widgets que l'appli : le résultat est le même qu'à l'écran.


//////////////////////////////////////////////////////
//                   FICHE → PDF                    //
//////////////////////////////////////////////////////

/// Une page de PDF par page de la fiche, comme en lecture.
Future<Uint8List> sheetPdf(OverlayState overlay, Sheet sheet) async {
  final Size canvas = Size(sheet.canvasWidth.toDouble(), sheet.canvasHeight.toDouble());
  // Une page A4 fait 1240 px de large : 150 pixels par pouce
  final Size paper = canvas * (72 / 150);

  final List<PdfPage> pages = [];
  for (final PageModel page in await PageService().getPagesFromSheet(sheet.id)) {
    // Des providers à part : ceux de l'appli servent peut-être à un écran
    final TextZoneProvider texts = TextZoneProvider();
    final PhotoZoneProvider photos = PhotoZoneProvider();
    final RatingZoneProvider ratings = RatingZoneProvider();
    final ChoiceZoneProvider choices = ChoiceZoneProvider();
    await Future.wait([
      texts.loadTextZonesFromPage(page.id),
      photos.loadPhotoZonesFromPage(page.id),
      ratings.loadRatingZonesFromPage(page.id),
      choices.loadChoiceZonesFromPage(page.id),
    ]);
    // Les images des jauges, lues à l'avance (elles restent en mémoire)
    for (final zone in ratings.getRatingZones()) {
      try {
        await RatingImages.load(zone.ratingId);
      } catch (_) {
        // Jauge illisible : la page s'exporte sans elle, comme à l'écran
      }
    }

    final CapturedJpeg photo = await captureWidget(
      overlay,
      pixelRatio: 2, // 300 pixels par pouce : la finesse d'une imprimante
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: texts),
          ChangeNotifierProvider.value(value: photos),
          ChangeNotifierProvider.value(value: ratings),
          ChangeNotifierProvider.value(value: choices),
        ],
        child: SizedBox.fromSize(
          size: canvas,
          child: PageCanvas(
            page: page,
            canvasWidth: sheet.canvasWidth,
            canvasHeight: sheet.canvasHeight,
            mode: PageCanvasMode.sheetRead,
            frameInsets: EdgeInsets.zero, // la page seule, sans barre de zoom
          ),
        ),
      ),
      use: (capture) => capture.jpeg(),
    );
    pages.add((
      size: paper,
      jpeg: photo.bytes,
      width: photo.width,
      height: photo.height,
      place: Offset.zero & paper,
    ));
  }
  if (pages.isEmpty) throw Exception("Cette fiche n'a pas de page.");
  return buildImagePdf(sheet.name, pages);
}


//////////////////////////////////////////////////////
//                    NOTE → PDF                    //
//////////////////////////////////////////////////////

/// La page A4 d'une note, en pixels (96 par pouce), et ses marges.
const Size _notePage = Size(794, 1123);
const double _noteSideMargin = 64;
const double _noteTopMargin = 56;

/// La note [id] sur des pages A4 blanches, en thème clair : la bannière tout
/// en haut, le nom, puis le texte, coupé entre deux lignes.
Future<Uint8List> notePdf(OverlayState overlay, String id) async {
  final Note note = await NoteService().loadNote(id);
  final String? content = note.content;
  final QuillController controller = QuillController(
    document: content == null || content.isEmpty
        ? Document()
        : Document.fromJson(_readableOnWhite(jsonDecode(content) as List)),
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: true,
  );
  try {
    return await captureWidget(
      overlay,
      pixelRatio: 2.5, // 240 pixels par pouce
      child: SizedBox(width: _notePage.width, child: _NoteToPrint(note, controller)),
      use: (capture) => _cutNote(capture, note),
    );
  } finally {
    controller.dispose();
  }
}

/// Une note s'écrit sur fond sombre : un texte mis en blanc ou en jaune pâle
/// serait illisible sur du papier. On lui enlève sa couleur (il devient noir),
/// sauf s'il est surligné.
List<Object?> _readableOnWhite(List<Object?> operations) => [
      for (final Object? operation in operations)
        if (operation case {'attributes': final Map<String, Object?> style}
            when style['background'] == null && _isPale(style['color']))
          {
            ...operation as Map<String, Object?>,
            'attributes': {...style}..remove('color'),
          }
        else
          operation,
    ];

/// [code] (« #ffffff », « #ffffffff » ou une texture) est-il trop clair ?
bool _isPale(Object? code) {
  final int? color = IconTextures.ofTextCode(code)?.plain ??
      (code is String && code.startsWith('#')
          ? int.tryParse(code.substring(math.max(1, code.length - 6)), radix: 16)
          : null);
  return color != null && Color(0xFF000000 | color).computeLuminance() > 0.55;
}

/// Coupe la note en pages. Une coupure ne traverse ni une ligne de texte ni
/// une image : elle remonte juste au-dessus. (Une image plus haute qu'une page
/// est coupée quand même.)
Future<Uint8List> _cutNote(WidgetCapture capture, Note note) async {
  // Ce qu'il ne faut pas couper : le haut et le bas de chaque ligne et image
  final List<({double top, double bottom})> blocks = [];
  void visit(RenderObject object) {
    if (object is RenderParagraph) {
      final double start = object.localToGlobal(Offset.zero, ancestor: capture.box).dy;
      final TextSelection all =
          TextSelection(baseOffset: 0, extentOffset: object.text.toPlainText().length);
      for (final box in object.getBoxesForSelection(all, boxHeightStyle: ui.BoxHeightStyle.max)) {
        blocks.add((top: start + box.top, bottom: start + box.bottom));
      }
    } else if (object is RenderImage) {
      final double start = object.localToGlobal(Offset.zero, ancestor: capture.box).dy;
      blocks.add((top: start, bottom: start + object.size.height));
    }
    object.visitChildren(visit);
  }

  visit(capture.box);
  // Rien après la dernière ligne : pas de page blanche à la fin
  final double end = math.min(
      capture.size.height, blocks.fold(0.0, (last, block) => math.max(last, block.bottom)) + 4);

  final List<PdfPage> pages = [];
  double from = 0;
  while (from < end) {
    // La bannière touche le haut de la première page
    final double margin = pages.isEmpty && note.bannerPath != null ? 0 : _noteTopMargin;
    final double limit = from + _notePage.height - margin - _noteTopMargin;
    double to = math.min(limit, end);
    if (limit < end) {
      // On remonte tant que la coupure traverse quelque chose
      while (true) {
        final crossed = blocks.where((block) => block.top < to - 0.5 && block.bottom > to + 0.5);
        if (crossed.isEmpty) break;
        to = crossed.map((block) => block.top).reduce(math.min);
      }
      if (to <= from + 5) {
        to = limit; // plus haut qu'une page : coupé
      } else {
        to = await capture.emptiestNear(to);
      }
    }
    final CapturedJpeg photo =
        await capture.jpeg(Rect.fromLTRB(0, from, _notePage.width, to));
    const double points = 72 / 96; // des pixels aux points du PDF
    pages.add((
      size: _notePage * points,
      jpeg: photo.bytes,
      width: photo.width,
      height: photo.height,
      place: Rect.fromLTWH(
          0, margin * points, _notePage.width * points, (to - from) * points),
    ));
    from = to;
  }
  return buildImagePdf(note.name, pages);
}

/// La note telle qu'elle est imprimée, d'un seul tenant.
class _NoteToPrint extends StatelessWidget {
  final Note note;
  final QuillController controller;

  const _NoteToPrint(this.note, this.controller);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (note.bannerPath case final String banner)
          SizedBox(
            width: _notePage.width,
            height: _notePage.width / kNoteBannerRatio,
            child: Image.file(File(banner), fit: BoxFit.cover, errorBuilder: imageNotFoundBuilder),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
              // (8 au moins : l'accent d'un « É » dépasse au-dessus du nom)
              _noteSideMargin, note.bannerPath == null ? 8 : 24, _noteSideMargin, 0),
          child: Column(
            children: [
              Text(
                note.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: kTitleFont, fontSize: 34),
              ),
              const SizedBox(height: 20),
              QuillEditor.basic(
                controller: controller,
                config: QuillEditorConfig(
                  scrollable: false,
                  customStyleBuilder: textTextureStyle,
                  // Liens foncés, comme sur les pages des fiches
                  customStyles: DefaultStyles(
                    link: DefaultStyles.getInstance(context)
                        .link!
                        .copyWith(color: AppColors.pageLink),
                  ),
                  embedBuilders: const [NoteImageEmbedBuilder()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//                  CARTE → IMAGE                   //
//////////////////////////////////////////////////////

/// L'image de la carte, à sa vraie taille, avec ses épingles (sans leur
/// texte). Les épingles ont la même taille, par rapport à la carte, que quand
/// on la voit en entier dans une fenêtre de 1600 × 900.
Future<Uint8List> mapJpeg(OverlayState overlay, MapModel map) async {
  final List<MapPin> pins = await MapService().getPins(map.id);
  final Size image = Size(map.imageWidth.toDouble(), map.imageHeight.toDouble());
  final Size shown = applyBoxFit(BoxFit.contain, image, const Size(1600, 900)).destination;
  final CapturedJpeg photo = await captureWidget(
    overlay,
    // (Une petite image est agrandie : sinon ses épingles seraient floues)
    pixelRatio: math.max(1, image.width / shown.width),
    child: SizedBox.fromSize(
      size: shown,
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.file(
              File(map.imagePath),
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: imageNotFoundBuilder,
            ),
          ),
          for (final MapPin pin in pins)
            Positioned.fromRect(
              rect: PinIcon.rectAt(Offset(pin.x * shown.width, pin.y * shown.height), pin),
              child: PinIcon(style: pin.iconStyle, size: pin.size.pixels),
            ),
        ],
      ),
    ),
    use: (capture) => capture.jpeg(),
  );
  return photo.bytes;
}


//////////////////////////////////////////////////////
//                  FRISE → IMAGE                   //
//////////////////////////////////////////////////////

/// Toute la frise en une seule image large, en thème clair, avec un
/// espacement régulier.
Future<Uint8List> timelineJpeg(OverlayState overlay, Timeline timeline) async {
  final TimelineContent content = await TimelineDrawingService().loadOne(timeline);
  if (content.order.stops.isEmpty) {
    throw Exception("Cette frise n'a pas encore de scène placée dans le temps.");
  }
  return _drawTimeline(overlay, content);
}

/// Les frises cochées du calendrier [calendarId], ensemble sur une seule
/// flèche comme à l'écran, avec leur légende au-dessus.
Future<Uint8List> calendarTimelinesJpeg(OverlayState overlay, String calendarId) async {
  final List<Timeline> timelines = [
    for (final Timeline timeline in await TimelineService().getTimelinesWithSides(calendarId))
      if (timeline.isShown) timeline,
  ];
  final TimelineContent content =
      await TimelineDrawingService().loadTogether(timelines, calendarId);
  if (content.order.stops.isEmpty) {
    throw Exception("Les frises sélectionnées n'ont pas encore de scène placée dans le temps.");
  }
  return _drawTimeline(overlay, content, legend: timelines);
}

/// L'image d'une ou plusieurs frises. [legend] : celles à nommer au-dessus.
Future<Uint8List> _drawTimeline(OverlayState overlay, TimelineContent content,
    {List<Timeline> legend = const []}) async {
  final CapturedJpeg photo = await captureWidget(
    overlay,
    pixelRatio: 2,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (legend.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 28,
              children: [
                for (final Timeline timeline in legend)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      IconColorDot(
                        color: timelineColorOnWhite(TimelineDrawingService.colorOf(timeline)),
                        size: 16,
                      ),
                      Text(timeline.name),
                    ],
                  ),
              ],
            ),
          ),
        TimelineDrawing.whole(
          order: content.order,
          calendarMath: content.calendarMath,
          isRegular: true,
          onOpen: (_) {},
        ),
      ],
    ),
    use: (capture) => capture.jpeg(),
  );
  return photo.bytes;
}
