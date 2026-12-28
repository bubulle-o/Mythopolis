import 'package:material_ui/material_ui.dart';

//////////////////////////////////////////////////////
//        ÉCRAN QUI REDEVIENT VISIBLE               //
//////////////////////////////////////////////////////

/// Observateur des changements d'écran de toute l'appli (branché sur
/// MaterialApp, dans main.dart).
///
/// Il sert aux écrans dont les données sont dans des providers PARTAGÉS
/// qui ne gardent qu'une chose à la fois : les pages (PageProvider) et
/// les zones (TextZone / PhotoZone / RatingZoneProvider). Exemple : depuis
/// la fiche A, on suit un lien vers la fiche B → les providers contiennent
/// maintenant B. En revenant sur A, l'observateur prévient A
/// (RouteAware.didPopNext), qui recharge SES données.
///
/// `PageRoute` : seuls les vrais écrans comptent. Les fenêtres (dialogues,
/// menus, choix de couleur…) ne déclenchent pas de rechargement en se
/// fermant : elles ne changent pas les providers.
///
/// Utilisation dans l'état d'un écran (`with RouteAware`) :
/// - didChangeDependencies → subscribeToRouteObserver(this, context)
/// - dispose               → appRouteObserver.unsubscribe(this)
/// - didPopNext            → recharger les données
final RouteObserver<PageRoute<dynamic>> appRouteObserver = RouteObserver<PageRoute<dynamic>>();

/// Abonne [aware] à [appRouteObserver] pour l'écran (la route) qui
/// contient [context]. Sans effet si ce n'est pas un vrai écran.
/// À appeler dans didChangeDependencies (appeler plusieurs fois ne gêne
/// pas : l'observateur ignore un abonnement déjà fait).
void subscribeToRouteObserver(RouteAware aware, BuildContext context) {
  final ModalRoute<dynamic>? route = ModalRoute.of(context);
  if (route is PageRoute) appRouteObserver.subscribe(aware, route);
}
