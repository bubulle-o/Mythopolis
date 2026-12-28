import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:mythopolis/models/rating.dart';
import 'package:mythopolis/screens/widgets/image_not_found.dart';
import 'package:mythopolis/services/rating_service.dart';

/// Les images d'une jauge, prêtes à afficher : pleine et vide, plus le
/// contour pour une jauge à colorier ([full] est alors le FOND).
class RatingImages {
  final Rating rating;
  final Uint8List full;
  final Uint8List empty;
  /// Contour (jauge à colorier seulement), sinon null.
  final Uint8List? outline;

  /// Largeur / hauteur d'une icône (prise sur l'image pleine).
  final double aspectRatio;

  const RatingImages({
    required this.rating,
    required this.full,
    required this.empty,
    this.outline,
    required this.aspectRatio,
  });


  //////////////////////////////////////////////////////
  //                  CHARGEMENT                      //
  //////////////////////////////////////////////////////

  // Cache : chaque jauge n'est lue qu'une fois (Future gardé pour que deux
  // demandes simultanées ne fassent pas deux lectures).
  static final Map<String, Future<RatingImages>> _cache = {};

  /// Images de la jauge [ratingId] (depuis le cache si déjà chargées).
  static Future<RatingImages> load(String ratingId) {
    return _cache.putIfAbsent(ratingId, () => _load(ratingId));
  }

  /// Oublie les images gardées d'une jauge (jauge supprimée).
  static void forget(String ratingId) => _cache.remove(ratingId);

  static Future<RatingImages> _load(String ratingId) async {
    final Rating rating = await RatingService().loadRating(ratingId);
    final Uint8List full = await _readBytes(rating.fullPath, rating.isBuiltIn);
    final Uint8List empty = await _readBytes(rating.emptyPath, rating.isBuiltIn);
    final String? outlinePath = rating.outlinePath;
    final Uint8List? outline =
        outlinePath == null ? null : await _readBytes(outlinePath, rating.isBuiltIn);

    // Dimensions de l'image pleine, sans la décoder entièrement
    final buffer = await ui.ImmutableBuffer.fromUint8List(full);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final double ratio = descriptor.width / descriptor.height;
    descriptor.dispose();
    buffer.dispose();

    return RatingImages(
      rating: rating,
      full: full,
      empty: empty,
      outline: outline,
      aspectRatio: ratio,
    );
  }

  /// Jauge de l'appli : lue dans les assets ; de l'utilisateur : fichier.
  /// Fichier de l'utilisateur introuvable : l'image « introuvable » à la
  /// place (chaque icône de la jauge l'affiche, au lieu d'une erreur).
  static Future<Uint8List> _readBytes(String path, bool isAsset) async {
    if (isAsset) {
      final ByteData data = await rootBundle.load(path);
      return data.buffer.asUint8List();
    }
    final File file = File(path);
    if (!await file.exists()) {
      final ByteData data = await rootBundle.load(kImageNotFoundAsset);
      return data.buffer.asUint8List();
    }
    return file.readAsBytes();
  }
}
