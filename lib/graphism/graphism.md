# Règles graphiques de Mythopolis

Ce fichier décrit **toutes les images** de `lib/graphism/` : leur nom, leur
rôle, leur format et les règles à respecter pour les remplacer ou en ajouter.

- `graphism.md` = les règles **appliquées** dans l'appli (toujours à jour).
- `new_graphism.md` = copie de travail : on y modifie les règles (noms,
  dossiers…). Claude compare les deux fichiers, applique les différences
  au code et aux images, puis recopie les nouvelles règles ici.

---

## 1. Règles générales

- **Deux thèmes** : `light_theme/` (clair) et `dark_theme/` (sombre). Une
  image de thème porte **le même nom** dans les deux dossiers ; l'appli
  prend celle du thème actif (`themedAsset` dans `lib/utils/theme_assets.dart`).
- **Thème bloqué en sombre** : l'appli est toujours en thème sombre, le
  choix des paramètres est grisé (`SettingsProvider.themeLocked`). Le
  thème clair et ses images sont gardés, mais ne sont plus mis à jour.
- **Pour l'instant, les deux thèmes suivent exactement les mêmes règles**
  (celles du sombre) : mêmes noms d'images, mêmes tailles, mêmes couleurs.
  Seules les images elles-mêmes peuvent différer (chaque dossier a les
  siennes). Les deux dossiers contiennent **toutes** les images de thème.
- **Images communes** aux deux thèmes : directement dans `lib/graphism/`
  (ex. `gold.jpg`).
- **Dossiers déclarés** dans `pubspec.yaml` (un nouveau dossier ou
  sous-dossier doit y être ajouté : Flutter ne lit pas les sous-dossiers
  tout seul) : `lib/graphism/`, `light_theme/`, `dark_theme/`,
  `photo_zone/`, `rating/`, `pins/`, `icon_objets/` et ses sous-dossiers
  `folder/`, `sheet/`, `map/`.
- **Découverte automatique** (ajouter une image suffit, l'appli la trouve
  au démarrage) : `icon_objets/` (designs), `rating/`, `pins/`,
  `photo_zone/`. Il faut **relancer l'appli** (pas un simple rechargement).
- **Images ajoutées depuis l'appli** (voir section 14) : mêmes règles de
  nom, rangées dans le dossier de l'appli (pas dans `lib/graphism/`).
- **Images « à colorier »** (icônes, jauges) : dessinées en **blanc / gris**.
  L'appli les colorie par multiplication : le blanc devient exactement la
  couleur choisie, les gris des nuances plus foncées, la transparence est
  gardée.
- **Barres et maquettes 3840 px de large** : leurs positions (séparateurs,
  cases, traits) sont **mesurées dans le code**. Si on déplace un élément
  dans l'image, il faut le signaler pour recaler le code.

---

## 2. Couleurs du design

Les deux thèmes ont pour l'instant les **mêmes** couleurs.

| Rôle | Sombre | Clair |
|---|---|---|
| Bandes, fond des dossiers (le temps que l'image se charge) | violet `#303474` | violet `#303474` |
| « Jaune » : titres, flèches, boutons des bandes | jaune `#FDC005` | jaune `#FDC005` |
| Icônes et noms dans les grilles (dossiers, accueil) | blanc | blanc |
| Texte et icônes des menus | blanc | blanc |
| Titres, boutons, choix des menus | or `#FDC005` | or `#FDC005` |
| Nom des onglets (ruban sorti) | violet `#303474` | violet `#303474` |
| Fond derrière les pages (fiches, templates) | `#292A35` | `#292A35` |
| Bulles descriptives (survol) : fond | gris `#292A35` | gris `#292A35` |
| Bulles descriptives (survol) : texte | blanc | blanc |

Couleurs dans le code : `AppColors` (`lib/utils/theme_assets.dart`) et
`MenuLook` (`lib/screens/widgets/menu_frame.dart`).

---

## 3. Fonds

| Fichier | Dossier | Rôle | Règle |
|---|---|---|---|
| `background.jpg` | les deux | Fond des dossiers et de l'accueil, des **rubriques** (barre du haut transparente : le fond passe dessous, pas de bande), et de **toutes les bandes** (barres du haut et du bas, dont celle de l'éditeur de template de rubrique) | 3840 × 2160 (décodée à la largeur de la fenêtre : moins de mémoire). Mise à la largeur de la fenêtre, jamais étirée. Fond des dossiers : on voit le **haut** de l'image, répétée vers le bas si besoin. Bandes du haut : le **haut** de l'image ; bandes du bas : le **bas**. |
| `scroll_background.jpg` | dark_theme | Fond du texte des notes en **lecture** (toujours celui du thème sombre ; toute la note, lecture et édition, est en thème sombre : texte clair) | 1920 × 1358 (réduite : une image plus grande pèse trop lourd en mémoire). Largeur de la fenêtre, répétée vers le bas (copies bout à bout). |
| `back.jpg` | les deux | Fond (texture) des **menus et fenêtres** ; aussi « Marbre clair » (celui de light_theme) / « Marbre sombre » (celui de dark_theme) des icônes et du texte ; le marbre sombre est aussi le fond des **cartes de catégorie des rubriques** (toujours, quel que soit le thème : couvre la carte, surplus coupé) | dark_theme : 1920 × 1080 (réduite pour la légèreté) ; light_theme : 3840 × 2160. Toujours en 16:9 (seule la forme compte). Réduite au maximum pour couvrir le menu, puis recadrée (déformée au plus ×2). |
| `gold.jpg` | `lib/graphism/` (commune) | **Bord doré** des menus ; aussi « Doré » des icônes et du texte | 1920 × 1080 (réduite pour la légèreté), 16:9. Même règle que `back.jpg`. |
| `image_not_found.jpeg` | `lib/graphism/` (commune) | Affichée à la place d'une **image introuvable** (fond de page, photo, bannière, carte, image d'une note, miniature, design d'icône, jauge) | 400 × 400. Toujours entière et centrée (jamais rognée ni déformée). Code : `lib/screens/widgets/image_not_found.dart`. |

