import 'dart:io';

import 'package:flutter/services.dart';
import 'package:mythopolis/models/map_model.dart';
import 'package:mythopolis/services/user_graphism.dart';


//////////////////////////////////////////////////////
//            CATALOGUE DES ICÔNES D'OBJETS         //
//////////////////////////////////////////////////////

/// Les types d'objets qui ont une icône.
/// (dictionary : encrier + plume, un seul design, la plume coloriable ;
/// map : le pied d'un globe terrestre + un globe, voir IconCatalog ;
/// calendar : une bande coloriable (calendar_up.png) derrière le calendrier
/// (calendar.png, jamais colorié), pas de design ;
/// timeline : les frises, une image (frise.png), une seule couleur ;
/// scene : les scènes, pareil (scene.png) ;
/// rubric : rouleau + ruban + sceau, voir IconCatalog ;
/// rubricTemplate : timbre colorié + une icône globale noire au centre.)
enum ObjectKind {
  folder, note, sheet, sheetTemplate, map, rubric, rubricTemplate, pin, dictionary, calendar,
  timeline, scene,
}

/// Une couche d'icône : le chemin de son image, et si on peut changer sa
/// couleur (sinon elle est dessinée telle quelle).
/// Chemin commençant par « lib/ » = image de l'appli (asset) ; sinon =
/// fichier ajouté par l'utilisateur (voir UserGraphism).
typedef IconLayer = ({String path, bool colorable});

/// Les 2 sortes de designs de rubriques (voir IconCatalog).
enum RubricDesignType {
  /// Un sceau (`rubric_sceau_…`), posé sur le rouleau et le ruban.
  seal,
  /// Une icône complète (`rubric_<nom>_<n>`) : ni rouleau, ni ruban, ni
  /// sceau.
  full,
}

