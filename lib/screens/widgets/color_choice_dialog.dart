import 'package:flutter_colorpicker/flutter_colorpicker.dart' show MaterialPicker;
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/utils/icon_textures.dart';


//////////////////////////////////////////////////////
//            FENÊTRE DE CHOIX DE COULEUR           //
//////////////////////////////////////////////////////

/// Choix d'une couleur, comme pour la couleur du texte :
/// 1. on clique sur une des couleurs Flutter (rouge, rose, violet…) ;
/// 2. on choisit une de ses nuances (claire → foncée) ;
/// ou on tape directement un code couleur (ex. FFC107).
/// Retourne la couleur choisie, ou null si annulé.
///
/// Avec [allowReset] : un bouton « Par défaut » en plus, qui retourne
/// [kNoColor] (enlever la couleur, ex. pour le texte d'une note).
/// Avec [allowTextures] : une ligne de ronds en haut (doré, marbre clair,
/// marbre sombre : voir IconTextures) ; un clic retourne Color(valeur de
/// la texture) (icônes, et couleur du texte / du fond dans les textes).
/// Avec [allowTransparent] (en plus de [allowTextures]) : un rond gris barré
/// au bout de cette ligne, qui retourne aussi [kNoColor] (fond transparent
/// d'une icône de carte ou d'un pin).
class ColorChoiceDialog extends StatefulWidget {
  final String title;
  final Color initial;
  final bool allowReset;
  final bool allowTextures;
  final bool allowTransparent;

  const ColorChoiceDialog({
    super.key,
    required this.title,
    required this.initial,
    this.allowReset = false,
    this.allowTextures = false,
    this.allowTransparent = false,
  });

  static Future<Color?> show(BuildContext context,
      {required String title,
      required Color initial,
      bool allowReset = false,
      bool allowTextures = false,
      bool allowTransparent = false}) {
    return showDialog<Color>(
      context: context,
      builder: (context) => ColorChoiceDialog(
          title: title,
          initial: initial,
          allowReset: allowReset,
          allowTextures: allowTextures,
          allowTransparent: allowTransparent),
    );
  }

  @override
  State<ColorChoiceDialog> createState() => _ColorChoiceDialogState();
}

class _ColorChoiceDialogState extends State<ColorChoiceDialog> {
  late Color _color = widget.initial;
  late final TextEditingController _codeController =
      TextEditingController(text: colorCode(widget.initial));

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  /// Nuance cliquée : nouvelle couleur, et son code dans le champ.
  void _onPicked(Color color) {
    setState(() {
      _color = color;
      _codeController.text = colorCode(color);
    });
  }

  /// Code tapé : appliqué dès qu'il est complet (6 chiffres hexadécimaux).
  void _onCodeTyped(String text) {
    final Color? color = parseColorCode(text);
    if (color != null) setState(() => _color = color);
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Les textures (si proposées) : un rond par texture, nom au
            // survol ; un clic la choisit et ferme
            if (widget.allowTextures) ...[
              Row(
                children: [
                  for (final IconTexture texture in IconTextures.all)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Tooltip(
                        message: texture.label,
                        child: InkWell(
                          onTap: () => Navigator.pop(context, Color(texture.value)),
                          customBorder: const CircleBorder(),
                          child: TextureSwatch(texture: texture, size: 32),
                        ),
                      ),
                    ),
                  // Fond transparent (seulement si demandé)
                  if (widget.allowTransparent)
                    Tooltip(
                      message: 'Transparent',
                      child: InkWell(
                        onTap: () => Navigator.pop(context, kNoColor),
                        customBorder: const CircleBorder(),
                        child: const TransparentDot(size: 32),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            // Les couleurs Flutter, puis les nuances de celle cliquée
            SizedBox(
              height: 340,
              child: MaterialPicker(
                pickerColor: _color,
                onColorChanged: _onPicked,
                portraitOnly: true,
              ),
            ),
            const SizedBox(height: 12),
            // Code couleur + aperçu
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    maxLength: 7,
                    decoration: const InputDecoration(
                      labelText: 'Code couleur (RVB)',
                      prefixText: '#',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: _onCodeTyped,
                    onSubmitted: (_) => Navigator.pop(context, _color),
                  ),
                ),
                const SizedBox(width: 12),
                ColorSwatchBox(color: _color, size: 40),
              ],
            ),
          ],
        ),
      ),
      actions: [
        // « Par défaut » : enlève la couleur (seulement si demandé)
        if (widget.allowReset)
          TextButton(
            onPressed: () => Navigator.pop(context, kNoColor),
            child: const Text('Par défaut'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _color),
          child: const Text('Valider'),
        ),
      ],
    );
  }
}


//////////////////////////////////////////////////////
//                OUTILS RÉUTILISABLES              //
//////////////////////////////////////////////////////

/// Réponse du bouton « Par défaut » de ColorChoiceDialog : « pas de
/// couleur » (transparent pur, jamais proposé comme vraie couleur).
const Color kNoColor = Color(0x00000000);

/// Code RVB d'une couleur, sans « # » ni opacité (ex. "FFC107").
String colorCode(Color color) =>
    (color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

/// "FFC107" ou "#ffc107" → la couleur (opaque) ; null si le code est
/// incomplet ou invalide.
Color? parseColorCode(String text) {
  final String code = text.trim().replaceFirst('#', '');
  if (code.length != 6) return null;
  final int? value = int.tryParse(code, radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// Rond gris barré : « transparent » (voir [kNoColor]).
class TransparentDot extends StatelessWidget {
  final double size;

  const TransparentDot({super.key, this.size = 30});

  @override
  Widget build(BuildContext context) => Icon(Icons.block, size: size, color: Colors.grey);
}

/// Rond rempli d'une texture d'icône (doré, marbre…).
class TextureSwatch extends StatelessWidget {
  final IconTexture texture;
  final double size;
  final Color? borderColor;

  const TextureSwatch({super.key, required this.texture, this.size = 30, this.borderColor});

  @override
  Widget build(BuildContext context) {
    // Texture décodée petite (pas les 3840 px de l'image)
    final int pixels = (size * MediaQuery.devicePixelRatioOf(context) * 2).ceil();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        image: DecorationImage(
          image: ResizeImage(AssetImage(texture.asset), width: pixels),
          fit: BoxFit.cover,
        ),
        border: Border.all(color: borderColor ?? Colors.black45, width: 1.5),
      ),
    );
  }
}

/// Petit carré de couleur bordé (aperçu).
class ColorSwatchBox extends StatelessWidget {
  final Color color;
  final double size;

  const ColorSwatchBox({super.key, required this.color, this.size = 28});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.black45),
      ),
    );
  }
}

/// Ligne « libellé ........ [carré de couleur] » : un clic ouvre le choix
/// de couleur, [onChanged] reçoit la nouvelle couleur.
class ColorChoiceRow extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color> onChanged;

  const ColorChoiceRow({
    super.key,
    required this.label,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: ColorSwatchBox(color: color),
      onTap: () async {
        final Color? picked = await ColorChoiceDialog.show(context, title: label, initial: color);
        if (picked != null) onChanged(picked);
      },
    );
  }
}
