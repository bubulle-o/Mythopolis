import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:mythopolis/models/page_model.dart';
import 'package:mythopolis/services/page_service.dart';


//////////////////////////////////////////////////////
//                 WIDGET PRINCIPAL                 //
//////////////////////////////////////////////////////

/// Choix d'une page de template à ajouter à une fiche : miniatures des
/// pages ACTUELLES de la template, numérotées. Retourne l'ID de la page
/// choisie, ou null si annulé.
class TemplatePagePickerDialog extends StatelessWidget {
  final String templateId;
  final int canvasWidth;
  final int canvasHeight;

  const TemplatePagePickerDialog({
    super.key,
    required this.templateId,
    required this.canvasWidth,
    required this.canvasHeight,
  });

  static Future<String?> show(
    BuildContext context, {
    required String templateId,
    required int canvasWidth,
    required int canvasHeight,
  }) {
    return showDialog<String>(
      context: context,
      builder: (context) => TemplatePagePickerDialog(
        templateId: templateId,
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FramedDialog(
      title: const Text('Ajouter une page'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: FutureBuilder<List<PageModel>>(
          future: PageService().getPagesFromTemplate(templateId),
          builder: (context, snapshot) {
            if (snapshot.hasError) return Center(child: Text('Erreur : ${snapshot.error}'));
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

            final List<PageModel> pages = snapshot.data!;
            return GridView.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 130,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.7,
              ),
              itemCount: pages.length,
              itemBuilder: (context, index) => _buildPageTile(context, pages[index], index),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    );
  }

  /// Une case : miniature de la page + son numéro. Un clic la choisit.
  Widget _buildPageTile(BuildContext context, PageModel page, int index) {
    final String? background = page.backgroundPath;

    return InkWell(
      onTap: () => Navigator.pop(context, page.id),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: canvasWidth / canvasHeight,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: MenuLook.theme(context).colorScheme.outlineVariant),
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
          Text('Page ${index + 1}'),
        ],
      ),
    );
  }
}