/// Liste, au démarrage de l'appli, les images des icônes et en déduit les
/// designs disponibles et leurs couches. Ajouter un design = ajouter ses
/// images, rien d'autre.
///
/// Où sont les images :
/// - lib/graphism/icon_objets/folder/, note/, sheet/, rubric/, map/ (templates :
///   à la racine de icon_objets/) ;
/// - lib/graphism/pins/ ;
/// - les images ajoutées par l'utilisateur, dans le dossier de l'appli
///   (voir UserGraphism), avec les MÊMES règles de nom.
///
/// Règles de nommage :
/// - dossiers, pins : `<objet>_<design>_<n>.png`, n = numéro de
///   couche : 1 = le fond, 2 = devant, 3 = encore devant…
///   Si un design n'a pas de couche 1 :
///   - `_d2`, `_d3`… (un « d ») : le fond est `<objet>_default.png` ;
///     ex. folder_étincelles_d2.png + folder_default.png ;
///   - sinon : le fond commun `<objet>_background.png` (ou
///     `<objet>_fond.png`) ; ex. folder_rayures_2.png +
///     folder_background.png.
///   `<objet>_default.png` seul est le design « default » (une couche).
/// - fiches ET notes (même règle, préfixe `sheet_` ou `note_`) : le
///   design « default » a plusieurs couches (note_default_1 à _4 pour les
///   notes ; note/crop_shape.png n'est pas un design, c'est la forme de
///   découpe). Fiches : le design « default » a plusieurs couches
///   (sheet_default_1.png, _2, _3). Un design `sheet_<design>_<n>.png`
///   dont le plus petit n vaut 2 ou 3 est COMPLÉTÉ, en dessous, par les
///   couches du default de même numéro ; ex. sheet_sun_3.png →
///   sheet_default_1 + sheet_default_2 + sheet_sun_3.
///   Si la dernière couche finit par `_end` (ex. sheet_lune_3_end.png),
///   sheet_default_2 (le cadre) est posé PAR-DESSUS tout.
/// - rubriques : rubric_scroll.png (rouleau, au fond) et rubric_ribbon.png
///   (ruban, au milieu). Deux sortes de designs :
///   - SCEAUX (posés sur le rouleau et le ruban) :
///     - `rubric_sceau_<design>.png` : un sceau d'une seule image ; ex.
///       rubric_sceau_default.png (le design « default ») ;
///     - `rubric_sceau_<design>_<n>.png` : un sceau en couches ; s'il n'a
///       pas de couche 1, rubric_sceau_default.png est mis dessous (ex.
///       motif rond : rubric_sceau_lune_2.png) ;
///   - `rubric_<design>_<n>.png` : icône COMPLÈTE, sans rouleau, ruban ni
///     sceau. Le nom du design ne peut pas être ribbon, scroll, ni
///     commencer par « sceau ».
/// - cartes : comme les dossiers, mais le fond est TOUJOURS map_default.png
///   (le pied), sans « d » à écrire :
///   - `map_<design>_<n>.png` à partir de 2 : un globe posé sur le pied ;
///     ex. map_mars_2.png → map_default + map_mars_2 ;
///   - `map_<design>_<n>.png` à partir de 1 : icône complète, sans le pied ;
///   - un « x » APRÈS le numéro (map_mars_2x.png, ou map_mars_1x.png +
///     map_mars_2.png) : le pied, puis un FOND qui peut être rendu
///     transparent (menu des couleurs), puis le dessin. Le fond est la
///     couche 1 du design, sinon map_fond.png. Le pied, lui, n'est jamais
///     transparent. Les globes de l'utilisateur ont toujours ce fond, sans
///     « x » à écrire.
///   map_fond.png n'est pas un design : c'est ce fond commun, et la forme
///   (et la place) du globe, pour découper les images en rond.
/// - pins : le « x » existe aussi (la couche 1 peut être transparente). Et
///   `pin_<icône globale>_1x.png` (ex. pin_potion_1x.png) n'est pas un
///   design : c'est un fond mis sous cette icône globale, pour les pins
///   seulement.
/// - templates : template_back.png + template_canva.png, un seul design.
/// - dictionnaires : dictionary_ink.png (encrier, jamais colorié) +
///   dictionary_quill.png (plume, devant, coloriable), un seul design.
///   Ces deux images sont rognées au plus près (390 × 670 px, pas
///   carrées) pour prendre moins de place.
///
/// Couche NON coloriable (dessinée avec ses propres couleurs, pas de rond
/// dans le menu) : un « # » devant son numéro, ex. folder_vichi_#2.png,
/// folder_étincelles_d#2.png, rubric_sceau_lune_#2.png ; pour un sceau
/// d'une seule image : `rubric_sceau_<design>_#.png`.
///
/// ICÔNES GLOBALES (icon_objets/global/, ex. potion.png) : de petites
/// icônes blanches, utilisables à plusieurs endroits. Ajouter un PNG dans
/// ce dossier suffit. Chacune devient un design nommé « global: » + son
/// nom (ex. « global:potion ») :
/// - des rubriques : dans le rond du sceau par défaut ;
/// - des templates de rubrique : dans le rond gris du timbre ;
/// - des pins : l'icône seule, ou sur son fond (voir plus haut).
class IconCatalog {
  IconCatalog._();

  /// Dossier des images : un sous-dossier par objet (folder/, note/,
  /// sheet/, rubric/, map/) ; les images des templates sont directement dedans.
  static const String folder = 'lib/graphism/icon_objets';

  /// Dossier des images des pins.
  static const String pinFolder = 'lib/graphism/pins';

  /// Rouleau et ruban des rubriques (sous le sceau).
  static const String rubricScroll = '$folder/rubric/rubric_scroll.png';
  static const String rubricRibbon = '$folder/rubric/rubric_ribbon.png';

  /// Le sceau par défaut des rubriques (son rond gris accueille les motifs
  /// ronds, voir graphism_manager).
  static const String rubricDefaultSeal = '$folder/rubric/rubric_sceau_default.png';

