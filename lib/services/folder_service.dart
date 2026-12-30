import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/favorite_service.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/services/last_modified.dart';
import 'package:mythopolis/services/link_cleaner.dart';
import 'package:mythopolis/services/name_check.dart';
import 'package:mythopolis/services/note_service.dart';
import 'package:mythopolis/services/page_service.dart';
import 'package:mythopolis/services/scene_service.dart';
import 'package:mythopolis/services/scene_time_service.dart';
import 'package:mythopolis/utils/default_icon_colors.dart';
import 'package:mythopolis/utils/icon_catalog.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';
import '../models/folder.dart';
import '../models/icon_style.dart';


//////////////////////////////////////////////////////
//                    SINGLETON                     //
//////////////////////////////////////////////////////

/// Service responsable de toutes les opérations CRUD sur les dossiers.
/// Communique directement avec la base de données via DatabaseHelper.
class FolderService {

  static final FolderService _instance = FolderService._internal();
  factory FolderService() => _instance;
  FolderService._internal();


  //////////////////////////////////////////////////////
  //                      CRUD                        //
  //////////////////////////////////////////////////////

  /// Crée un dossier. Lève une exception si un dossier du même nom
  /// existe déjà au même emplacement.
  Future<void> createFolder(String folderName, String? parentFolder, String? iconPath) async {
    final db = await DatabaseHelper().database;
    // Nom nettoyé, non vide et libre à cet endroit (voir checkFreeName)
    final String name =
        await checkFreeName(table: 'folders', name: folderName, parentFolder: parentFolder);

    String id = await _generateId();
    Folder folder = Folder(id, name, parentFolder, iconPath,
        lastModified: LastModified.now(),
        // Couleurs par défaut du thème actif, enregistrées pour de bon
        iconColors: newIconColors(ObjectKind.folder, Folder.defaultIconDesign));
    await db.insert('folders', folder.toMap());
  }

