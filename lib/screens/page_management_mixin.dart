import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/providers/page_provider.dart';
import 'package:mythopolis/screens/widgets/confirm_delete_dialog.dart';
import 'package:mythopolis/utils/error_message.dart';
import 'package:provider/provider.dart';

/// Gestion des pages commune à l'éditeur de template et à l'écran de fiche :
/// page affichée ([currentPage]), duplication, suppression, réorganisation.
///
/// Un mixin ajoute ces méthodes à l'état d'un écran :
///   `class _MonEcranState extends State<MonEcran> with PageManagementMixin`
/// Les pages viennent de PageProvider (template ou fiche, selon ce qui a
/// été chargé).
mixin PageManagementMixin<T extends StatefulWidget> on State<T> {

  /// Index de la page affichée (on garde l'INDEX, recalé après chaque
  /// opération, voir les règles de chaque méthode).
  int currentPage = 0;

  /// Affiche la page [index].
  void showPage(int index) => setState(() => currentPage = index);

  /// Duplique la page [index] (copie insérée juste après, avec ses zones
  /// et leur contenu) et bascule sur la copie.
  Future<void> duplicatePageAt(int index) async {
    final pageProvider = context.read<PageProvider>();
    final String id = pageProvider.getPages()[index].id;

    await runSafely(() async {
      await pageProvider.duplicatePage(id);
      if (!mounted) return;
      setState(() => currentPage = index + 1);
    });
  }

  /// Supprime la page [index], après confirmation, et recale la page
  /// affichée :
  /// - page supprimée AVANT l'affichée → on recule d'un cran (même page) ;
  /// - page affichée supprimée → même index (= la suivante), ou la
  ///   nouvelle dernière si c'était la dernière ;
  /// - page supprimée APRÈS → rien ne change.
  /// (La dernière page restante ne peut pas être supprimée : le service
  /// refuse, le message s'affiche — sans demander confirmation avant.)
  Future<void> deletePageAt(int index) async {
    final pageProvider = context.read<PageProvider>();
    final String id = pageProvider.getPages()[index].id;

    if (pageProvider.getPages().length > 1) {
      final bool confirmed = await confirmDelete(
        context,
        title: 'Supprimer la page ${index + 1} ?',
        message: "Tout ce qu'elle contient sera supprimé. Cette action est irréversible.",
      );
      if (!confirmed || !mounted) return;
    }

    await runSafely(() async {
      await pageProvider.deletePage(id);
      if (!mounted) return;
      final int lastIndex = pageProvider.getPages().length - 1;
      setState(() {
        if (index < currentPage) {
          currentPage = currentPage - 1;
        } else if (index == currentPage && currentPage > lastIndex) {
          currentPage = lastIndex;
        }
      });
    });
  }

  /// Déplace la page [oldIndex] en [newIndex] (position finale) et suit
  /// la page affichée :
  /// - c'est elle qui bouge → elle prend sa nouvelle position ;
  /// - une page passe de devant à derrière elle → elle recule d'un cran ;
  /// - une page passe de derrière à devant elle → elle avance d'un cran.
  Future<void> reorderPageAt(int oldIndex, int newIndex) async {
    setState(() {
      if (oldIndex == currentPage) {
        currentPage = newIndex;
      } else if (oldIndex < currentPage && newIndex >= currentPage) {
        currentPage = currentPage - 1;
      } else if (oldIndex > currentPage && newIndex <= currentPage) {
        currentPage = currentPage + 1;
      }
    });

    // Le provider met sa liste à jour tout de suite (avant d'écrire en base),
    // donc l'affichage et currentPage restent synchronisés.
    await runSafely(
      () => context.read<PageProvider>().reorderPage(oldIndex, newIndex),
    );
  }

  /// Exécute une action et affiche l'erreur éventuelle dans une SnackBar
  /// (sans le préfixe "Exception: ").
  Future<void> runSafely(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }
}
