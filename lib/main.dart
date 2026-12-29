import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/providers/choice_zone_provider.dart';
import 'package:mythopolis/providers/map_provider.dart';
import 'package:mythopolis/providers/note_provider.dart';
import 'package:mythopolis/providers/page_provider.dart';
import 'package:mythopolis/providers/photo_zone_provider.dart';
import 'package:mythopolis/providers/rating_zone_provider.dart';
import 'package:mythopolis/providers/settings_provider.dart';
import 'package:mythopolis/providers/sheet_provider.dart';
import 'package:mythopolis/providers/sheet_template_provider.dart';
import 'package:mythopolis/providers/rubric_template_provider.dart';
import 'package:mythopolis/providers/rubric_provider.dart';
import 'package:mythopolis/providers/scene_provider.dart';
import 'package:mythopolis/providers/text_zone_provider.dart';
import 'package:mythopolis/services/storage_maintenance.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/services/tutorial_service.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/screens/database_recovery_screen.dart';
import 'package:mythopolis/utils/app_restart.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/icon_textures.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/route_observer.dart';
import 'package:mythopolis/utils/theme_assets.dart';
import 'package:provider/provider.dart';
import 'providers/folder_provider.dart';
import 'screens/home_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_quill/flutter_quill.dart';
// flutter_quill utilise encore l'ANCIEN paquet Material (flutter/material),
// différent de material_ui : ses fenêtres (choix de couleur…) cherchent
// les traductions de l'ancien paquet. On les fournit ici, sinon le bouton
// ne fait rien. (Import « déprécié » volontaire, d'où le ignore.)
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as old_material
    show DefaultMaterialLocalizations, Theme, ThemeData;


Future<void> main() async {
  // Obligatoire avant d'utiliser un plugin (réglages) avant runApp
  WidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  restartApp = _startApp; // pour « Restaurer une copie » (Paramètres)

  // Base de données : ouverte et vérifiée AVANT tout le reste
  final String? dbError = await DatabaseBackup.check();
  if (dbError != null) {
    // Base abîmée : écran de secours à la place de l'appli. Une fois la
    // base réparée (copie ou base vide), il lance l'appli normalement.
    runApp(DatabaseRecoveryApp(
      error: dbError,
      hasBackup: await DatabaseBackup.hasBackup(),
      onReady: _startApp,
    ));
    return;
  }
  // Base saine : l'appli s'affiche, PUIS la copie de secours est faite
  await _startApp(makeBackup: true);
}

/// Lance l'appli (base de données déjà ouverte et saine).
/// [makeBackup] : faire la copie de secours de la base une fois l'appli
/// affichée (pas après une restauration : la base EST déjà une copie, et
/// elle remplacerait la copie d'aujourd'hui).
/// Appelée aussi quand l'appli tourne déjà (voir restartApp).
Future<void> _startApp({bool makeBackup = false}) async {
  // Réglages mémorisés (thème, tri) lus AVANT d'afficher l'appli : elle
  // s'ouvre directement avec le bon thème
  final SettingsProvider settings = SettingsProvider();
  await settings.load();

  // Une seule fois : les designs perso des cartes passent aux rubriques
  // (les cartes n'ont plus de designs), AVANT de lister les designs
  try {
    await UserGraphism.moveMapDesignsToRubrics();
  } catch (_) {
    // (Un fichier bloqué : on réessaiera au prochain démarrage)
  }

  // Liste des designs d'icônes disponibles (d'après les noms des images)
  await IconCatalog.load();
  await IconTextures.load(); // doré et marbres des icônes

  // Au premier démarrage : le dossier « Tutoriel » (APRÈS les icônes, dont
  // il utilise les couleurs, et AVANT d'afficher l'accueil)
  try {
    await TutorialService().createIfMissing();
  } catch (e) {
    // Un tutoriel en panne ne doit jamais empêcher l'appli de s'ouvrir
    debugPrint('Tutoriel non créé : $e');
  }

  runApp(
    MultiProvider(
      // Clé toujours nouvelle : si l'appli tourne déjà (restauration d'une
      // copie), Flutter la reconstruit entièrement, sans rien garder de
      // l'ancienne (écrans ouverts, données en mémoire)
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider(create: (_) => FolderProvider()),
        ChangeNotifierProvider(create: (_) => NoteProvider()),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider(create: (_) => SheetTemplateProvider()),
        ChangeNotifierProvider(create: (_) => RubricTemplateProvider()),
        ChangeNotifierProvider(create: (_) => RubricProvider()),
        ChangeNotifierProvider(create: (_) => PageProvider()),
        ChangeNotifierProvider(create: (_) => TextZoneProvider()),
        ChangeNotifierProvider(create: (_) => PhotoZoneProvider()),
        ChangeNotifierProvider(create: (_) => RatingZoneProvider()),
        ChangeNotifierProvider(create: (_) => ChoiceZoneProvider()),
        ChangeNotifierProvider(create: (_) => SheetProvider()),
        ChangeNotifierProvider(create: (_) => MapProvider()),
        ChangeNotifierProvider(create: (_) => SceneProvider()),
      ],
      child: const MyApp(),
    ),
  );

  // L'appli est affichée. Ensuite, en arrière-plan (sans faire attendre) :
  // 1. la copie de secours de la base (une par jour, sur 10 jours),
  //    AVANT le ménage, pour copier la base telle qu'elle était ;
  // 2. le ménage des fichiers (doublons, inutilisés : voir StorageMaintenance).
  () async {
    if (makeBackup) await DatabaseBackup.makeBackup();
    await StorageMaintenance.run();
  }();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Thème clair / sombre de toute l'appli, selon le réglage
    final AppTheme theme = context.watch<SettingsProvider>().appTheme;

    return MaterialApp(
      title: 'Mythopolis',
      localizationsDelegates: [
        FlutterQuillLocalizations.delegate,
        // Traductions de l'ancien Material, pour les fenêtres de flutter_quill
        old_material.DefaultMaterialLocalizations.delegate,
      ],
      // Couleurs standard (listes, menus, fenêtres…) en clair et en sombre
      theme: kLightThemeData,
      darkTheme: kDarkThemeData,
      themeMode: theme == AppTheme.dark ? ThemeMode.dark : ThemeMode.light,
      // Prévient les fiches / templates quand ils redeviennent visibles,
      // pour qu'ils rechargent leurs pages et zones (voir route_observer.dart)
      navigatorObservers: [appRouteObserver],
      // Liens clairs dans tous les textes (thème sombre)
      builder: theme == AppTheme.dark ? withLightLinks : null,
      home: HomeScreen(),
    );
  }
}

/// Éclaircit les liens de TOUS les textes de l'appli (écrans et fenêtres).
///
/// flutter_quill prend la couleur de ses liens (`secondary`) dans le thème
/// de l'ANCIEN Material : il ne voit pas kDarkThemeData. On lui donne donc
/// ici un ancien thème, identique à celui qu'il prenait par défaut, avec
/// juste cette couleur changée.
Widget withLightLinks(BuildContext context, Widget? child) {
  final old_material.ThemeData base = old_material.ThemeData.light();
  return old_material.Theme(
    data: base.copyWith(
      colorScheme: base.colorScheme.copyWith(secondary: AppColors.darkLink),
    ),
    // L'ancien thème change aussi la couleur des icônes : on remet le vrai
    // thème de l'appli juste en dessous
    child: Theme(data: Theme.of(context), child: child!),
  );
}
