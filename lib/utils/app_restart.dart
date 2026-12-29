/// Relance toute l'appli sans fermer sa fenêtre : retour à l'accueil, et
/// tout est relu dans la base. Sert après avoir restauré une copie de la
/// base (voir restore_backup_dialog.dart).
///
/// La fonction elle-même est dans main.dart (_startApp), qui la range ici au
/// démarrage : un écran peut ainsi l'appeler sans importer main.dart.
late Future<void> Function() restartApp;