  /// Le rond du globe des cartes, à sa place sur le pied : il sert à découper
  /// les images (voir graphism_manager) et de fond commun aux globes.
  static const String mapGlobeShape = '$folder/map/map_fond.png';

  /// Dossier des icônes globales (voir la doc de la classe).
  static const String globalFolder = '$folder/global';

  /// Le timbre des templates de rubrique (avec son rond gris).
  static const String rubricTemplateStamp = '$folder/template_rubric.png';

  /// Début du nom d'un design fait avec une icône globale. (Le « : » est
  /// interdit dans les noms de l'utilisateur : aucune confusion possible.)
  static const String globalPrefix = 'global:';

  /// Les icônes globales : design (« global:potion ») → image.
  static final Map<String, String> _globalIcons = {};

  /// Les couches de chaque design (du fond vers l'avant), par type
  /// d'objet. Rempli par [load].
  static final Map<ObjectKind, Map<String, List<IconLayer>>> _designs = {};

  /// Les designs dont au moins une image vient de l'utilisateur.
  static final Map<ObjectKind, Set<String>> _userDesigns = {};

  /// Le fond qui peut être transparent, pour les designs qui en ont un
  /// (cartes et pins, « x » dans le nom) : design → image de ce fond.
  static final Map<ObjectKind, Map<String, String>> _transparentBacks = {};

  /// La sorte de chaque design de rubrique (absent = sceau simple).
  static final Map<String, RubricDesignType> _rubricTypes = {};

  /// Lit la liste des images (à appeler avant runApp, et après chaque
  /// ajout / suppression d'images par l'utilisateur).
  static Future<void> load() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    // Images de l'appli ET de l'utilisateur : nom LISIBLE (juste le nom
    // du fichier, sans dossier ni « .png », accents et « # » décodés,
    // ex. « folder_vichi_#2 ») → chemin exact (pour charger l'image)
    final Map<String, String> files = {
      for (final String path in manifest.listAssets())
        if ((path.startsWith('$folder/') || path.startsWith('$pinFolder/')) &&
            !path.startsWith('$globalFolder/') && // (à part, plus bas)
            path.endsWith('.png'))
          _decode(path.substring(path.lastIndexOf('/') + 1, path.length - 4)): path,
      // Images de l'utilisateur (folder/, note/, sheet/, rubric/, map/, pin/
      // de son dossier)
      for (final String kind in ['folder', 'note', 'sheet', 'rubric', 'map', 'pin'])
        ...await _userFiles(kind),
    };

    // Icônes globales : « global:potion » → son image
    _globalIcons.clear();
    for (final String path in manifest.listAssets()) {
      if (!path.startsWith('$globalFolder/') || !path.endsWith('.png')) continue;
      final String name = _decode(path.substring(path.lastIndexOf('/') + 1, path.length - 4));
      _globalIcons['$globalPrefix$name'] = path;
    }
    // Leurs fonds pour les pins, sortis de la liste : ce ne sont pas des
    // designs (à faire avant de chercher les designs de pins)
    final Map<String, String> pinBacks = _takePinBackgrounds(files);

