import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mythopolis/models/crop_area.dart';
import 'package:mythopolis/models/photo_zone.dart';
import 'package:mythopolis/services/database_helper.dart';
import 'package:mythopolis/services/file_store.dart';
import 'package:mythopolis/utils/image_processing.dart';
import 'package:mythopolis/utils/tutorial_ids.dart';

/// Service responsable des opérations CRUD sur les zones photo.
/// Même fonctionnement que TextZoneService : une zone appartient à une
/// page et porte ses coordonnées en fractions de la page (0 → 1).
class PhotoZoneService {

  static final PhotoZoneService _instance = PhotoZoneService._internal();
  factory PhotoZoneService() => _instance;
  PhotoZoneService._internal();

  static const String _prefix = "photoZone_";

  //////////////////////////////////////////////////////
  //                      CRUD                        //
  //////////////////////////////////////////////////////

  /// Crée une zone photo de forme [shapePath] et retourne son ID.
  /// Le zOrder la place au-dessus des zones photo existantes de la page.
  /// La photo elle-même (photoPath) sera choisie plus tard, dans la fiche.
  Future<String> addPhotoZone({
    required String parentPage,
    required String shapePath,
    required double width,
    required double height,
    required double topLeftCornerX,
    required double topLeftCornerY,
  }) async {
    final db = await DatabaseHelper().database;
    String id = await _generateId();

    // zOrder le plus élevé de la page, ou null si c'est la première zone
    num? lastZOrder = (await db.rawQuery(
      'SELECT MAX(zOrder) FROM photoZones WHERE parentPage = ?',
      [parentPage],
    )).first['MAX(zOrder)'] as num?;
    double zOrder = lastZOrder == null ? 1 : lastZOrder.toDouble() + 1;

    PhotoZone zone = PhotoZone(
      id: id,
      parentPage: parentPage,
      shapePath: shapePath,
      width: width,
      height: height,
      topLeftCornerX: topLeftCornerX,
      topLeftCornerY: topLeftCornerY,
      zOrder: zOrder,
    );

    await db.insert('photoZones', zone.toMap());
    return id;
  }

  /// Génère un ID unique incrémental au format "photoZone_00000001".
  Future<String> _generateId() async {
    final db = await DatabaseHelper().database;
    String? lastId = (await db.rawQuery('SELECT MAX(id) FROM photoZones $notTutorial'))
        .first['MAX(id)'] as String?;
    int nextId =
        lastId == null ? 1 : int.parse(lastId.substring(_prefix.length)) + 1;
    return _prefix + nextId.toString().padLeft(8, '0');
  }

  /// Charge une zone photo par son ID. Lève une exception si introuvable.
  Future<PhotoZone> loadPhotoZone(String id) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps =
        await db.rawQuery('SELECT * FROM photoZones WHERE id = ?', [id]);
    if (maps.isEmpty) throw Exception("Cette zone photo n'existe plus.");
    return PhotoZone.fromMap(maps.first);
  }

  /// Met à jour la position, la taille, ou la place par rapport au fond
  /// ([belowBackground] : true = sous l'image de fond).
  /// Les paramètres null conservent la valeur actuelle.
  Future<void> updatePhotoZone({
    required String id,
    double? width,
    double? height,
    double? topLeftCornerX,
    double? topLeftCornerY,
    bool? belowBackground,
  }) async {
    final db = await DatabaseHelper().database;
    PhotoZone zone = await loadPhotoZone(id);

    await db.update(
      'photoZones',
      {
        'width': width ?? zone.width,
        'height': height ?? zone.height,
        'topLeftCornerX': topLeftCornerX ?? zone.topLeftCornerX,
        'topLeftCornerY': topLeftCornerY ?? zone.topLeftCornerY,
        'belowBackground': (belowBackground ?? zone.belowBackground) ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Supprime une zone photo, puis libère sa photo (supprimée si plus
  /// aucune zone ne l'utilise : stockage partagé, voir FileStore).
  Future<void> deletePhotoZone(String id) async {
    final db = await DatabaseHelper().database;
    final PhotoZone zone = await loadPhotoZone(id);
    await db.delete('photoZones', where: 'id = ?', whereArgs: [id]);
    await FileStore.releaseIfUnused(zone.photoPath);
  }


  //////////////////////////////////////////////////////
  //                     PHOTO                        //
  //////////////////////////////////////////////////////

  /// Met la photo [sourcePath] dans la zone : recadrée selon [crop] (outil
  /// de recadrage), compressée à [targetWidth] × [targetHeight], puis
  /// découpée selon la forme [shapeMask] (hors forme = transparent → PNG).
  /// Enregistrée dans le stockage partagé (dossier `photos` de l'appli).
  /// L'ancienne photo est libérée une fois la base à jour.
  Future<void> setPhoto(
    String zoneId,
    String sourcePath,
    CropArea crop,
    int targetWidth,
    int targetHeight,
    Uint8List shapeMask,
  ) async {
    final db = await DatabaseHelper().database;
    final PhotoZone zone = await loadPhotoZone(zoneId);

    // Traitement lourd dans un isolate (l'interface ne se fige pas)
    final Uint8List bytes = await File(sourcePath).readAsBytes();
    final EncodedImage? image = await Isolate.run(() => processImage(
          bytes, crop, targetWidth, targetHeight,
          shapeMask: shapeMask,
        ));
    if (image == null) throw Exception("Impossible de lire l'image sélectionnée.");

    final String newPath =
        await FileStore.save(image.bytes, FileStore.photosFolder, image.extension);

    try {
      await db.update('photoZones', {'photoPath': newPath},
          where: 'id = ?', whereArgs: [zoneId]);
    } catch (e) {
      await FileStore.releaseIfUnused(newPath); // pas de fichier orphelin
      rethrow;
    }
    await FileStore.releaseIfUnused(zone.photoPath);
  }

  /// Retire la photo d'une zone (la zone redevient vide) et la libère.
  Future<void> removePhoto(String zoneId) async {
    final db = await DatabaseHelper().database;
    final PhotoZone zone = await loadPhotoZone(zoneId);
    await db.update('photoZones', {'photoPath': null},
        where: 'id = ?', whereArgs: [zoneId]);
    await FileStore.releaseIfUnused(zone.photoPath);
  }

  //////////////////////////////////////////////////////
  //                    LECTURE                       //
  //////////////////////////////////////////////////////

  /// Retourne les zones photo d'une page, dans l'ordre d'empilement.
  Future<List<PhotoZone>> getPhotoZonesFromPage(String pageId) async {
    final db = await DatabaseHelper().database;
    List<Map<String, Object?>> maps = await db.rawQuery(
      'SELECT * FROM photoZones WHERE parentPage = ? ORDER BY zOrder ASC',
      [pageId],
    );
    return maps.map((data) => PhotoZone.fromMap(data)).toList();
  }
}
