import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/models/rubric_template.dart';
import 'package:mythopolis/providers/rubric_provider.dart';
import 'package:mythopolis/screens/widgets/object_icons.dart';
import 'package:mythopolis/services/rubric_template_service.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Fenêtre « Nouvelle rubrique » : un nom + le choix d'une template de
/// rubrique, puis « Créer ». S'il n'y a encore aucune template de
/// rubrique, un message explique où en créer une.
/// (Apparence provisoire : widgets Flutter simples.)
class CreateRubricDialog extends StatefulWidget {
  final String parentFolder;

  const CreateRubricDialog({super.key, required this.parentFolder});

  /// Retourne l'ID de la rubrique créée, ou null si annulé.
  static Future<String?> show(BuildContext context, String parentFolder) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) => CreateRubricDialog(parentFolder: parentFolder),
    );
  }

  @override
  State<CreateRubricDialog> createState() => _CreateRubricDialogState();
}

class _CreateRubricDialogState extends State<CreateRubricDialog> {
  final TextEditingController _nameController = TextEditingController();

  // Templates de rubrique, lues une fois à l'ouverture (sans celle du
  // tutoriel s'il est masqué : voir isOffered)
  late final Future<List<RubricTemplate>> _templates = RubricTemplateService()
      .getAllTemplates()
      .then((all) => all.where((template) => isOffered(template.id)).toList());

  String? _selectedTemplateId; // template choisie (null = aucune)
  String? _error;              // message sous les champs
  bool _isCreating = false;    // pendant la création : pas de double clic

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  /// « Créer » : vérifie qu'une template est choisie, crée la rubrique,
  /// ferme la fenêtre en renvoyant son ID.
  Future<void> _create() async {
    if (_isCreating) return;
    final String? templateId = _selectedTemplateId;
    if (templateId == null) {
      setState(() => _error = 'Choisis une template.');
      return;
    }
    setState(() => _isCreating = true);
    try {
      final String id = await context
          .read<RubricProvider>()
          .createRubric(_nameController.text, widget.parentFolder, templateId);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = errorMessage(e);
          _isCreating = false;
        });
      }
    }
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<RubricTemplate>>(
      future: _templates,
      builder: (context, snapshot) {
        final List<RubricTemplate>? templates = snapshot.data;

        // Pas encore lues : petite roue
        if (templates == null) {
          return const AlertDialog(content: SizedBox(height: 80, child: Center(child: CircularProgressIndicator())));
        }

        // Aucune template : message
        if (templates.isEmpty) {
          return AlertDialog(
            title: const Text('Nouvelle rubrique'),
            content: const Text(
              "Crée d'abord une template de rubrique (onglet Templates de l'accueil).",
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
            ],
          );
        }

        return AlertDialog(
          title: const Text('Nouvelle rubrique'),
          content: SizedBox(
            width: 360,
            height: 360,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _nameController,
                  autofocus: true,
                  decoration: const InputDecoration(hintText: 'Nom de la rubrique'),
                  onSubmitted: (_) => _create(), // touche Entrée
                ),
                const SizedBox(height: 16),
                const Text('Template'),
                // Liste des templates : un clic la choisit
                Expanded(
                  child: ListView(
                    children: [
                      for (final RubricTemplate template in templates)
                        ListTile(
                          leading: objectIconOf(template, size: 40), // sa propre icône
                          title: Text(template.name),
                          selected: template.id == _selectedTemplateId,
                          onTap: () => setState(() {
                            _selectedTemplateId = template.id;
                            _error = null;
                          }),
                        ),
                    ],
                  ),
                ),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
            TextButton(onPressed: _isCreating ? null : _create, child: const Text('Créer')),
          ],
        );
      },
    );
  }
}