    _designs[ObjectKind.folder] = _layeredDesigns('folder', files).designs;
    _designs[ObjectKind.note] = _completedDesigns('note', files);
    _designs[ObjectKind.sheet] = _completedDesigns('sheet', files);
    final pins = _layeredDesigns('pin', files);
    _designs[ObjectKind.pin] = pins.designs;
    _transparentBacks[ObjectKind.pin] = pins.transparentBacks;
    // Cartes : un design sans couche 1 est toujours posé sur le pied
    final maps = _layeredDesigns('map', files, onStand: true);
    _designs[ObjectKind.map] = maps.designs;
    _transparentBacks[ObjectKind.map] = maps.transparentBacks;
    _designs[ObjectKind.rubric] = _rubricDesigns(files);
    // Template de rubrique : le timbre
    const List<IconLayer> stamp = [(path: rubricTemplateStamp, colorable: true)];
    _designs[ObjectKind.rubricTemplate] = {'default': stamp};
    // Chacune est un design de plus. Rubriques et templates : seulement
    // les couches du DESSOUS (sceau par défaut, timbre) ; l'icône est
    // posée dans leur rond au dessin (voir ObjectIcon).
    final List<IconLayer>? defaultSeal = _designs[ObjectKind.rubric]!['default'];
    for (final MapEntry<String, String> icon in _globalIcons.entries) {
      _designs[ObjectKind.rubricTemplate]![icon.key] = stamp;
      if (defaultSeal != null) _designs[ObjectKind.rubric]![icon.key] = defaultSeal;
      // Pins : l'icône, sur son fond si elle en a un
      final String? pinBack = pinBacks[icon.key];
      _designs[ObjectKind.pin]![icon.key] = [
        if (pinBack != null) (path: pinBack, colorable: true),
        (path: icon.value, colorable: true),
      ];
      if (pinBack != null) _transparentBacks[ObjectKind.pin]![icon.key] = pinBack;
    }

