import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/providers/sheet_provider.dart';
import 'package:mythopolis/services/page_service.dart';
import 'package:mythopolis/services/sheet_template_service.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import 'package:provider/provider.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Fenêtre « Nouvelle fiche » : un nom + le choix d'une template
/// (miniature de sa 1re page + nom). « Créer » fait la fiche avec une
/// copie de la 1re page de la template, dans le dossier [parentFolder].
class CreateSheetDialog extends StatefulWidget {
  final String parentFolder;

  const CreateSheetDialog({super.key, required this.parentFolder});

  /// Retourne l'ID de la fiche créée, ou null si annulé.
  static Future<String?> show(BuildContext context, String parentFolder) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false, // un clic à côté ne perd pas la saisie
      builder: (context) => CreateSheetDialog(parentFolder: parentFolder),
    );
  }

  @override
  State<CreateSheetDialog> createState() => _CreateSheetDialogState();
}

/// Une template et sa 1re page (pour la miniature).
typedef _TemplateChoice = ({SheetTemplate template, PageModel? firstPage});

class _CreateSheetDialogState extends State<CreateSheetDialog> {
  final TextEditingController _nameController = TextEditingController();

  // Templates disponibles, chargées une fois à l'ouverture
  late final Future<List<_TemplateChoice>> _templates = _loadTemplates();

  String? _selectedTemplateId;
  String? _error;
  bool _isCreating = false;

  // Anti double-clic : « Créer » bloqué 0,5 s après un clic (voir ClickCooldown)
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void dispose() {
    _nameController.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  /// Toutes les templates, chacune avec sa 1re page. (Sans celle du tutoriel
  /// s'il est masqué : voir isOffered.)
  Future<List<_TemplateChoice>> _loadTemplates() async {
    final List<SheetTemplate> templates = await SheetTemplateService().getAllTemplates();
    final List<_TemplateChoice> choices = [];
    for (final SheetTemplate template in templates) {
      if (!isOffered(template.id)) continue;
      final pages = await PageService().getPagesFromTemplate(template.id);
      choices.add((template: template, firstPage: pages.firstOrNull));
    }
    return choices;
  }

  /// Nom rempli et template choisie : « Créer » devient actif.
  bool get _canCreate =>
      !_isCreating && _nameController.text.trim().isNotEmpty && _selectedTemplateId != null;

  Future<void> _create() async {
    setState(() {
      _isCreating = true;
      _error = null;
    });
    try {
      final String id = await context.read<SheetProvider>().createSheet(
            _nameController.text,
            widget.parentFolder,
            _selectedTemplateId!,
          );
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      // Affiché dans la fenêtre (ex. template sans page)
      setState(() {
        _error = errorMessage(e);
        _isCreating = false;
      });
    }
  }


  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Nouvelle fiche'),
      content: SizedBox(
        width: 520,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Nom de la fiche'),
              onChanged: (_) => setState(() {}),
              // Touche Entrée : crée la fiche si nom ET template sont choisis
              onSubmitted: (_) {
                if (_canCreate) _cooldown.run(_create);
              },
            ),
            const SizedBox(height: 16),
            const Text('Template'),
            const SizedBox(height: 8),
            Expanded(child: _buildTemplateGrid()),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: TextStyle(color: MenuLook.theme(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        // Grisé si nom/template manquent OU pendant le blocage anti double-clic
        ListenableBuilder(
          listenable: _cooldown,
          builder: (context, _) => FilledButton(
            onPressed: _canCreate && !_cooldown.isBlocked
                ? () => _cooldown.run(_create)
                : null,
            child: const Text('Créer'),
          ),
        ),
      ],
    );
  }

  /// Grille des templates : miniature de la 1re page + nom.
  Widget _buildTemplateGrid() {
    return FutureBuilder<List<_TemplateChoice>>(
      future: _templates,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Erreur : ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final choices = snapshot.data!;
        if (choices.isEmpty) {
          return const Center(
            child: Text("Aucune template : crée d'abord une template depuis l'accueil."),
          );
        }

        return GridView.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 130,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.7, // miniature verticale + nom dessous
          ),
          itemCount: choices.length,
          itemBuilder: (context, index) => _buildTemplateTile(choices[index]),
        );
      },
    );
  }

  /// Une case : miniature (bordure colorée si choisie) + nom.
  Widget _buildTemplateTile(_TemplateChoice choice) {
    final ColorScheme colors = MenuLook.theme(context).colorScheme;
    final SheetTemplate template = choice.template;
    final bool isSelected = template.id == _selectedTemplateId;
    final String? background = choice.firstPage?.backgroundPath;

    return InkWell(
      onTap: () => setState(() => _selectedTemplateId = template.id),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: template.canvasWidth / template.canvasHeight,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: isSelected ? colors.primary : colors.outlineVariant,
                      width: isSelected ? 3 : 1,
                    ),
                  ),
                  child: background == null
                      ? null
                      : Image.file(
                          File(background),
                          fit: BoxFit.cover,
                          cacheWidth: 240, // décodée en petit
                          // Fond introuvable : image « introuvable »
                          errorBuilder: imageNotFoundBuilder,
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            template.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
          ),
        ],
      ),
    );
  }
}
