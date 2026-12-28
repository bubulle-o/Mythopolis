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
import 'package:mythopolis/providers/text_zone_provider.dart';
import 'package:mythopolis/services/storage_maintenance.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/services/user_graphism.dart';
import 'package:mythopolis/screens/database_recovery_screen.dart';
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
import 'package:flutter/material.dart' as old_material show DefaultMaterialLocalizations;


Future<void> main() async {
  // Obligatoire avant d'utiliser un plugin (réglages) avant runApp
  WidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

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
/// on remplacerait l'une des deux copies gardées par un doublon).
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

  runApp(
    MultiProvider(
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
      ],
      child: const MyApp(),
    ),
  );

  // L'appli est affichée. Ensuite, en arrière-plan (sans faire attendre) :
  // 1. la copie de secours de la base (les 2 dernières sont gardées),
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
      home: HomeScreen(),
    );
  }
}