  /// Génère un ID unique incrémental au format "folder_00001".
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    String? lastId = (await db.rawQuery('select MAX(id) from folders $notTutorial')).first['MAX(id)'] as String?;
    int nextId = lastId == null ? 1 : int.parse(lastId.substring(7)) + 1;
    return "folder_${nextId.toString().padLeft(5, '0')}";
  }

  /// Charge un dossier par son ID. Lève une exception s'il est introuvable.
  Future<Folder> loadFolder(String id) async {
    final db = await DatabaseHelper().database;
    return await db.rawQuery('SELECT * FROM folders WHERE id = ?', [id]).then((maps) {
      if (maps.isNotEmpty) return Folder.fromMap(maps.first);
      throw Exception("Ce dossier n'existe plus.");
    });
  }

  /// Retourne les enfants directs d'un dossier (null = racine), ou les
  /// dossiers favoris (voir FavoriteService.inFolder).
  Future<List<Folder>> getDescendants(String? folderId) async {
    final db = await DatabaseHelper().database;
    final folder = folderId == null
        ? (where: 'parentFolder IS NULL', args: const <Object?>[])
        : FavoriteService.inFolder(folderId);
    final descendantsMap =
        await db.query('folders', where: folder.where, whereArgs: folder.args);

    return descendantsMap.map((data) => Folder.fromMap(data)).toList();
  }

  /// Renomme ou déplace un dossier.
  /// Lève une exception si le nom est vide ou déjà pris à la destination
  /// par UN AUTRE dossier (voir checkFreeName). Déplacer un dossier là où
  /// un autre porte déjà son nom est donc refusé.
  /// [newName] null : le nom ne change pas.
  /// [newParent] : le dossier parent VOULU, toujours donné en entier ;
  /// null = la RACINE (« Accueil »). Pour un simple renommage, on passe donc
  /// le parent actuel. (Avant, null voulait dire « garder le parent
  /// actuel » : déplacer un dossier vers « Accueil » ne faisait rien.)
  Future<void> changeFolder(String id, String? newName, String? newParent) async {
    final db = await DatabaseHelper().database;
    Folder folder = await loadFolder(id);
    final String name = await checkFreeName(
      table: 'folders',
      name: newName ?? folder.name,
      parentFolder: newParent,
      exceptId: id,
    );

    await db.update(
      'folders',
      // Renommage / déplacement = modification du dossier
      {'name': name, 'parentFolder': newParent, 'lastModified': LastModified.now()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Change l'apparence de l'icône d'un dossier (design + couleurs).
  /// (Ne compte pas comme une modification pour le tri.)
  Future<void> setIconStyle(String id, IconStyle style) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'folders',
      {'iconDesign': style.design, 'iconColors': IconStyle.encodeColors(style.colors)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Supprime un dossier (et son contenu en cascade grâce à la FK SQLite).
  /// Supprime un dossier et TOUT ce qu'il contient (sous-dossiers, notes,
  /// fiches, pages, zones : cascade en base), ainsi que leurs fichiers.
  ///
  /// La cascade efface les lignes mais pas les fichiers : on relève donc
  /// d'abord leurs chemins, on supprime, puis on libère les images des
  /// notes (bannières, images du texte), les fonds / photos des fiches et
  /// les images des cartes (supprimés s'ils ne servent plus ailleurs :
  /// stockage partagé).
  Future<void> deleteFolder(String id) async {
    final db = await DatabaseHelper().database;

    // Le dossier et tous ses sous-dossiers, à n'importe quelle profondeur
    // (requête récursive : on part du dossier, puis on ajoute les enfants
    // des dossiers déjà trouvés, jusqu'à ne plus rien trouver).
    const String tree = '''
      WITH RECURSIVE tree(id) AS (
        SELECT ?
        UNION ALL
        SELECT f.id FROM folders f JOIN tree t ON f.parentFolder = t.id
      )''';

    // Notes et scènes du dossier : leurs bannières et les images de leur
    // texte
    final notes = await db.rawQuery(
      '$tree SELECT id, bannerPath, bannerOriginalPath, content FROM notes '
      'WHERE parentFolder IN (SELECT id FROM tree) '
      'UNION ALL SELECT id, bannerPath, bannerOriginalPath, content FROM scenes '
      'WHERE parentFolder IN (SELECT id FROM tree)',
      [id],
    );
    // Une scène rangée AILLEURS et liée à l'une de ces notes en garde une
    // copie
    await SceneService().keepNotes([for (final row in notes) row['id'] as String]);
    final List<String> noteFiles = [
      for (final row in notes)
        ...NoteService.filesOf(
          bannerPath: row['bannerPath'] as String?,
          bannerOriginalPath: row['bannerOriginalPath'] as String?,
          content: row['content'] as String?,
        ),
    ];
    final sheetPages = await db.rawQuery(
      '$tree SELECT p.id FROM pages p JOIN sheets s ON p.parentSheet = s.id '
      'WHERE s.parentFolder IN (SELECT id FROM tree)',
      [id],
    );
    // Images des cartes du dossier (leurs pins partent avec elles)
    final maps = await db.rawQuery(
      '$tree SELECT imagePath FROM maps WHERE parentFolder IN (SELECT id FROM tree)',
      [id],
    );
    // Images des scènes sur leurs frises
    final sceneImages = await db.rawQuery(
      '$tree SELECT timelineImagePath AS path FROM scenes '
      'WHERE timelineImagePath IS NOT NULL AND parentFolder IN (SELECT id FROM tree)',
      [id],
    );
    final List<String> files = [
      ...sceneImages.map((row) => row['path'] as String),
      ...await PageService()
          .filesOfPages(sheetPages.map((row) => row['id'] as String).toList()),
      ...maps.map((row) => row['imagePath'] as String),
    ];

    // Les scènes du dossier partent aussi : celles d'ailleurs gardent leur
    // ordre entre elles (voir forgetPositions)
    final scenes = await db.rawQuery(
      '$tree SELECT id FROM scenes WHERE parentFolder IN (SELECT id FROM tree)',
      [id],
    );
    await db.transaction((txn) async {
      for (final row in scenes) {
        await SceneTimeService().forgetPositions(txn, row['id'] as String);
      }
      await txn.delete('folders', where: 'id = ?', whereArgs: [id]);
    });

    // Liens vers le dossier ou son contenu (tout est supprimé) → texte
    await LinkCleaner.removeDeadLinks();

    // Tout est partagé : chaque fichier n'est effacé que s'il ne sert plus
    // (vérifiés tous ensemble, en une lecture de la base)
    await FileStore.releaseAllIfUnused([...noteFiles, ...files]);
  }


  //////////////////////////////////////////////////////
  //                   RECHERCHE                      //
  //////////////////////////////////////////////////////

  /// Retourne tous les dossiers de la base de données.
  Future<List<Folder>> getAllFolders() async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps = await db.rawQuery('SELECT * FROM folders');
    return maps.map((data) => Folder.fromMap(data)).toList();
  }
}