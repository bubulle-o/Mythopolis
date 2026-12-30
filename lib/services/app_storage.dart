import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Dossier où l'appli range TOUTES ses données : la base de données et
/// les images (fonds, photos, bannières, jauges personnalisées).
///
/// C'est le dossier « données d'application » du système :
/// - Windows : C:\Users\<nom>\AppData\Roaming\<éditeur>\<appli>\ (caché,
///   propre à l'appli et à chaque utilisateur, gardé lors des mises à jour) ;
/// - téléphone : l'espace privé de l'appli.
/// L'utilisateur n'a pas à s'en occuper (contrairement à Documents, où ses
/// propres fichiers se mélangeraient à ceux de l'appli).
class AppStorage {
  AppStorage._();

  // Sous-dossiers des images
  static const String backgrounds = 'backgrounds';
  static const String photos = 'photos';
  static const String banners = 'banners';
  static const String ratings = 'ratings';
  static const String noteImages = 'note_images'; // images insérées dans les notes
  static const String maps = 'maps';               // images des cartes

  /// Images ajoutées par l'utilisateur (designs d'icônes, jauges, formes
  /// des zones photo), rangées comme lib/graphism (voir UserGraphism).
  /// Pas dans [imageFolders] : le ménage n'y touche pas.
  static const String userGraphism = 'user_graphism';

  /// Tous les sous-dossiers d'images (pour le ménage et la migration).
  static const List<String> imageFolders = [
    backgrounds, photos, banners, ratings, noteImages, maps,
  ];

  /// Dossier à utiliser à la place de celui du système (null = aucun).
  static Directory? _otherRoot;

  /// Utilise le dossier [dir] jusqu'à la fermeture de l'appli (voir DataMove).
  static void useFolder(Directory dir) => _otherRoot = dir;

  /// Dossier racine de l'appli (créé si besoin).
  static Future<Directory> root() async {
    final Directory dir = _otherRoot ?? await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return dir;
  }

  /// Sous-dossier [name] du dossier de l'appli (créé si besoin).
  static Future<Directory> folder(String name) async {
    final Directory dir = Directory(p.join((await root()).path, name));
    await dir.create(recursive: true);
    return dir;
  }

  /// Chemin du fichier de la base de données.
  static Future<String> databasePath() async => p.join((await root()).path, 'database.db');
}
