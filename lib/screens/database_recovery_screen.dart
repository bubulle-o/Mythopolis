import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/services/database_backup.dart';
import 'package:mythopolis/utils/theme_assets.dart';

//////////////////////////////////////////////////////
//          BASE ABÎMÉE AU DÉMARRAGE                //
//////////////////////////////////////////////////////

/// Affichée À LA PLACE de l'appli quand la base de données ne s'ouvre pas
/// (voir DatabaseBackup.check, appelé dans main.dart). Trois choix :
/// - repartir de la dernière copie de secours ;
/// - repartir d'une base vide ;
/// - quitter (rien n'est touché, la question revient au prochain lancement).
/// Dans les deux premiers cas, la base abîmée est gardée sous un autre nom.
///
/// Appli à part (sans les providers) : tant que la base n'est pas
/// réparée, rien d'autre ne peut fonctionner.
class DatabaseRecoveryApp extends StatelessWidget {
  const DatabaseRecoveryApp({
    super.key,
    required this.error,
    required this.hasBackup,
    required this.onReady,
  });

  /// Erreur rencontrée à l'ouverture (affichée en petit, pour comprendre).
  final String error;

  /// Vrai s'il existe une copie de secours (sinon le bouton est caché).
  final bool hasBackup;

  /// Appelé quand la base est de nouveau utilisable : lance l'appli.
  final Future<void> Function() onReady;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mythopolis',
      theme: kDarkThemeData, // appli en thème sombre
      home: _RecoveryScreen(error: error, hasBackup: hasBackup, onReady: onReady),
    );
  }
}

class _RecoveryScreen extends StatefulWidget {
  const _RecoveryScreen({
    required this.error,
    required this.hasBackup,
    required this.onReady,
  });

  final String error;
  final bool hasBackup;
  final Future<void> Function() onReady;

  @override
  State<_RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<_RecoveryScreen> {
  late bool _hasBackup = widget.hasBackup;
  bool _busy = false;   // restauration en cours : boutons grisés
  String? _message;     // message après un essai raté

  /// Repartir de la dernière copie saine.
  Future<void> _restore() async {
    setState(() => _busy = true);
    if (await DatabaseBackup.restoreLatest()) {
      await widget.onReady(); // l'appli remplace cet écran
      return;
    }
    // Aucune copie utilisable : il reste la base vide ou quitter
    if (!mounted) return;
    setState(() {
      _busy = false;
      _hasBackup = false;
      _message = "Aucune copie de secours n'a pu être ouverte.";
    });
  }

  /// Repartir d'une base vide (la base abîmée est gardée à part).
  Future<void> _startEmpty() async {
    setState(() => _busy = true);
    if (await DatabaseBackup.startEmpty()) {
      await widget.onReady();
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = "Impossible de créer une nouvelle base.";
    });
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Titre neutre : la base peut être abîmée, mais l'erreur peut
                // aussi venir d'une mise à jour de l'appli ratée (la base
                // est alors intacte : voir le détail de l'erreur en bas)
                Text("Impossible d'ouvrir tes données", style: text.headlineSmall),
                const SizedBox(height: 16),
                Text(
                  "La base de données est peut-être abîmée, ou la mise à jour "
                  "de l'appli a échoué. "
                  '${_hasBackup ? 'Tu peux repartir de la dernière copie de secours '
                      "(faite à un lancement précédent), ou d'une base vide. "
                      : "Il n'y a pas de copie de secours utilisable : tu peux "
                          "repartir d'une base vide. "}'
                  "Si tu n'es pas sûr, choisis « Quitter » : rien n'est modifié.",
                ),
                const SizedBox(height: 8),
                const Text(
                  "L'ancienne base n'est jamais supprimée : elle est gardée "
                  'à part (database_abimee_…), dans le dossier de l\'appli.',
                ),
                if (_message != null) ...[
                  const SizedBox(height: 16),
                  Text(_message!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 24),
                if (_busy)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (_hasBackup)
                    FilledButton(
                      onPressed: _restore,
                      child: const Text('Repartir de la dernière copie'),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _startEmpty,
                    child: const Text("Repartir d'une base vide"),
                  ),
                  const SizedBox(height: 8),
                  // Rien n'est touché : la question revient au prochain lancement
                  TextButton(
                    onPressed: () => exit(0),
                    child: const Text('Quitter'),
                  ),
                ],
                const SizedBox(height: 24),
                // Détail technique, en petit (utile pour comprendre le problème)
                Text('Erreur : ${widget.error}', style: text.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
