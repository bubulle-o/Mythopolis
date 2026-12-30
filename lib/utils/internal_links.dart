import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/calendar.dart';
import 'package:mythopolis/models/calendar_event.dart';
import 'package:mythopolis/screens/calendar_screen.dart';
import 'package:mythopolis/services/calendar_event_service.dart';
import 'package:mythopolis/services/calendar_service.dart';
import 'package:mythopolis/utils/calendar_math.dart';
import 'package:mythopolis/screens/folder_screen.dart';
import 'package:mythopolis/screens/map_screen.dart';
import 'package:mythopolis/screens/note_read_screen.dart';
import 'package:mythopolis/screens/sheet_screen.dart';
import 'package:mythopolis/screens/rubric_screen.dart';
import 'package:mythopolis/services/rubric_service.dart';
import 'package:mythopolis/screens/scene_screen.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/screens/widgets/word_popup.dart';
import 'package:mythopolis/utils/dictionary_links.dart';
import 'package:mythopolis/services/folder_service.dart';
import 'package:mythopolis/services/map_service.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/sheet_service.dart';
import 'package:url_launcher/url_launcher.dart';


//////////////////////////////////////////////////////
//                LIENS CLIQUÉS                     //
//////////////////////////////////////////////////////

/// ID d'un objet de l'appli : « folder_00001 », « note_00012 »,
/// « word_00003 » (mot du dictionnaire)…
final RegExp _internalId = RegExp(r'^(folder|note|sheet|map|rubric|scene|word)_(tuto_)?\d+$');

/// Ouvre un lien cliqué, depuis une note (lecture), une zone de texte de
/// fiche ou la bulle d'un pin de carte. Deux sortes de liens :
///
/// - LIEN INTERNE : stocké comme `https://id` (voir le sélecteur de liens
///   de QuillToolbar) ; le début de l'ID donne le type :
///   folder_… → dossier, note_… → note (lecture), sheet_… → fiche
///   (lecture), rubric_… → rubrique (lecture), map_… → carte (lecture),
///   scene_… → scène,
///   word_… → petite fenêtre avec la définition du mot du dictionnaire.
///   Si la cible a été supprimée, un message s'affiche.
/// - LIEN WEB : toute autre adresse (bouton « Lien web » de la barre
///   d'outils) → ouverte dans le navigateur, après confirmation.
Future<void> openLink(BuildContext context, String url) async {
  const String scheme = 'https://';
  final String id = url.startsWith(scheme) ? url.substring(scheme.length) : '';
  if (_internalId.hasMatch(id)) {
    await _openInternalLink(context, id);
  } else {
    await _openWebLink(context, url);
  }
}


//////////////////////////////////////////////////////
//                 LIENS INTERNES                   //
//////////////////////////////////////////////////////

