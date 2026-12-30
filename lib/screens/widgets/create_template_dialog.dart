import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/menu_frame.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/providers/sheet_template_provider.dart';
import 'package:mythopolis/screens/modify_template_screen.dart';
import 'package:mythopolis/services/sheet_template_service.dart';
import 'package:mythopolis/utils/enum.dart';
import 'package:mythopolis/utils/click_cooldown.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:provider/provider.dart';
import 'dart:ui' as ui;

/// Popup de choix du format d'un nouvelle template.
/// Trois modes : format prédéfini, dimensions personnalisées, image de fond.
/// Le mode retenu est celui de l'onglet actif au moment de valider.
class CreateTemplateDialog extends StatefulWidget {
  final String name; // le nom saisi dans la popup précédente
  const CreateTemplateDialog({super.key, required this.name});

  @override
  State<CreateTemplateDialog> createState() => _CreateTemplateDialogState();
}

class _CreateTemplateDialogState extends State<CreateTemplateDialog>
    with SingleTickerProviderStateMixin {

  late TabController _tabController;

  // Onglet 1 — format prédéfini
  CanvasFormat _preset = CanvasFormat.a4;
  bool _isPortrait = true;

  // Onglet 2 — dimensions personnalisées

  final TextEditingController _heightController = TextEditingController();
  final TextEditingController _widthController = TextEditingController();

  // Onglet 3 — image de fond
  String? _imagePath;
  String? _imageName;
  int _imageWidth = 0;
  int _imageHeight = 0;

  // Anti double-clic : « Créer » bloqué 0,5 s après un clic (voir ClickCooldown)
  final ClickCooldown _cooldown = ClickCooldown();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _heightController.dispose();
    _widthController.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  //////////////////////////////////////////////////////
  //                     BUILD                        //
  //////////////////////////////////////////////////////

  @override
  Widget build(BuildContext context) {
    
    // Fenêtre libre, dans le cadre des menus (bord doré, fond sombre)
    return FramedDialog.custom(
      child: SizedBox(
        width: 400,
        height: 450,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              // Titre en or (bleu nuit en thème clair)
              child: Text(widget.name, style: MenuLook.title(context)),
            ),
            const MenuDivider(), // trait doré sous le titre

            TabBar(
              controller: _tabController,
              tabs: [
                Tab(text: 'Prédéfini'),
                Tab(text: 'Sélecteur'),
                Tab(text: 'Image'),
              ],
            ),

            // Expanded donne au TabBarView la hauteur restante de la Column.
            // Sans lui, le TabBarView n'a aucune hauteur et Flutter plante.
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPresetTab(),
                  _buildSelector(),
                  _buildImageSelector()
                ],
              ),
            ),

            _buildActions(),
          ],
        ),
      ),
    );
  }

  //////////////////////////////////////////////////////
  //                 ONGLET PRÉDÉFINI                 //
  //////////////////////////////////////////////////////

  Widget _buildPresetTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          // Orientation
          RadioGroup<bool>(
            groupValue: _isPortrait,
            onChanged: (value) => setState(() => _isPortrait = value!),
            child: Column(
              children: [
                RadioListTile<bool>(title: Text('Portrait'), value: true),
                RadioListTile<bool>(title: Text('Paysage'), value: false),
              ],
            ),
          ),

          Divider(),

          // Formats : générés depuis l'enum, donc ajouter un format
          // dans CanvasFormat suffit à le faire apparaître ici.
          RadioGroup<CanvasFormat>(
            groupValue: _preset,
            onChanged: (value) => setState(() => _preset = value!),
            child: Column(
              children: CanvasFormat.values.map((format) {
                return RadioListTile<CanvasFormat>(
                  title: Text(format.label),
                  subtitle: Text('${format.width} × ${format.height} px'),
                  value: format,
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }


  //////////////////////////////////////////////////////
  //                 ONGLET SÉLÉCTEUR                 //
  //////////////////////////////////////////////////////

  Widget _buildSelector(){
    return Column(
      children: [
        // Touche Entrée : crée la template (les tailles sont vérifiées par
        // _onCreate, qui affiche un message si elles sont invalides)
        TextField(
          controller: _widthController,
          decoration: InputDecoration(hintText: 'Largeur (<2048)'),
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _cooldown.run(_onCreate),
        ),
        TextField(
          controller: _heightController,
          decoration: InputDecoration(hintText: 'Hauteur (<2048)'),
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _cooldown.run(_onCreate),
        )
      ]
    );

  }

  ////////////////////////////////////////////////////////
  //                    ONGLET IMAGE                    //
  ////////////////////////////////////////////////////////
  
  Widget _buildImageSelector(){
    return Column(
      children: [
        TextButton(
            onPressed: _pickImage,
            child: Text("Choix d'une image"),
          ),
        if(_imageName == null)
          Center(child: Text("Pas d'image sélectionnée."))
        else 
          Center(child: Text('Image sélectionnée : ${_imageName!}'))
        
      ],
      
    );

  }


  Future<void> _pickImage() async {
  final picker = ImagePicker();
    XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null) return;

    final Uint8List bytes = await image.readAsBytes();
    final ui.Image decoded = await decodeImageFromList(bytes);
    final int w = decoded.width;
    final int h = decoded.height;
    decoded.dispose();

    if (!mounted) return;

    int targetW = w;
    int targetH = h;

    if (w > 2048 || h > 2048) {
      // confirmation utilisateur (voir plus bas)
      final bool ok = await _confirmCompression();
      if (!ok) return; // elle refuse → on annule l'import

      // le plus grand côté doit devenir 2048
      double factor = 2048 / (w > h ? w : h);
      targetW = (w * factor).round();
      targetH = (h * factor).round();
    }

    setState(() {
      _imagePath = image.path;
      _imageName = image.name;
      _imageWidth = targetW;
      _imageHeight = targetH;
    });
  }

  Future<bool> _confirmCompression() async {
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (context) => FramedDialog(
        title: Text('Image trop grande'),
        content: Text('Cette image dépasse 2048 px et va être compressée. Continuer ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),  // ← renvoie false
            child: Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),   // ← renvoie true
            child: Text('Continuer'),
          ),
        ],
      ),
    );

    return result ?? false;   // null (fermé sans choisir) → considéré comme "non"
  }

  //////////////////////////////////////////////////////
  //                    VALIDATION                    //
  //////////////////////////////////////////////////////

  Widget _buildActions() {
    return Padding(
      padding: EdgeInsets.all(8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Annuler'),
          ),
          // Grisé pendant le blocage anti double-clic
          ListenableBuilder(
            listenable: _cooldown,
            builder: (context, _) => TextButton(
              onPressed: _cooldown.isBlocked ? null : () => _cooldown.run(_onCreate),
              child: Text('Créer'),
            ),
          ),
        ],
      ),
    );
  }

  /// Résout les dimensions du canvas selon l'onglet actif.
  /// Retourne null si le mode actif n'est pas exploitable.
  (int, int)? _resolveCanvasSize() {
    switch (_tabController.index) {
      case 0:
        if(_isPortrait){
          return (_preset.width, _preset.height);
        }
        else {
          return (_preset.height,_preset.width);
        }
        
      case 1:
        int? customHeight = int.tryParse(_heightController.text);
        int? customWidth = int.tryParse(_widthController.text);

        if(customHeight == null || customWidth == null || customHeight > 2048 ||customWidth > 2048 || customHeight < 1 || customWidth < 1){
          throw Exception('Les longueurs fournies ne sont pas comprises entre 1 et 2048.'); 
        }
        
        return (customWidth , customHeight);

      case 2:
        if (_imagePath == null) {
          throw Exception('Aucune image sélectionnée.');
        }
        return (_imageWidth, _imageHeight);
    }
    return null;
  }


  Future<void> _onCreate() async {
    try {
      final size = _resolveCanvasSize();

      if (size == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Format incomplet')),
        );
        return;
      }

      String? backgroundPath;
      if (_tabController.index == 2) {
        backgroundPath = _imagePath;
      }

      // Lus AVANT les attentes : le contexte de la fenêtre disparaît
      // quand elle se ferme
      final templateProvider = context.read<SheetTemplateProvider>();
      final NavigatorState navigator = Navigator.of(context);

      final String id = await templateProvider.createTemplate(
        widget.name, size.$1, size.$2, backgroundPath,
      );
      final SheetTemplate template = await SheetTemplateService().loadTemplate(id);

      if (!mounted) return;
      // Ferme la fenêtre (true = template créée), puis ouvre directement
      // l'éditeur de la template
      navigator.pop(true);
      navigator.push(MaterialPageRoute(
        builder: (context) => ModifyTemplateScreen(template: template),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }
}