    // Designs de l'utilisateur : ceux qui ont une image hors de lib/
    for (final ObjectKind kind in [
      ObjectKind.folder,
      ObjectKind.note,
      ObjectKind.sheet,
      ObjectKind.rubric,
      ObjectKind.map,
      ObjectKind.pin,
    ]) {
      _userDesigns[kind] = {
        for (final MapEntry<String, List<IconLayer>> design in _designs[kind]!.entries)
          if (design.value.any((layer) => UserGraphism.isUserFile(layer.path))) design.key,
      };
    }
  }

  /// Les fonds des icônes globales pour les pins (ex. `pin_potion_1x`), par
  /// design (« global:potion »). Ils sont RETIRÉS de [files].
  static Map<String, String> _takePinBackgrounds(Map<String, String> files) {
    final Map<String, String> backs = {};
    for (final String design in _globalIcons.keys) {
      final String? path = files.remove('pin_${design.substring(globalPrefix.length)}_1x');
      if (path != null) backs[design] = path;
    }
    return backs;
  }

  /// Images .png du dossier [kind] de l'utilisateur : nom → chemin.
  static Future<Map<String, String>> _userFiles(String kind) async {
    final Directory dir = await UserGraphism.folder(kind);
    final Map<String, String> files = {};
    await for (final FileSystemEntity entity in dir.list()) {
      // (Sauf les fichiers déjà supprimés, encore visibles un moment sous
      // Windows : voir UserGraphism.isDeleted)
      if (entity is File &&
          entity.path.toLowerCase().endsWith('.png') &&
          !UserGraphism.isDeleted(entity.path)) {
        files[UserGraphism.nameOf(entity.path)] = entity.path;
      }
    }
    return files;
  }

  /// Designs en couches (dossiers, cartes, pins) : regroupe les
  /// images `<prefix>_<design>_<n>` par design, triées par numéro de
  /// couche. Retourne aussi, pour les designs qui ont un « x » après un
  /// numéro, l'image du fond qui peut être transparent (toujours
  /// coloriable : c'est son rond de couleur qui le rend transparent).
  ///
  /// Couche 1 (le fond) d'un design qui n'a pas la sienne :
  /// - un « d » devant le numéro (`_d2`) → le fond est l'image du design
  ///   par défaut, `<prefix>_default` ;
  /// - sinon → le fond commun, `<prefix>_background` (ou `<prefix>_fond`).
  /// Un « # » devant le numéro (`_#2`, `_d#2`) : couche non coloriable.
  /// `<prefix>_default` tout seul (sans numéro) est le design « default »,
  /// d'une seule couche.
  /// [onStand] (cartes) : `<prefix>_default` est le PIED, mis sous tous les
  /// designs sans couche 1 (même sans « d ») et sous tous ceux qui ont un
  /// « x » ; le fond commun (map_fond) ne sert qu'à ceux-ci.
  static ({Map<String, List<IconLayer>> designs, Map<String, String> transparentBacks})
      _layeredDesigns(String prefix, Map<String, String> files, {bool onStand = false}) {
    // « folder_rayures_2 » → design « rayures », couche 2 ;
    // « folder_étincelles_d#2 » → design « étincelles », couche 2, fond =
    // default, non coloriable. Les marques « d » et « # » se mettent dans
    // n'importe quel ordre. (.+ accepte un design contenant des « _ ».)
    // « map_mars_2x » → design « mars », couche 2, fond transparent possible.
    final RegExp pattern = RegExp('^${prefix}_(.+)_([d#]*)(\\d+)(x?)\$');
    final Map<String, Map<int, IconLayer>> layersByDesign = {};
    final Set<String> onDefault = {}; // designs posés sur le « default »
    final Set<String> withX = {}; // designs dont le fond peut être transparent
    for (final MapEntry<String, String> file in files.entries) {
      final RegExpMatch? match = pattern.firstMatch(file.key);
      if (match == null) continue;
      final String design = match.group(1)!;
      final String marks = match.group(2)!;
      layersByDesign.putIfAbsent(design, () => {})[int.parse(match.group(3)!)] =
          (path: file.value, colorable: !marks.contains('#'));
      if (marks.contains('d')) onDefault.add(design);
      if (match.group(4)!.isNotEmpty) withX.add(design);
    }
    // Globes créés par l'utilisateur (sans couche 1) : comme avec un « x »
    if (onStand) {
      for (final MapEntry<String, Map<int, IconLayer>> entry in layersByDesign.entries) {
        if (!entry.value.containsKey(1) &&
            entry.value.values.any((layer) => UserGraphism.isUserFile(layer.path))) {
          withX.add(entry.key);
        }
      }
    }

    // Les deux fonds possibles (null = image absente), coloriables
    IconLayer? back(String name) =>
        files.containsKey(name) ? (path: files[name]!, colorable: true) : null;
    final IconLayer? defaultBack = back('${prefix}_default');
    final IconLayer? commonBack = back('${prefix}_background') ?? back('${prefix}_fond');

    final Map<String, List<IconLayer>> designs = {
      // Le design par défaut : son image seule
      if (defaultBack != null && !layersByDesign.containsKey('default'))
        'default': [defaultBack],
    };
    final Map<String, String> transparentBacks = {};
    for (final MapEntry<String, Map<int, IconLayer>> entry in layersByDesign.entries) {
      final String design = entry.key;
      final bool hasX = withX.contains(design);
      final IconLayer? own = entry.value[1]; // la couche 1 du design

      // Le fond : la couche 1 du design, sinon l'un des fonds communs
      IconLayer? background = own;
      if (background == null) {
        if (onStand) {
          background = hasX ? commonBack : null; // (le pied : plus bas)
        } else {
          background = onDefault.contains(design) ? defaultBack : commonBack;
        }
      }
      if (hasX && background != null) {
        background = (path: background.path, colorable: true);
        transparentBacks[design] = background.path;
      }

      designs[design] = [
        // Cartes : le pied, sauf sous une icône complète (couche 1 sans « x »)
        if (onStand && (hasX || own == null)) ?defaultBack,
        ?background,
        for (final int n in entry.value.keys.toList()..sort())
          if (n != 1) entry.value[n]!,
      ];
    }
    return (designs: designs, transparentBacks: transparentBacks);
  }

  /// Designs « complétés par le default » des fiches et des notes
  /// ([prefix] = 'sheet' ou 'note' ; voir la règle dans la doc de la
  /// classe) :
  /// - « default » : `<prefix>_default_1`, _2, _3… (toutes ses couches) ;
  /// - les autres : les couches du default qui manquent EN DESSOUS de leur
  ///   plus petit numéro, puis leurs propres couches ; et si une couche
  ///   finit par `_end`, `<prefix>_default_2` par-dessus tout (le cadre
  ///   des fiches).
  /// Un « # » devant le numéro : couche non coloriable (comme ailleurs).
  static Map<String, List<IconLayer>> _completedDesigns(
      String prefix, Map<String, String> files) {
    // « sheet_sun_3 » → design « sun », couche 3 ;
    // « sheet_lune_#4_end » → design « lune », couche 4, non coloriable,
    // avec le cadre par-dessus.
    final RegExp pattern = RegExp('^${prefix}_(.+)_(#?)(\\d+)(_end)?\$');
    final Map<String, Map<int, IconLayer>> layersByDesign = {};
    final Set<String> withFrame = {}; // designs qui ont une couche « _end »
    for (final MapEntry<String, String> file in files.entries) {
      final RegExpMatch? match = pattern.firstMatch(file.key);
      if (match == null) continue;
      final String design = match.group(1)!;
      layersByDesign.putIfAbsent(design, () => {})[int.parse(match.group(3)!)] =
          (path: file.value, colorable: match.group(2)!.isEmpty);
      if (match.group(4) != null) withFrame.add(design);
    }

    // Les couches du default, par numéro (vide si absentes)
    final Map<int, IconLayer> defaults = layersByDesign['default'] ?? {};

    /// Les couches de [layers] triées par numéro (fond d'abord).
    List<IconLayer> sorted(Map<int, IconLayer> layers) =>
        [for (final int n in layers.keys.toList()..sort()) layers[n]!];

    final Map<String, List<IconLayer>> designs = {};
    for (final MapEntry<String, Map<int, IconLayer>> entry in layersByDesign.entries) {
      if (entry.key == 'default') {
        designs['default'] = sorted(entry.value);
        continue;
      }
      // Plus petit numéro du design (ex. 3 pour sheet_sun_3)
      final int smallest = entry.value.keys.reduce((a, b) => a < b ? a : b);
      designs[entry.key] = [
        // En dessous : les couches du default de numéro 1 → smallest - 1
        for (int n = 1; n < smallest; n++) ?defaults[n],
        // Puis ses propres couches
        ...sorted(entry.value),
        // « _end » : le cadre (sheet_default_2) par-dessus tout
        if (withFrame.contains(entry.key)) ?defaults[2],
      ];
    }
    return designs;
  }

  /// Designs des rubriques (voir les règles dans la doc de la classe) :
  /// - `rubric_sceau_<design>` (ou `_#`) : sceau d'une seule image ;
  /// - `rubric_sceau_<design>_<n>` : sceau en couches (sans couche 1 :
  ///   rubric_sceau_default dessous) ;
  /// - `rubric_<design>_<n>` : icône complète.
  /// rubric_scroll et rubric_ribbon ne sont pas des designs.
  static Map<String, List<IconLayer>> _rubricDesigns(Map<String, String> files) {
    _rubricTypes.clear();
    // « rubric_sceau_lune_#2 » → sceau « lune », couche 2, non coloriable
    final RegExp sealLayer = RegExp(r'^rubric_sceau_(.+)_(#?)(\d+)$');
    // « rubric_sceau_lune » ou « rubric_sceau_lune_# » → sceau d'une image
    final RegExp singleSeal = RegExp(r'^rubric_sceau_(.+?)(_#)?$');
    // « rubric_lune_2 » → icône complète « lune », couche 2
    final RegExp fullLayer = RegExp(r'^rubric_(.+)_(#?)(\d+)$');

    // Couches trouvées, par design (numéro → couche)
    final Map<String, Map<int, IconLayer>> sealLayers = {};
    final Map<String, Map<int, IconLayer>> fullLayers = {};
    final Map<String, List<IconLayer>> designs = {};

    for (final MapEntry<String, String> file in files.entries) {
      final String name = file.key;
      if (!name.startsWith('rubric_') || name == 'rubric_scroll' || name == 'rubric_ribbon') continue;
      // L'ordre des tests compte : un sceau en couches ressemble aussi à
      // un sceau d'une image et à une icône complète
      RegExpMatch? match = sealLayer.firstMatch(name);
      if (match != null) {
        sealLayers.putIfAbsent(match.group(1)!, () => {})[int.parse(match.group(3)!)] =
            (path: file.value, colorable: match.group(2)!.isEmpty);
        continue;
      }
      match = singleSeal.firstMatch(name);
      if (match != null) {
        designs[match.group(1)!] = [(path: file.value, colorable: match.group(2) == null)];
        continue;
      }
      match = fullLayer.firstMatch(name);
      if (match != null) {
        fullLayers.putIfAbsent(match.group(1)!, () => {})[int.parse(match.group(3)!)] =
            (path: file.value, colorable: match.group(2)!.isEmpty);
      }
    }

    /// Les couches de [layers] triées par numéro (fond d'abord).
    List<IconLayer> sorted(Map<int, IconLayer> layers) =>
        [for (final int n in layers.keys.toList()..sort()) layers[n]!];

    // Le sceau par défaut (rubric_sceau_default), s'il existe
    final IconLayer? defaultSeal = designs['default']?.firstOrNull;

    // Sceaux en couches : sans couche 1, le sceau par défaut dessous
    for (final MapEntry<String, Map<int, IconLayer>> entry in sealLayers.entries) {
      designs[entry.key] = [
        if (!entry.value.containsKey(1)) ?defaultSeal,
        ...sorted(entry.value),
      ];
    }
    // Icônes complètes
    for (final MapEntry<String, Map<int, IconLayer>> entry in fullLayers.entries) {
      designs[entry.key] = sorted(entry.value);
      _rubricTypes[entry.key] = RubricDesignType.full;
    }
    return designs;
  }

  /// Nom lisible : les caractères spéciaux (accents, « # »…) peuvent être
  /// encodés dans la liste des images (« %C3%A9 » pour « é », « %23 »
  /// pour « # »).
  static String _decode(String text) {
    try {
      return Uri.decodeComponent(text);
    } catch (_) {
      return text; // déjà lisible
    }
  }


  //////////////////////////////////////////////////////
  //                   ACCESSEURS                     //
  //////////////////////////////////////////////////////

  /// Le type a-t-il plusieurs designs possibles ? (Pas les templates, les
  /// dictionnaires, les calendriers, les frises ni les scènes.)
  static bool hasDesigns(ObjectKind kind) =>
      kind != ObjectKind.sheetTemplate &&
      kind != ObjectKind.dictionary &&
      kind != ObjectKind.calendar &&
      kind != ObjectKind.timeline &&
      kind != ObjectKind.scene;

  /// Noms des designs d'un type : « default » d'abord, puis les autres par
  /// ordre alphabétique, puis les icônes globales. (Vide pour les
  /// templates de fiche.)
  /// Cartes : le globe des nouvelles cartes d'abord ; le pied seul n'est
  /// pas dans la liste (on ne peut plus le choisir), mais [layers] sait
  /// toujours le dessiner, pour les anciennes cartes.
  static List<String> designs(ObjectKind kind) {
    final List<String> list = (_designs[kind]?.keys.toList() ?? [])..sort();
    if (kind == ObjectKind.map) {
      const String first = MapModel.defaultIconDesign;
      return [
        if (list.contains(first)) first,
        ...list.where((design) => design != first && design != MapModel.standOnlyDesign),
      ];
    }
    return [
      if (list.contains('default')) 'default',
      ...list.where((design) => design != 'default' && !_globalIcons.containsKey(design)),
      ...list.where(_globalIcons.containsKey),
    ];
  }

  /// L'image de l'icône globale d'un design « global:… » (null si ce n'en
  /// est pas un, ou si l'image n'existe plus).
  static String? globalIcon(String design) => _globalIcons[design];

  /// Les designs ajoutés par l'utilisateur (les seuls supprimables).
  static List<String> userDesigns(ObjectKind kind) =>
      designs(kind).where((design) => isUserDesign(kind, design)).toList();

  /// Le design vient-il de l'utilisateur ?
  static bool isUserDesign(ObjectKind kind, String design) =>
      _userDesigns[kind]?.contains(design) ?? false;

  /// La sorte d'un design de rubrique (sceau simple si inconnu).
  static RubricDesignType rubricType(String design) =>
      _rubricTypes[design] ?? RubricDesignType.seal;

  /// Les couches d'un design, du fond vers l'avant. Design inconnu (image
  /// supprimée…) → le premier design disponible.
  /// Rubriques : sans le rouleau ni le ruban (ajoutés au dessin, sauf
  /// pour une icône complète).
  static List<IconLayer> layers(ObjectKind kind, String design) {
    final Map<String, List<IconLayer>> designs = _designs[kind] ?? const {};
    if (designs.containsKey(design)) return designs[design]!;
    final List<String> names = IconCatalog.designs(kind);
    return names.isEmpty ? const [] : designs[names.first]!;
  }

  /// Le design existe-t-il ? (Sinon, c'est le premier design qui est
  /// dessiné : voir [layers].)
  static bool exists(ObjectKind kind, String design) =>
      _designs[kind]?.containsKey(design) ?? false;

  /// Nombre de couleurs à choisir pour un design : une par couche
  /// COLORIABLE (dossiers, fiches, cartes, pins, rubriques complètes) ;
  /// autres rubriques : le rouleau + le ruban + les couches coloriables du
  /// sceau ; une pour les templates (le canva), les dictionnaires (la
  /// plume) et les calendriers (leur icône) :
  /// tous les types sans designs.
  static int colorCount(ObjectKind kind, String design) {
    if (!hasDesigns(kind)) return 1;
    final int colorableLayers = layers(kind, design).where((layer) => layer.colorable).length;
    if (kind == ObjectKind.rubric && hasScrollAndRibbon(design)) {
      return 2 + colorableLayers; // rouleau, ruban, puis le sceau
    }
    return colorableLayers;
  }

  /// La couleur numéro [index] du design est-elle celle d'un fond qui peut
  /// être transparent ? (Cartes et pins, « x » dans le nom.)
  static bool canBeTransparent(ObjectKind kind, String design, int index) {
    final String? background = _transparentBacks[kind]?[design];
    if (background == null) return false;
    // Les couleurs suivent l'ordre des couches coloriables
    final List<IconLayer> colorable =
        layers(kind, design).where((layer) => layer.colorable).toList();
    return index < colorable.length && colorable[index].path == background;
  }

  /// Le design de carte a-t-il le pied ? (Tous sauf les icônes complètes.)
  static bool hasMapStand(String design) {
    final String? stand = layers(ObjectKind.map, MapModel.standOnlyDesign).firstOrNull?.path;
    return layers(ObjectKind.map, design).firstOrNull?.path == stand;
  }

  /// Le design de rubrique a-t-il le rouleau et le ruban ? (Tous sauf les
  /// icônes complètes.) Design inconnu → comme le premier design.
  static bool hasScrollAndRibbon(String design) {
    final String real = exists(ObjectKind.rubric, design)
        ? design
        : (designs(ObjectKind.rubric).firstOrNull ?? design);
    return rubricType(real) != RubricDesignType.full;
  }

  /// Nom affiché d'un design : « default » → « Par défaut », sinon le
  /// nom avec une majuscule (« sun » → « Sun », « global:potion » →
  /// « Potion »).
  static String label(String design) {
    if (design == 'default') return 'Par défaut';
    if (design.startsWith(globalPrefix)) design = design.substring(globalPrefix.length);
    if (design.isEmpty) return design;
    return design[0].toUpperCase() + design.substring(1).replaceAll('_', ' ');
  }
}