/// Ouvre l'objet [id] de l'appli (dossier, note, fiche ou carte).
Future<void> _openInternalLink(BuildContext context, String id) async {
  // Mot du dictionnaire : pas d'écran, une petite fenêtre (définition)
  if (DictionaryLinks.isWordId(id)) {
    await showWordDefinition(context, id);
    return;
  }
  try {
    final Widget screen = await _screenFor(id);
    if (!context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  } catch (e) {
    // Cible supprimée depuis la création du lien
    _showMessage(context, "La cible de ce lien n'existe plus.");
  }
}

/// Ouvre l'objet [id] (notes, fiches, cartes en lecture) et attend qu'on
/// revienne. Sert aux rétroliens du menu du clic gauche (« Cité par : ») :
/// au retour, l'écran peut recharger sa liste.
/// Un mot du dictionnaire ouvre sa définition ; un évènement, son calendrier.
Future<void> openObject(BuildContext context, String id) async {
  if (DictionaryLinks.isWordId(id)) return showWordDefinition(context, id);
  try {
    if (id.startsWith('event_')) return await _openEventCalendar(context, id);
    final Widget screen = await _screenFor(id);
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  } catch (e) {
    if (context.mounted) _showMessage(context, "Cet objet n'existe plus.");
  }
}

/// Ouvre le calendrier de l'évènement [id], sur le mois de sa date. Erreur
/// si l'évènement n'existe plus.
Future<void> _openEventCalendar(BuildContext context, String id) async {
  final CalendarEvent? event = await CalendarEventService().getEvent(id);
  if (event == null) throw Exception("Cet évènement n'existe plus.");
  final Calendar calendar = (await CalendarService().getAllCalendars())
      .firstWhere((calendar) => calendar.id == event.parentCalendar);
  final CalendarMath calendarMath =
      CalendarMath(await CalendarService().loadSettings(calendar.id));

  // « Depuis toujours » : l'année de sa date ne compte pas, on reste sur la
  // dernière année consultée
  final int year = event.repeat.always
      ? (await CalendarService().loadLastViewed(calendar.id)).year
      : event.start.year;
  final int day = calendarMath
      .dayNumberOfDate((year: year, monthId: event.start.monthId, day: event.start.day));
  if (context.mounted) await openCalendarOn(context, calendar, calendarMath, day);
}

/// Ouvre [calendar] sur le mois du jour numéro [day], et attend qu'on
/// revienne. (Un jour hors mois est montré avec le mois qui le précède.)
Future<void> openCalendarOn(
    BuildContext context, Calendar calendar, CalendarMath calendarMath, int day) async {
  final date = calendarMath.dateOf(day);
  // La place du mois parmi les vrais mois : combien il y en a jusqu'à lui
  final List<CalendarMonth> all = calendarMath.settings.months;
  final int month =
      all.take(all.indexOf(date.entry) + 1).where((entry) => entry.isMonth).length - 1;
  // Le calendrier s'ouvre toujours sur le dernier mois consulté : on
  // retient donc celui-ci avant de l'ouvrir
  await CalendarService().saveLastViewed(calendar.id, date.year, math.max(0, month));
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (context) => CalendarScreen(calendar: calendar)),
  );
}

/// L'écran qui ouvre l'objet [id], selon le début de son ID. Erreur si
/// l'objet n'existe plus.
Future<Widget> _screenFor(String id) async {
  if (id.startsWith('note_')) {
    return NoteReadScreen(note: await NoteService().loadNote(id));
  } else if (id.startsWith('folder_')) {
    return FolderScreen(folder: await FolderService().loadFolder(id));
  } else if (id.startsWith('sheet_')) {
    return SheetScreen(sheet: await SheetService().loadSheet(id));
  } else if (id.startsWith('rubric_')) {
    return RubricScreen(rubric: await RubricService().loadRubric(id));
  } else if (id.startsWith('scene_')) {
    return SceneScreen(scene: await SceneService().loadScene(id));
  } else {
    return MapScreen(map: await MapService().loadMap(id));
  }
}


//////////////////////////////////////////////////////
//                    LIENS WEB                     //
//////////////////////////////////////////////////////

/// Ouvre une adresse web dans le navigateur, après une fenêtre de
/// confirmation qui montre l'adresse (Ouvrir / Annuler).
/// Adresse sans « https:// » (ex. www.site.com) : on l'ajoute.
Future<void> _openWebLink(BuildContext context, String url) async {
  String address = url.trim();
  // Pas de « quelquechose:// » ni de « mailto: » : on ajoute https://
  if (!address.contains('://') && !address.startsWith('mailto:')) {
    address = 'https://$address';
  }

  // Adresse illisible (ou sans site, ex. « https:// » seul) : message
  final Uri? uri = Uri.tryParse(address);
  if (uri == null || (uri.host.isEmpty && uri.scheme != 'mailto')) {
    _showMessage(context, "Ce lien n'est pas une adresse valide.");
    return;
  }

  // Confirmation : on montre l'adresse avant de quitter l'appli
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => FramedDialog(
      title: const Text('Ouvrir ce lien ?'),
      content: Text(address),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Ouvrir'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  // Navigateur par défaut du système (hors de l'appli)
  final bool opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    _showMessage(context, "Impossible d'ouvrir ce lien.");
  }
}


//////////////////////////////////////////////////////
//                    MESSAGE                       //
//////////////////////////////////////////////////////

/// Petit message en bas de l'écran.
void _showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
