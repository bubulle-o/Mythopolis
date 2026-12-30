import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:shared_preferences/shared_preferences.dart';


//////////////////////////////////////////////////////
//                    PROVIDER                      //
//////////////////////////////////////////////////////

/// Gère les préférences globales de l'application (thème, tri…) et
/// notifie l'UI à chaque changement.
///
/// Les choix sont MÉMORISÉS (shared_preferences : un petit fichier de
/// réglages propre à l'appli) et rechargés au démarrage par [load].
class SettingsProvider extends ChangeNotifier {

  // Noms des réglages dans le fichier
  static const String _themeKey = 'theme';
  static const String _sortKey = 'sortMode';
  static const String _tutorialKey = 'showTutorial';

  /// Lit les réglages mémorisés. À appeler une fois au démarrage, avant
  /// d'afficher l'appli (main.dart). Valeur inconnue ou absente : défaut.
  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // Thème bloqué (voir [themeLocked]) : on garde le sombre, on ne lit
    // pas le thème mémorisé.
    if (!themeLocked) {
      appTheme = AppTheme.values.firstWhere(
        (t) => t.name == prefs.getString(_themeKey),
        orElse: () => AppTheme.light,
      );
    }
    currentTheme = appTheme;
    sortMode = SortMode.values.firstWhere(
      (m) => m.name == prefs.getString(_sortKey),
      orElse: () => SortMode.category,
    );
    showTutorial = prefs.getBool(_tutorialKey) ?? true;
    isTutorialHidden = !showTutorial;
  }


  //////////////////////////////////////////////////////
  //                     THÈME                        //
  //////////////////////////////////////////////////////

  /// THÈME BLOQUÉ : l'appli reste toujours en thème sombre, et on ne
  /// peut plus en changer (les ronds des paramètres sont grisés).
  /// Tout le code du thème clair est gardé : pour le réactiver, il suffit
  /// de mettre `false` ici.
  static const bool themeLocked = true;

  // Thème actif — sombre (bloqué, voir [themeLocked])
  AppTheme appTheme = AppTheme.dark;

  /// COPIE du thème actif, lisible PARTOUT sans `context` (ex. dans les
  /// services, pour les couleurs par défaut d'un nouvel objet : voir
  /// default_icon_colors.dart). Tenue à jour par [load] et [setTheme].
  static AppTheme currentTheme = AppTheme.dark;

  /// Change le thème de l'application, le mémorise et notifie l'UI.
  /// Ne fait rien tant que le thème est bloqué.
  Future<void> setTheme(AppTheme theme) async {
    if (themeLocked) return;
    appTheme = theme;
    currentTheme = theme;
    notifyListeners();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, theme.name);
  }


  //////////////////////////////////////////////////////
  //                      TRI                         //
  //////////////////////////////////////////////////////

  // Tri du contenu des dossiers — par catégorie par défaut
  SortMode sortMode = SortMode.category;

  /// Change le tri (le même pour tous les dossiers), le mémorise et
  /// notifie l'UI.
  Future<void> setSortMode(SortMode mode) async {
    sortMode = mode;
    notifyListeners();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortKey, mode.name);
  }


  //////////////////////////////////////////////////////
  //                    TUTORIEL                      //
  //////////////////////////////////////////////////////

  /// Le dossier « Tutoriel » et ses exemples sont-ils montrés à l'accueil ?
  /// (Masqués, ils restent dans la base : on peut les remontrer.)
  bool showTutorial = true;

  /// Montre ou masque le tutoriel, le mémorise et notifie l'UI.
  Future<void> setShowTutorial(bool show) async {
    showTutorial = show;
    isTutorialHidden = !show; // (pour les listes de choix : voir isOffered)
    notifyListeners();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tutorialKey, show);
  }
}
