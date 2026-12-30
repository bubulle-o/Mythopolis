import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/click_cooldown.dart';


//////////////////////////////////////////////////////
//              RACCOURCIS CLAVIER                  //
//////////////////////////////////////////////////////

/// Les raccourcis clavier d'un écran :
/// - Ctrl+F → [onSearch] : ouvre la recherche ;
/// - Ctrl+E → [onToggleEdit] : passe de la lecture à l'édition, et retour ;
/// - Ctrl+N → [onAdd] : ouvre la fenêtre du bouton + ;
/// - Échap → [onEscape] : ferme la recherche, annule la sélection.
/// null : l'écran n'a pas ce raccourci (la touche garde son rôle normal).
///
/// Ils marchent où que soit le curseur, mais seulement si l'écran est
/// DEVANT : jamais à travers une fenêtre ou un menu ouvert.
class AppShortcuts extends StatefulWidget {
  final VoidCallback? onSearch;
  final VoidCallback? onToggleEdit;
  final VoidCallback? onAdd;
  final VoidCallback? onEscape;
  final Widget child;

  const AppShortcuts({
    super.key,
    this.onSearch,
    this.onToggleEdit,
    this.onAdd,
    this.onEscape,
    required this.child,
  });

  @override
  State<AppShortcuts> createState() => _AppShortcutsState();
}

class _AppShortcutsState extends State<AppShortcuts> {
  /// Touche appuyée deux fois de suite : la 2e est ignorée, comme un
  /// double-clic sur « Créer » (voir ClickCooldown).
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void initState() {
    super.initState();
    // Prévenu de TOUTES les touches, même si aucun champ n'a le curseur
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _cooldown.dispose();
    super.dispose();
  }

  /// Une touche vient de bouger. Répond true si c'était un raccourci d'ici.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false; // touche relâchée ou maintenue
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return false; // pas devant

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (widget.onEscape == null) return false;
      widget.onEscape!();
      return true;
    }

    // Ctrl seul (Ctrl + Alt = AltGr : « € » s'écrit avec AltGr + E)
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isShiftPressed) {
      return false;
    }
    final VoidCallback? action = switch (event.logicalKey) {
      LogicalKeyboardKey.keyF => widget.onSearch,
      LogicalKeyboardKey.keyE => widget.onToggleEdit,
      LogicalKeyboardKey.keyN => widget.onAdd,
      _ => null,
    };
    if (action == null) return false;
    _cooldown.run(() async {
      // Comme un clic sur le bouton : le champ où l'on écrivait perd d'abord
      // le curseur (certains champs s'enregistrent à ce moment-là)
      if (event.logicalKey == LogicalKeyboardKey.keyE) {
        FocusManager.instance.primaryFocus?.unfocus();
        await Future<void>.delayed(Duration.zero); // laisse le champ réagir
        if (!mounted) return;
      }
      action();
    });
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
