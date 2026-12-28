import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';


//////////////////////////////////////////////////////
//        CHAMP ENREGISTRÉ AUTOMATIQUEMENT          //
//////////////////////////////////////////////////////

/// Un champ de texte ou de nombre sans bouton « Valider » : chaque frappe
/// correcte appelle [onChanged].
///
/// Tant que ce qui est écrit n'est pas correct (vide, trop grand…), le
/// champ est souligné en rouge et rien n'est enregistré. Si on quitte le
/// champ dans cet état, il reprend sa dernière valeur correcte.
class AutoSaveField extends StatefulWidget {
  /// La valeur enregistrée.
  final String value;

  /// Ce texte est-il correct ? (Reçoit le texte sans espaces au bout.)
  final bool Function(String text) isValid;

  /// Nouvelle valeur correcte.
  final ValueChanged<String> onChanged;

  final double width;

  /// true : n'accepte que des chiffres (5 au plus), centrés.
  final bool digitsOnly;

  final String? hint;

  const AutoSaveField({
    super.key,
    required this.value,
    required this.isValid,
    required this.onChanged,
    required this.width,
    this.digitsOnly = false,
    this.hint,
  });

  /// Champ de texte : tout est accepté, sauf vide (à moins que
  /// [canBeEmpty]).
  AutoSaveField.text({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 220,
    this.hint,
    bool canBeEmpty = false,
  })  : digitsOnly = false,
        isValid = ((text) => canBeEmpty || text.isNotEmpty);

  /// Champ de nombre entier, entre 1 et [max]. [canBeEmpty] : vide = null.
  AutoSaveField.number({
    super.key,
    required int? value,
    required int max,
    required ValueChanged<int?> onChanged,
    this.width = 72,
    bool canBeEmpty = false,
  })  : value = value?.toString() ?? '',
        hint = null,
        digitsOnly = true,
        isValid = ((text) {
          if (text.isEmpty) return canBeEmpty;
          final int number = int.parse(text); // (des chiffres seulement)
          return number >= 1 && number <= max;
        }),
        onChanged = ((text) => onChanged(int.tryParse(text)));

  @override
  State<AutoSaveField> createState() => _AutoSaveFieldState();
}

class _AutoSaveFieldState extends State<AutoSaveField> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  /// La valeur a changé ailleurs, pendant qu'on n'écrit pas ici : on
  /// l'affiche.
  @override
  void didUpdateWidget(AutoSaveField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  /// Champ quitté : on remet la dernière valeur correcte (sans effet si
  /// ce qui est écrit est déjà enregistré).
  void _onFocusChange() {
    if (_focus.hasFocus || !mounted) return;
    setState(() => _controller.text = widget.value);
  }

  void _onTyped(String typed) {
    final String text = typed.trim();
    setState(() {}); // souligné en rouge ou non
    if (widget.isValid(text)) widget.onChanged(text);
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool valid = widget.isValid(_controller.text.trim());
    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        textAlign: widget.digitsOnly ? TextAlign.center : TextAlign.start,
        keyboardType: widget.digitsOnly ? TextInputType.number : TextInputType.text,
        inputFormatters: widget.digitsOnly
            ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)]
            : null,
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          // Erreur : trait rouge, sans message (hauteur du champ inchangée)
          error: valid ? null : const SizedBox.shrink(),
        ),
        onChanged: _onTyped,
      ),
    );
  }
}