---

## 4. Menus et fenêtres

Toutes les fenêtres et menus (sauf le recadrage d'image), « Ajouter » compris :
fond `back.jpg`, bord de 3 px en `gold.jpg`, coins arrondis, séparation
par `limit.png`. Code : `lib/screens/widgets/menu_frame.dart`.

| Fichier | Dossier | Rôle | Règle |
|---|---|---|---|
| `limit.png` | les deux | Trait doré de séparation (sous les titres, entre deux parties) | 658 × 55, PNG transparent. Étiré à la largeur du menu (32 px de marge de chaque côté), 14 px de haut. |
| `add_menu.png` | les deux | **Plus utilisée** (ancienne fenêtre « Ajouter » des dossiers) | Remplacée par le cadre des menus, voir § Fenêtre « Ajouter ». |
| `add_menu_home.png` | les deux | Fenêtre « Ajouter » de l'**accueil** (cadre doré déjà dessiné) | Sombre : 1012 × 1144. Contenu placé dans la zone x 13 % → 87 %, y 11 % → 89 % (hors carrés des coins). Voir § Fenêtre « Ajouter ». |
| `settings_menu.png` | les deux | Fenêtre des **paramètres** (cadre doré et trait vertical déjà dessinés) | 3840 × 2160, PNG transparent autour du cadre. Cadre : x 1044 → 2796, y 482 → 1678 ; trait vertical à x ≈ 1691. Titre « Paramètres » en haut ; à gauche du trait : Thèmes, Trier, Compte ; à droite : Gestion des designs. Titres en **doré**, reste en **blanc**. |

---

## 5. Accueil et dossiers

### Onglets (rubans à gauche)

| Fichier | Rôle |
|---|---|
| `onglet.png` | Le ruban, **blanc** (colorié par le code) |
| `onglet_bordure.png` | Les coutures, **blanches** (coloriées par le code), posées juste sur le ruban |
| `tout_onglet.png` | Icône « Tout » (dossiers) |
| `onglet_dark_note.png` | Icône « Notes » (garde ses couleurs) |
| `onglet_sheet.png` | Icône « Fiches » (fiches **et** rubriques) |
| `onglet_map.png` | Icône « Cartes » |
| `onglet_template.png` | Icône « Templates » (accueil) |

Images dans `lib/graphism/onglet/`, communes aux deux thèmes.
« Dossiers » : l'icône dossier par défaut (`folder_default.png`).
« Dictionnaires » : icône Flutter `auto_stories`, **provisoire**.
« Calendriers » : icône Flutter `calendar_month`.

Onglets d'un dossier : Tout, Dossiers, Notes, Fiches, Cartes. Accueil :
Dossiers, Dictionnaires, Calendriers, Templates.

Règles :
- ruban et coutures : **1201 × 233**, recadrés au même endroit (ils se
  superposent exactement) ; icônes recadrées au ras du dessin ;
- icône centrée dans la zone x 828 → 1050, y 36 → 198 du ruban ; à
  gauche, le ruban vide, où s'écrit le nom quand il sort ;
- icônes en violet `#313575` (les gris deviennent plus sombres) ;
- rubans en dégradé, du haut (foncé) vers le bas (clair) : `#A330A4`,
  `#AD55B4`, `#B77AC4`, `#C19FD5`, `#CBC5E5` (4 onglets : 1re, 2e, 4e, 5e) ;
- coutures : couleur de l'onglet juste au-dessus ; premier : `#811683`.

Tri par catégorie : dans « Fiches », titres « Fiches » et « Rubriques »
(gras, 18 px, comme l'onglet Templates).

Affichés à 44 px de haut. Code : `FramedDesign` dans
`lib/screens/widgets/framed_page.dart`, icônes dans `tab_icon.dart`.
(Les anciens `onglet_*.png` de `dark_theme/` et `light_theme/` ne servent
plus.)

### Groupe de boutons ronds (bas droit)

| Calque | Fichier | Rôle |
|---|---|---|
| 1 (dessous) | `settings.png` | Bouton paramètres, vu à travers le trou rond de `big_button` |
| 2 | `big_button.png` | Décor ; dessine aussi une flèche violette (visible seule à l'accueil) |
| 3 | `add.png` | Bouton « + » (Ajouter) |
| 3 | `search.png` | Bouton recherche |
| 3 | `search_close.png` | Remplace `search.png` tant que la recherche est ouverte |
| 3 | `return.png` | Bouton retour (dossiers seulement, pas sur l'accueil) |

Règles : **768 × 768**, déjà placés les uns par rapport aux autres
(superposés tels quels). Zones cliquables (pixels de l'image) :
paramètres (le trou de big_button) x 300 → 564, y 350 → 614 ;
+ x 336 → 494, y 236 → 394 ; recherche x 144 → 302, y 284 → 442 ;
retour x 156 → 314, y 470 → 628. Partie dessinée : x 126 → 612,
y 216 → 664 (≈ 170 px de large à l'écran), à 20 px des bords droit et
bas de l'écran.
Effets : survol → 15 % de **blanc** posé sur le bouton ; appui → 25 % de
**noir**. L'effet ne touche que l'image du bouton (celui
des paramètres reste donc sous `big_button`). Une image absente
n'affiche rien (pas d'erreur). Code : `lib/screens/widgets/button_cluster.dart`.

---

## 6. Barres d'outils de texte

| Fichier | Rôle |
|---|---|
| `text_tool_barre.png` | Barre **vierge**, la même pour les 4 barres : notes, pins (et fiches), zones de texte et texte fixe des templates. Le thème clair (en pause) ne l'a pas encore. |
| `small_empty_button.png` | Bouton vide petit (icônes) |
| `large_empty_button.png` | Bouton vide grand (police, taille, titre) |

Règles :
- Barre : **3840 × 300**, sans séparateurs ; intérieur sombre y 39 → 261.
  Ligne 1 au centre y = 93, ligne 2 à y = 207 (même écart avec le milieu).
- Chaque ligne est **centrée** par le code (`_ToolbarLayout` dans
  `lib/screens/widgets/quill_toolbar_editor.dart`) : 138 px par petit
  bouton, 276 par grand bouton.
- Séparateurs gris **dessinés par le code** entre les groupes : 3 × 64 px,
  `#858585`.
- Ligne 2, notes : listes | citation et retraits | lien web, lien interne,
  dictionnaire, image | recherche | bannière. Pins : listes | citation et
  retraits | lien web, lien interne, dictionnaire.
- Icônes : lien web = maillon, lien interne = trombone, dictionnaire =
  livre ouvert.
- Trait jaune du haut à y ≈ 36 (notes : la bande descend jusque-là).
- Petit bouton : image 205 × 127, partie visible x 4 → 142, y 27 → 116.
- Grand bouton : image 298 × 104, partie visible x 13 → 285, y 11 → 100.

---

## 7. Édition des templates

| Fichier | Rôle |
|---|---|
| `template_tool_barre.png` | Barre d'outils, à cheval sur la bande du haut |
| `temp_text_zone.png` | Icône « Zone de texte » |
| `temp_add_text.png` | Icône « Texte fixe » |
| `temp_photo_zone.png` | Icône « Zone photo » |
| `temp_rating.png` | Icône « Jauge » |
| `temp_background.png` | Icône « Image de fond » |
| `temp_manage_layers.png` | Icône « Gérer les pages » |

(Préfixe `temp_` : icônes de l'édition des **temp**lates.)

Règles (maquette de 3840 de large) :
- Barre **vierge** : 1301 × 166, milieu du dessin (x = 651, y = 85,5)
  posé en x = 1920, y = 180. Bande du haut, bande du bas de 174 de haut.
- 7 cases de 156 px, centrées sur x = 1920 ; séparateurs gris **dessinés
  par le code** entre les cases : 3,5 × 74 px, `#787878`.
- Ordre : zone de texte, texte fixe, zone photo, jauge, menu déroulant,
  image de fond, pages.
- Icônes : **205 × 127**, dessin en `#BBBCCC` sans bouton autour. Le centre
  du dessin est mesuré sur chaque PNG dans le code : à refaire si le dessin
  change de place dans l'image.
- **Provisoire** : « Menu déroulant » n'a pas de PNG, c'est une icône
  Flutter de la même couleur.
- Code : `_Mockup` dans `lib/screens/modify_template_screen.dart`.

---

## 8. Icônes des objets — `icon_objets/` (et `pins/`)

Images **carrées**, toutes de la même taille pour un même objet (elles se
superposent exactement), en **blanc / gris** (coloriées par l'appli).
Code : `lib/utils/icon_catalog.dart`.

Rangement : un sous-dossier par objet, `icon_objets/folder/`,
`icon_objets/note/`, `icon_objets/sheet/`, `icon_objets/rubric/` ; les images des templates sont
directement dans `icon_objets/`. Les pins sont dans `pins/` (section 11).
(Le catalogue ne regarde que le **nom** du fichier, pas le sous-dossier.)

### Dossiers, notes, fiches, pins : règles de nom

Forme générale : **`<objet>_<design>_<marque><n>.png`**

| Partie | Valeurs | Sens |
|---|---|---|
| `<objet>` | `folder` (dossier), `note`, `sheet` (fiche) ou `pin` | À quel objet appartient l'image |
| `<design>` | un mot (minuscules ; `_` pour plusieurs mots, affiché avec des espaces ; accents permis) | Nom du design, affiché avec une majuscule dans le menu (`rayures` → « Rayures ») |
| `<marque>` | rien, `d`, `#` ou `d#` | voir ci-dessous |
| `<n>` | `1`, `2`, `3`… | Numéro de **couche** : 1 = le fond, 2 = devant, 3 = encore devant… |

Marques :
- **rien** : couche normale, coloriable. Ex. `folder_rayures_2.png`.
- **`d`** : le design n'a pas de couche 1, son fond est
  `<objet>_default.png`. Ex. `folder_étincelles_d2.png` = couche 2 posée
  sur `folder_default.png`.
- **`#`** : couche **non coloriable** (dessinée avec ses propres couleurs,
  pas de rond de couleur dans le menu). Ex. `folder_vichi_#2.png`.
- **`d#`** : les deux. Ex. `folder_étincelles_d#2.png`.

Noms réservés (pas des designs) :
- `<objet>_default.png` : le design « Par défaut » (une seule couche), et
  le fond des designs marqués `d`.
- `<objet>_background.png` (ou `<objet>_fond.png`) : le **fond commun**,
  utilisé par un design qui n'a ni couche 1 ni marque `d`. Ex.
  `folder_rayures_2.png` + `folder_background.png`.

**Fiches (règle à part)** — pas de marque `d` ni de fond commun :
- Le design « Par défaut » a plusieurs couches : `sheet_default_1.png`
  (la carte pleine), `sheet_default_2.png` (le cadre et les cartes
  derrière), `sheet_default_3.png` (le motif).
- Un design `sheet_<design>_<n>.png` dont le **plus petit n vaut 2 ou 3**
  est **complété en dessous** par les couches du default de même numéro.
  Ex. `sheet_sun_3.png` → `sheet_default_1` + `sheet_default_2` +
  `sheet_sun_3`.
- Si sa dernière couche finit par **`_end`** (ex.
  `sheet_lune_3_end.png`), `sheet_default_2` (le cadre) est posé
  **par-dessus** tout.
- `#` devant le numéro : couche non coloriable (comme ailleurs).

**Notes (même règle que les fiches)** :
- Le design « Par défaut » : `note_default_1.png` (les pages, dessous),
  `note_default_2.png` (le livre), `note_default_3.png` (le signet),
  `note_default_4.png` (le motif).
- Un design `note_<design>_<n>.png` dont le plus petit n vaut 2, 3… est
  complété en dessous par les `note_default` de même numéro.
- `note/crop_shape.png` n'est pas un design : c'est la **forme de
  découpe** (la couverture) des images « dans la forme ».
- Couleurs par défaut : les mêmes que tous les objets (voir « Autres
  règles »).

Autres règles :
- Un design = toutes les images `<objet>_<design>_…` ; ses couches sont
  superposées dans l'ordre des numéros.
- Un rond de couleur par couche coloriable, de gauche (fond) à droite
  (devant).
- Couleurs par défaut (dossiers, notes, fiches, cartes, pins), selon le
  **thème** actif à la création, puis enregistrées dans l'objet (changer
  de thème ne change pas les icônes déjà créées) :
  - couche 1 (le fond) : blanc `#FFFFFF` ;
  - couche 2 : texture **Marbre sombre** (`dark_theme/back.jpg`) ;
  - couches suivantes : **dégradé** de `#A330A4` (couche 3) à `#CBC5E5`
    (dernière couche), calculé selon le nombre de couches.
  - Pour l'instant identiques en thème sombre et clair (réglées dans
    `lib/utils/default_icon_colors.dart`).

Fichiers actuels : `folder_default`, `folder_background`, `folder_rayures_2`,
`folder_vichi_2`, `folder_étincelles_d2`, `sheet_default_1`,
`sheet_default_2`, `sheet_default_3`, `sheet_sun_3`.

### Tableaux des rubriques (dessinés, pas d'image)

- libellés des colonnes une seule fois en haut : centrés, gras, 16 px
  (valeurs en 14 px : nombres, menus déroulants, dates et photos centrés dans
  leur colonne, tuiles à gauche, textes et jauges sur toute la largeur) ;
- trait fin (1 px) **`Colors.grey.shade700`** sous les libellés et entre
  chaque ligne (plus foncé que l'ancien gris des colonnes) ;
- pas de trait vertical entre les colonnes.

### Jauge des rubriques (dessinée, pas d'image)

`lib/screens/widgets/rubric_gauge_bar.dart` :
- barre en pilule, **24 px** de haut, toute la largeur disponible ;
- partie remplie (x/y, bornée entre vide et plein) : **dégradé fixe** de
  `#CBC5E5` (gauche) à `#A330A4` (droite) ; le dégradé ne se « tasse »
  pas, on n'en voit que la part remplie (`AppColors.gaugeStart` /
  `gaugeEnd`) ;
- partie vide : transparente ;
- bord de **2 px en `gold.jpg`** (couleur dorée unie si l'image manque) ;
- pas de texte dans la barre : au-dessus, une ligne centrée « **Libellé**
  x/y » en 18 px (libellé en gras).

### Cartes, tuiles et aperçu des templates de rubrique (dessinés)

`lib/screens/widgets/rubric_look.dart` (partagé par la rubrique et
l'éditeur de template) :
- carte de catégorie : marbre sombre (`dark_theme/back.jpg`), coins
  arrondis 12 px, bord `Colors.grey.shade700` ; barre jaune 2 px sous le nom ;
- tuile nombre : 96 px, coins coupés 14 px, libellé 15 px juste au-dessus
  de la valeur 28 px (2 px d'écart) ; petite valeur 15 px dans un rond de
  24 px à cheval sur le bord du bas.

Éditeur de template : fond = `background.jpg` sur tout l'écran (répété vers
le bas), barre du haut transparente, comme la rubrique. Les cartes sont les unes sous les autres, chacune à
sa vraie largeur (1/3, 1/2, 2/3, pleine), calées à gauche. Les champs sont
montrés comme dans la rubrique avec des placeholders : nombre « X »
(petite valeur « x »), texte « texte », menu « — », date « date », jauge pleine
« max/max » sur une barre remplie, photo = sa forme grise. Le type du champ est écrit dessous, en
11 px gris. Tableau : libellés en haut, une ligne d'exemple dessous.

### Cartes : pas d'image

Icône Flutter **`Icons.explore`** (une boussole), d'**une seule
couleur** (ou texture) à choisir dans le menu du clic droit ; couleur par
défaut = la 1re couleur par défaut du thème. Pas de designs.

### Rubriques : `rubric/rubric_*.png`

- `rubric_scroll.png` : le **rouleau**, au fond, coloriable (couche 1 :
  blanc par défaut).
- `rubric_ribbon.png` : le **ruban**, au milieu, coloriable (couche 2 :
  Marbre sombre par défaut).
- `rubric_sceau_default.png` = sceau par défaut (couche 3 : `#A330A4` par
  défaut). Il a un
  **rond gris** (anneau) autour d'un disque blanc : les motifs ronds
  sont découpés dans ce disque. Le rond est retrouvé automatiquement
  dans l'image (pixels gris opaques) : s'il bouge, rien à changer dans
  le code.
- Deux sortes de designs :
  - **sceau** (posé sur le rouleau et le ruban) :
    - `rubric_sceau_<design>.png` (coloriable) ou
      `rubric_sceau_<design>_#.png` (non coloriable) : un sceau d'une
      seule image ;
    - `rubric_sceau_<design>_<n>.png` (marque `#` permise) : un sceau en
      couches ; **s'il n'a pas de couche 1**, `rubric_sceau_default.png`
      est mis dessous (ex. motif rond : `rubric_sceau_lune_2.png`) ;
  - **icône complète** : `rubric_<design>_<n>.png` (n ≥ 1), sans rouleau,
    ruban ni sceau. `<design>` ne peut pas être `ribbon`, `scroll`, ni
    commencer par `sceau`.
  Tous les designs se retrouvent donc facilement : `rubric_sceau_*` = des
  sceaux, les autres `rubric_*_<n>` = des icônes complètes.
- Pas de marque `d` pour les rubriques.
- Ronds de couleur, de gauche à droite : rouleau, ruban, puis les couches
  coloriables du sceau (icône complète : seulement ses couches).
- L'icône des rubriques est affichée à 88 % de sa case.
- Dans la fenêtre « Design », seul le sceau est montré (ou l'icône
  complète), **en grand** : les marges transparentes du PNG sont rognées
  automatiquement (pas besoin de recadrer l'image).

### Templates

- `template_back.png` : le chevalet (jamais colorié ; en **jaune
  `#FDC005`** dans la fenêtre « Ajouter »).
- `template_canva.png` : le canva, colorié (une seule couleur).

### Templates de rubrique

- `template_rubric.png` : le **timbre**, rogné au plus près (448 × 499 px),
  affiché à 90 % de la hauteur de sa case. Colorié (une seule couleur,
  blanc par défaut), le rond gris devient plus foncé.
- Au centre du rond gris : rien, ou une **icône globale en noir**, choisie
  dans « Design… » (clic droit).
- Une nouvelle rubrique reçoit l'icône de sa template dans son sceau
  (modifiable ensuite, rubrique par rubrique).

### Icônes globales — `global/`

- `global/<nom>.png` (ex. `potion.png`, affichée « Potion ») : une icône
  **blanche** sur fond transparent, **rognée au plus près** du dessin (pas
  forcément carrée). Tout PNG ajouté dans ce dossier est proposé partout.
- Où et comment :
  - **templates de rubrique** : dans le rond du timbre, en **noir** ;
  - **rubriques** : dans le rond du sceau par défaut, de la couleur (ou
    texture) du sceau **en plus foncé** (60 % de sa lumière) ;
  - **pins** : l'icône seule, coloriable, **centrée** sur le point.
- Taille dans un rond : 1,35 × le rayon intérieur du rond.
- La place des deux ronds est mesurée dans le code (`_sealDisc` et
  `_stampDisc`, `lib/screens/widgets/object_icons.dart`) : à refaire si
  `rubric_sceau_default.png` ou `template_rubric.png` change.
- Actuelles : `cristal`, `hache`, `potion`.

### Dictionnaires

- `dictionary_ink.png` : l'encrier, au fond (jamais colorié).
- `dictionary_quill.png` : la plume, devant, coloriée (une seule couleur,
  choisie au clic droit sur le dictionnaire).
- Les deux images sont rognées au plus près (359 × 644 px, pas carrées) et
  font exactement la même taille pour se superposer ; une marge en haut et
  en bas fait occuper au dessin 90 % de la hauteur, comme le chevalet.

### Calendriers

- Pas d'image : icône Flutter `calendar_month`, une seule couleur (ou
  texture), choisie au clic droit sur le calendrier.
- Vue mois : fond `scroll_background.jpg`, et le même cadre doré que la vue
  année, en grand. Bandeau (52 px) de la couleur exacte du mois : « (?)
  < Mois > » à gauche, l'année à droite, en noir ou blanc. Jours en marbre
  (`back.jpg`), traits discrets (blanc à 16 %), cases sans jour plus
  sombres.
- Vue année : même fond, une carte par mois. Bandeau (38 px) de la couleur
  exacte du mois, nom au milieu en noir ou blanc ; jours sur le marbre,
  traits très discrets (blanc à 7 %). Cadre doré aux coins creusés, petites
  étoiles à 4 branches dans les coins et sous le bandeau, dessinés par le
  code (`lib/screens/widgets/month_card_frame.dart`). Ni image, ni saison.
- Couleur du mois : doré `#FDC005` par défaut. En vue mois, les noms des
  jours et des semaines sont mis en valeur : cases de cette couleur avec un
  tiers de blanc, texte gras noir ou blanc comme les étiquettes. La case
  du coin (au-dessus des noms des semaines) a la couleur du bandeau.
- Image du mois (facultative), à gauche, coins ronds de 8 px : toute la
  hauteur, largeur d'un tiers au plus (le surplus est rogné).
  Seulement en vue mois, et pas sur téléphone.
  Code : `lib/screens/widgets/month_look.dart`.
- Saisons : seulement dans le résumé du mois (?) : rond de couleur + nom,
  souligné s'il est relié à une entrée de dictionnaire. Couleurs de
  départ : `#66BB6A`, `#FFCA28`, `#EF6C00`, `#64B5F6`.
- Évènements : bande de leur couleur (coins ronds, 20 px de haut), nom en
  blanc ou noir selon la couleur. Plusieurs jours : une seule bande par
  semaine, sous les traits de la grille, bouts ronds seulement au vrai
  début et à la vraie fin. Couleur de départ : `#5C8DD6`. Un seul
  jour et une icône choisie : l'icône seule (22 px, dessins des pins,
  section 11), dans la couleur de l'évènement. Carte d'un jour : une
  pastille aux bouts ronds par évènement.

### Textures (icônes et texte)

En plus des couleurs, on peut choisir une **texture** :
« Doré » (`gold.jpg`), « Marbre clair » (`light_theme/back.jpg`),
« Marbre sombre » (`dark_theme/back.jpg`).
- Icônes : chaque couche coloriable peut être texturée (même rendu : les
  gris deviennent une texture plus foncée).
- Texte (notes, pins, zones de texte, texte fixe) : couleur du texte et
  couleur de fond ; la texture est réduite à 40 % et répétée en miroir.
Code : `lib/utils/icon_textures.dart`, `lib/utils/text_textures.dart`.

### Fenêtre « Ajouter »

Dossier, note, fiche et carte : l'icône **par défaut**, exactement comme
un nouvel objet dans la grille (design « Par défaut », couleurs par
défaut). Template de fiche : chevalet jaune + canva blanc. Template de
rubrique : timbre blanc vide. Importer : icône Flutter
blanche (provisoire).
Disposition : accueil (la même dans tous les onglets) = 2 lignes de 3
(Importer, Dossier, Dictionnaire / Calendrier, Template de fiche,
Template de rubrique) ; dossiers = Importer, Dossier, puis Note,
Fiche, Carte.
Cadre : accueil = l'image `add_menu_home.png` (420 px de large au plus,
proportions de l'image, contenu centré dans le cadre doré et rétréci si
l'écran est petit) ; dossiers = le cadre des menus (`back.jpg` + bord
`gold.jpg`, provisoire), à la taille du contenu. Dans les deux : titre
« Ajouter » souligné, puis les cases (120 px de large chacune, icônes
80 px, texte et icônes en **blanc**), chaque ligne centrée.

### Étiquettes

Pastille : rectangle aux deux bouts ronds, rempli de la couleur de
l'étiquette (toutes les couleurs, plus doré, marbre clair, marbre
sombre), sans bord. Texte en **noir** sur un fond clair (doré, marbre
clair, couleur claire), en **blanc** sur un fond foncé (marbre sombre,
couleur foncée). 13 px dans les menus, 10 px sous le nom des objets
(résultats de recherche). Gestion : Paramètres → Gestion des designs →
Étiquettes (icône Flutter `sell`, provisoire). Code :
`lib/screens/widgets/tag_pill.dart`.

---

## 9. Jauges — `rating/`

- 3 images par jauge : `<nom>_full.png` (fond de l'icône pleine, colorié),
  `<nom>_line.png` (contour de l'icône pleine), `<nom>_empty.png` (icône
  vide). Les 3 sont obligatoires, sinon la jauge est ignorée.
- Nom en plusieurs mots : séparés par `_` (c'est le **dernier** `_` qui
  sépare l'état). Nom affiché : les `_` deviennent des espaces.
- Une jauge dont les images disparaissent reste en base (les zones qui
  l'utilisent ne sont pas supprimées).
- Code : `lib/services/rating_service.dart`.

Jauges actuelles : `cercle`, `coeur`, `etoile`, `etoile_ronde`, `losange`.

---

## 10. Formes des zones photo — `photo_zone/`

- PNG : forme **opaque** sur fond **transparent**. Les marges
  transparentes sont retirées automatiquement.
- Tout PNG ajouté apparaît dans le menu des formes (nom = nom du fichier).
- `circle.png` = forme par défaut.
- Zone **vide** : toujours la forme en **gris 9E9E9E** opaque, avec l'icône
  **image avec un +** (blanc à 90 %, 30 % de la zone) au centre, partout
  (template de fiche, fiche, rubrique, template de rubrique, aperçus de
  « Gestion des designs »). Les couleurs du PNG ne sont jamais montrées.
- Forme ajoutée par l'utilisateur (création ou import) : enregistrée
  **en gris** (seule la transparence est gardée).
- Contour **noir fin** (≈ 1 px à l'écran) qui suit la forme, seulement
  **en édition** (template, fiche en édition) ; **aucun contour en lecture**.
  Les zones « sous le fond » gardent leur contour en pointillés. Pas besoin
  de le dessiner dans le PNG. Les champs photo des rubriques n'ont pas de
  contour.
- Code : `lib/utils/shape_catalog.dart` (recadrage, mise en gris),
  `lib/screens/widgets/empty_photo_shape.dart` (gris + icône),
  `lib/screens/widgets/photo_zone_widget.dart` (contour).

Formes actuelles : `circle`, `square`.

---

## 11. Pins des cartes — `pins/`

- PNG transparent, **carré** (ex. 128 × 128).
- **Même système de designs que les dossiers et les fiches** (section 8) :
  `pin_<design>_<marque><n>.png`, couches, `#` = non coloriable, `d` =
  posé sur `pin_default.png`.
- Le point désigné sur la carte = le **milieu du bas** de l'image : la
  pointe tout en bas, au centre. Exception : les **icônes globales**
  (section 8), centrées sur le point.
- Par défaut : design `pin_default`, couleurs par défaut des objets
  (une seule couche : blanc).
- Le menu « Apparence » d'un pin propose les designs (1re case « + » :
  nouveau design), un rond de couleur par couche coloriable, et la taille.
- Code : `lib/utils/icon_catalog.dart` (`PinIcon` dans
  `lib/screens/widgets/pin_widgets.dart`).

Designs actuels : `default` (`pin_default.png`), `flag`
(`pin_flag_#1.png` non coloriable + `pin_flag_2.png` coloriable).

---

## 12. Polices — `assets/fonts/`

Audiowide, Balans, Balans Line, CAT Altenglisch, Cardo (regular, bold,
italic), Cinzel, EB Garamond (et italique), Lexend, MedievalSharp,
Orbitron, Pirata One, UnifrakturMaguntia.
Déclarées dans `pubspec.yaml`, proposées dans les barres d'outils.

**Grands titres** en **CAT Altenglisch**, sans gras (`kTitleFont` dans
`lib/utils/theme_assets.dart`) : « Paramètres » (34 px, souligné d'un trait doré
presque collé aux lettres), titres des
fenêtres-menus (24 px), « Ajouter » (34 px, souligné, en haut du cadre),
nom de l'accueil et des dossiers (99 px à l'échelle du design), nom dans
la bande du haut des notes (lecture et édition), cartes, fiches et
templates (25 px, ou 35 % de la hauteur de la bande ; orné de chaque
côté d'un point et d'un petit trait dorés, au milieu des minuscules :
`——  •  Nom  •  ——`, voir `screens/widgets/ornate_title.dart`), titres des
fenêtres de recadrage (18 px). Les titres de section des paramètres
restent dans la police par défaut. Licence de Balans : `assets/fonts/Balans-OFL.txt`.

---

## 13. À vérifier (anomalies relevées)

- **Images non utilisées** : supprimées (`home_background.jpg`,
  `template_modification.png`, `light_theme/empty_button.png`,
  `pins/LISEZ-MOI.txt`). Les notes utilisent toujours
  `dark_theme/scroll_background.jpg` (elles sont toujours en sombre).
- **Thème clair** : il a toutes les images du sombre. Celles qu'il avait
  déjà sont restées les siennes, et certaines
  diffèrent encore du sombre : `background.jpg` (ancienne
  maquette violette), `back.jpg` (marbre beige), `add_menu_home.png`
  (1129 × 846 au lieu de 1125 × 861), barres d'outils (vérifier que les
  séparateurs sont aux mêmes places que dans le sombre).

---

## 14. Images ajoutées depuis l'appli

Paramètres → « Gestion des designs » : un bouton par sorte (Dossier,
Note, Fiche, Carte, Pin, Jauge, Zone photo). Chacun ouvre une
fenêtre : 1re case **« + »** (création), puis les images ajoutées par
l'utilisateur ; un clic sur l'une propose de la **supprimer** (seulement
depuis les paramètres). Les objets qui l'utilisaient reprennent
l'apparence par défaut (design `default`, jauge : la 1re de l'appli par
ordre de nom, zone photo : `circle`).

Le « + » est aussi la 1re case des fenêtres de choix (design d'un
dossier / d'une note / d'une fiche / d'une carte, apparence d'un pin, choix d'une jauge, choix d'une
forme) : il ouvre directement la création, et l'élément créé est choisi.

Création :
- **Dossier** : soit une icône complète (couches importées, PNG ou JPEG),
  soit des images recadrées (comme une zone photo) et découpées dans la
  forme de `folder_background.png`, posées sur `folder_default.png`
  (marque `d`). Chaque image ajoutée est recadrée.
- **Fiche** : soit une icône complète, soit des images recadrées et
  découpées dans la forme de `sheet_default_1.png`, posées dessus, avec
  `sheet_default_2.png` (le cadre) par-dessus. Enregistrées en
  `sheet_<nom>_2.png`, `_3`… ; la dernière finit par `_end`.
- **Note** : soit une icône complète, soit des images recadrées et
  découpées dans la forme de `note/crop_shape.png`, posées sur
  `note_default_1` à `3`. Enregistrées en `note_<nom>_4.png`, `_5`…
- **Icône complète** (« à partir de rien », tous les objets) : un
  **curseur de taille** (25 % → 150 %, pas de 5 %) réduit ou agrandit
  TOUTES les couches ensemble, autour du centre. Le carré de l'aperçu =
  la place d'une icône dans les menus. Les images sont enregistrées
  zoomées (transparent autour si réduites, bords coupés si agrandies).
- **Rubrique** : icône complète (`rubric_<nom>_1.png`…), nouveau sceau
  (rouleau et ruban gardés, `rubric_sceau_<nom>.png`), ou motif rond :
  l'image est recadrée en rond et remplit le disque à l'intérieur du rond
  gris de `rubric_sceau_default.png` (`rubric_sceau_<nom>_2.png`,
  coloriable par défaut). Le nom ne peut pas commencer par `sceau`.
  (Les cartes n'ont plus de designs.)
- **Pin** : toujours une icône complète.
- Pour chaque couche : case « coloriable » (sinon `#`), flèches pour la
  passer vers le fond / l'avant, grand aperçu (couches coloriables dans
  les couleurs par défaut : blanc, marbre sombre, puis dégradé). Rappel affiché : une couche coloriable doit être en
  blanc / gris. Puis un **nom** de design, pas déjà pris (pas de mot
  comme `2` ou `d2`, pas de `\ / : * ? " < > | # . %`, pas `default`,
  `background`, `fond`, `scroll`, `ribbon` ; les espaces deviennent `_`).
- **Jauge** : nom + image **vide** et **pleine** (obligatoires) + **bord**
  (facultatif ; avec un bord, la jauge se colorie comme celles de
  l'appli).
- **Zone photo** : un PNG (forme opaque sur fond transparent) + un nom.

Rangement : dossier de l'appli (Windows :
`AppData\Roaming\…\user_graphism\`), mêmes noms que dans `lib/graphism/` :
`folder/`, `map/`, `pin/` (couches), `rating/` (`<nom>_empty.png`,
`_full.png`, `_line.png`), `photo_zone/` (`<nom>.png`). Les JPEG sont
convertis en PNG. Code : `lib/services/user_graphism.dart`,
`lib/screens/widgets/graphism_manager.dart`.
