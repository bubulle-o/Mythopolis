# 🏛️ Mythopolis

*La cité des mythes : une application pour bâtir et organiser des univers fictifs.*

Mythopolis sert à préparer et à garder en ordre un univers de jeu de rôle ou de fiction : notes, fiches de personnages, cartes, dictionnaires, calendriers inventés… Tout peut être relié par des liens, retrouvé par une recherche et partagé sous forme de fichier.

Le nom vient du grec *mythos* (récit) et *polis* (cité).

- **Plateforme** : Windows
- **Technologies** : Flutter / Dart, base de données SQLite locale
- **Données** : tout reste sur l'ordinateur, sans compte ni connexion

## Sommaire

1. [Vue d'ensemble](#1-vue-densemble)
2. [Naviguer dans l'appli](#2-naviguer-dans-lappli)
3. [Les objets](#3-les-objets) : [dossiers](#dossiers), [notes](#notes), [fiches](#templates-de-fiche-et-fiches), [rubriques](#templates-de-rubrique-et-rubriques), [cartes](#cartes), [dictionnaires](#dictionnaires), [calendriers](#calendriers), [scènes et frises](#scènes-et-frises)
4. [Outils communs](#4-outils-communs)
5. [Paramètres et personnalisation](#5-paramètres-et-personnalisation)
6. [Raccourcis et gestes](#6-raccourcis-et-gestes)
7. [Lancer le projet](#7-lancer-le-projet)
8. [Organisation du code](#8-organisation-du-code)
9. [Données et fichiers](#9-données-et-fichiers)
10. [Limites actuelles](#10-limites-actuelles)

---

## 1. Vue d'ensemble

| Objet | À quoi il sert | Où il se trouve |
|---|---|---|
| **Dossier** | Range les autres objets, sur autant de niveaux que voulu | Accueil et dossiers |
| **Note** | Texte mis en forme, avec images, liens et bannière | Dans un dossier |
| **Fiche** | Pages illustrées à remplir, créées à partir d'une template de fiche | Dans un dossier |
| **Rubrique** | Formulaire à remplir, créé à partir d'une template de rubrique | Dans un dossier |
| **Carte** | Image sur laquelle on pose des épingles | Dans un dossier |
| **Dictionnaire** | Mots et définitions de l'univers | Accueil |
| **Calendrier** | Calendrier entièrement réglable, avec des évènements | Accueil |
| **Scène** | Moment de l'histoire : résumé et texte, ou note liée | Dans un dossier |
| **Frise** | Suite de scènes reliées dans le temps | Accueil |
| **Template** | Modèle de fiche ou de rubrique | Accueil |

**Fiche ou rubrique ?** Les deux se remplissent à partir d'un modèle, mais leur lien avec lui est différent :

| | Fiche | Rubrique |
|---|---|---|
| Mise en page | Libre : zones posées sur une page, avec image de fond | Automatique : champs rangés en catégories et onglets |
| Lien avec la template | **Copie** : modifier la template ne change pas les fiches existantes | **Lien direct** : modifier la template change toutes ses rubriques |
| Supprimer la template | Possible, les fiches restent | Refusé tant qu'une rubrique l'utilise |

---

## 2. Naviguer dans l'appli

### Accueil

Quatre onglets en ruban, à gauche : **Dossiers**, **Dictionnaires**, **Chronologie** (calendriers puis frises) et **Templates** (rubriques puis fiches).

### Dossier

Cinq onglets : **Tout**, **Dossiers**, **Notes**, **Rubriques & Fiches** et **Cartes & Scènes**.

### Boutons ronds, en bas à droite

- **Paramètres**
- **+** : ouvre la fenêtre « Ajouter », la même dans tous les onglets d'un écran
  - accueil : importer, dossier, dictionnaire, calendrier, template de fiche, template de rubrique
  - dossier : importer, dossier, note, fiche, rubrique, carte, scène
- **Recherche**
- **Retour** (dans les dossiers)

### Ouvrir et gérer un objet

| Geste | Dossiers, notes, fiches, rubriques, cartes, scènes | Dictionnaires, calendriers, frises | Templates |
|---|---|---|---|
| Clic | Étiquettes et « Cité par » | | Ouvre l'éditeur |
| Double clic | Ouvre l'objet | Ouvre l'objet | |
| Clic droit | Menu des actions | Menu des actions | Menu des actions |

Le menu des actions contient, selon l'objet : couleurs et design de l'icône, Renommer, Déplacer, Dupliquer, Supprimer, Exporter.

Un objet existant s'ouvre en **lecture** ; un objet tout juste créé s'ouvre directement en **édition**. Un bouton permet de passer de l'un à l'autre.

### Tutoriel

Au premier démarrage, l'appli crée un dossier **Tutoriel** : des notes, une carte, une fiche, une rubrique et des scènes, qui expliquent chacune leur fonctionnement. Il se lit sans passer en édition : des captures de l'appli (`lib/graphism/tutorial/`) montrent les écrans d'édition. Leur dictionnaire, leur calendrier, leur frise et leurs templates sont dans les onglets de l'accueil.

- **Paramètres → Afficher le tutoriel** le montre ou le masque à l'accueil et dans la recherche.
- Pour l'instant, il se modifie comme le reste. Il n'est écrit qu'une fois : l'appli ne le recrée que s'il n'en reste aucun objet.
- Son contenu de départ est dans `lib/graphism/tutorial/` : `tutoriel.json` (une copie du tutoriel corrigé dans l'appli) et ses images. [tutorial_service.dart](lib/services/tutorial_service.dart) l'écrit dans la base.

---

## 3. Les objets

### Dossiers

- Un dossier peut contenir des dossiers, des notes, des fiches, des rubriques et des cartes.
- Il peut être déplacé dans un autre dossier ou à l'accueil (« Bureau »), mais pas dans lui-même.
- **Supprimer un dossier supprime tout son contenu**, après confirmation.

### Notes

- Texte mis en forme avec la barre d'outils complète (voir [Barre d'outils de texte](#barre-doutils-de-texte)).
- **Images** dans le texte : recadrées à l'insertion, redimensionnables en tirant un coin.
- **Bannière** en haut de la note, au format 8:1 : ajouter, recadrer, supprimer.
- **Sauvegarde automatique** une seconde après la dernière modification, et en quittant l'éditeur. Si elle échoue en quittant (ou en passant en lecture, ou en fermant l'appli), l'appli propose de réessayer, de rester ou de quitter sans enregistrer. Pareil pour les scènes.

### Templates de fiche et fiches

#### Créer une template

Trois façons de choisir le format des pages (2048 px maximum par côté) :

- **Prédéfini**, en portrait ou en paysage : A4, A5, carte TCG, carte classique, tarot, 3:4, 9:16, carré ;
- **Sélecteur** : largeur et hauteur libres ;
- **Image** : la page prend la taille de l'image.

#### Composer une page

La barre d'outils de l'éditeur permet d'ajouter :

| Élément | Description |
|---|---|
| **Zone de texte** | Sera remplie dans la fiche. Son texte d'exemple donne le style du texte tapé ; il est invisible en lecture. |
| **Texte fixe** | Identique dans toutes les fiches (titres, libellés). |
| **Zone photo** | Accueille une photo découpée selon une forme. Peut passer sous l'image de fond. |
| **Jauge** | Jusqu'à 20 icônes pleines ou vides, en ligne, sur plusieurs lignes ou en cercle, avec couleurs réglables. |
| **Menu déroulant** | Liste de choix, chacun avec un texte et/ou une image. |

La barre donne aussi accès à l'**image de fond** (recadrage, rotation) et au **panneau des pages** (ajouter, dupliquer, supprimer, réordonner).

Les zones se déplacent, se redimensionnent, se dupliquent et changent de niveau par clic droit. L'ordre se règle entre zones de même type ; d'arrière en avant, l'empilement est : photos, textes, jauges, menus déroulants.

#### Remplir une fiche

- Une nouvelle fiche reçoit une copie de la **première page** de sa template. Les autres pages s'ajoutent une par une, dans leur version actuelle.
- **Texte** : on clique dans la zone et on écrit. Une zone vidée retrouve son texte d'exemple.
- **Photo** : clic pour la choisir et la recadrer, clic droit pour la changer ou la retirer.
- **Jauge** : clic sur une icône pour choisir la valeur, double clic pour revenir à 0, clic droit pour le nombre d'icônes visibles et les couleurs.
- **Menu déroulant** : clic pour choisir ; « — » vide la zone.
- Le bouton « Modifier la template » ouvre son éditeur. Si la template est supprimée, la fiche reste utilisable mais on ne peut plus y ajouter de pages de la template.

### Templates de rubrique et rubriques

#### Structure d'une template

**Onglets → catégories → champs et tableaux**

- **Onglets** : au moins un (« Général » au départ). S'il n'y en a qu'un à montrer, la barre est masquée dans la rubrique.
- **Catégories** : chacune est une carte de largeur 1/3, 1/2, 2/3 ou pleine. Les cartes se rangent automatiquement, le plus haut possible.
- **Champs** : affichés en **ligne**, ou en **tuile** pour les nombres et les menus déroulants.
- **Tableaux** : un champ par colonne, largeurs réglables. Au moins 2 colonnes, et au plus 4, 6, 8 ou 12 selon la largeur de la carte.

Tout se réorganise par glisser-déposer avec les poignées ≡.

#### Types de champs

| Type | Particularités |
|---|---|
| **Texte** | Mis en forme, avec liens ; la case grandit avec le texte |
| **Nombre** | Entier ou décimal, unité facultative, petite valeur facultative (par exemple un bonus) |
| **Photo** | Forme et largeur (40 à 1000 px) réglées dans la template |
| **Menu déroulant** | Choix avec texte et/ou image |
| **Jauge** | Barre « x/y » : y est fixé dans la template, x se règle dans la rubrique |
| **Date** | Date d'un calendrier de l'appli ; elle s'écrit, ou se choisit d'un clic dans le calendrier (icône à gauche) ; en lecture, un clic ouvre ce calendrier au bon mois |

#### Remplir une rubrique

- Tout est enregistré pendant la saisie.
- Chaque rubrique a ses propres lignes de tableau : ajout, suppression et réorganisation.
- En **lecture**, les champs, lignes, catégories et onglets vides sont masqués. Une jauge reste toujours visible.
- Un clic sur le titre d'une catégorie la replie.
- Une modification de la template qui effacerait des valeurs déjà remplies demande en général confirmation.

### Cartes

- Une carte est une image, affichée avec zoom et déplacement.
- **Édition** : ajouter une épingle puis cliquer sur la carte, la déplacer en la glissant, changer son texte ou son apparence (design, couleurs, taille), la supprimer, ou changer l'image de la carte. Les épingles gardent alors leur position relative.
- **Lecture** : le survol d'une épingle montre son nom, un clic ouvre une bulle avec son texte et ses liens.

### Dictionnaires

- Les mots sont classés de A à Z sous des lettrines, comme dans un vrai dictionnaire.
- Une entrée contient un **mot** et une **définition**, plus, si on le souhaite, une prononciation, un type et un genre.
- Une barre de recherche est disponible dans chaque dictionnaire.
- Un mot peut être cité dans n'importe quel texte qui accepte les liens : il est suivi du repère **✦**. En lecture, un clic affiche sa définition.
- Supprimer un mot transforme ses citations en texte simple.

### Calendriers

#### Réglages

Un nouveau calendrier est prérempli avec les valeurs du vrai monde. Tout est modifiable, avec enregistrement immédiat :

- heures par jour et minutes par heure ;
- jours de la semaine et mois : nom, ordre, nombre ; pour chaque mois, durée, couleur et image ;
- **jours hors mois**, comptés ou non dans la semaine ;
- **saisons** : nom, couleur, date de début, lien facultatif vers un mot du dictionnaire ;
- **calendriers associés** ;
- options avancées : semaine qui continue ou recommence à chaque mois, noms des semaines, années bissextiles, ères et nom des années avant l'an 1.

#### Affichage

- **Vue mois** : grille des jours avec les évènements. Le bouton **(?)** résume le mois : nombre de jours, saisons, jours hors mois, nombre d'évènements (scènes comprises). Il liste aussi les scènes sans jour précis, et les frises à afficher.
- **Vue année** : tous les mois en petit ; un clic en ouvre un. Sous chaque jour, un point de couleur par évènement ou scène. S'il manque de la place, un rond blanc dit combien d'autres il y en a.
- Un clic sur le nom du mois ou sur l'année ouvre « Aller à ».
- Un clic sur un jour ouvre sa carte : équivalents dans les calendriers associés et liste des évènements.
- Le calendrier se rouvre sur le dernier mois consulté.

#### Évènements

Un calendrier ne contient que des évènements qui **se répètent**. À la création, on choisit un type, qui ne change plus ensuite :

- **Évènement**, avec deux débuts possibles :
  - **depuis toujours** : chaque année à la même date, même dans les années passées ; on donne le jour, le mois et la durée, sans année ;
  - **à une date** : chaque semaine, mois ou année, ou répétition personnalisée ; sans fin, jusqu'à une date ou un nombre de fois.
- **Naissance** : un nom, une date de naissance complète et, si on veut, une date de mort et un lien vers une fiche, une note ou une rubrique. Le calendrier affiche la naissance, un anniversaire par an avec l'âge, puis la mort. Le jour de la mort et après, il n'y a plus d'anniversaire.

Pour les deux types :

- Seuls le nom et la première date sont obligatoires.
- À gauche de chaque date, une icône ouvre le calendrier : un clic sur un jour remplit la date.
- Autres informations : couleur, description, lieu, participants, liens et images (et, pour un évènement, icône, et heures ou journée entière). Le lieu, les participants et les liens peuvent ouvrir un objet de l'appli ; un participant peut aussi être un simple nom écrit.
- Un évènement apparaît en bande, ou sous forme d'icône s'il en a une et ne dure qu'un jour. Sur plusieurs jours, l'icône est devant le nom.
- Un jour trop plein, les évènements d'un seul jour sans icône deviennent des ronds de couleur avec leur première lettre. Ceux de plusieurs jours restent en bande, sauf s'il n'y a plus de place. Un rond blanc dit combien ne sont pas montrés ; un clic dessus ouvre la carte du jour.
- Un clic droit sur un évènement change son icône ou sa couleur, pour toutes ses répétitions. Pour une naissance, seulement la couleur.
- Une date qui n'existe pas tous les ans (29 février) tombe le dernier jour du mois les autres années.
- Modifier un évènement propose « Celle-ci et les suivantes » ou « Toutes » ; le supprimer propose aussi « Celle-ci ». Une naissance se modifie et se supprime toujours en entier.

#### Calendriers associés

Deux calendriers sont reliés par une **date commune** ; l'appli calcule toutes les autres correspondances, même si leurs jours n'ont pas la même durée. Les liens se suivent : si A est relié à B et B à C, alors A et C correspondent aussi.

Dans le résumé du mois (?), des cases à cocher affichent les évènements des calendriers associés. Ils sont convertis à la bonne date, mais ne se modifient que dans leur propre calendrier.

Une naissance et une mort sont converties au jour qui correspond à minuit dans leur calendrier ; l'heure n'est jamais affichée. Les anniversaires, eux, sont recalculés dans le calendrier regardé : la date et l'âge peuvent donc être différents d'un calendrier à l'autre.

#### Scènes dans le calendrier

Une scène datée apparaît dans le calendrier comme un évènement, avec son icône et sa couleur (blanc si elle n'en a pas). Un clic montre son résumé et son encadré ; **Ouvrir la scène** mène à sa page, pour la modifier. Un clic droit change son icône ou sa couleur, même depuis un calendrier associé.

- Sans icône, c'est une bande avec son nom.
- Si la date n'a pas de jour précis, la scène est seulement dans le résumé du mois (?) : « Pendant ce mois » ou « Pendant cette année ». Sans date, elle n'apparaît pas.
- Les cases « Frises affichées » du résumé (?) montrent ou cachent les scènes d'une frise. Ce sont les mêmes cases que dans la vue **Frises** du calendrier.
- Une scène sur plusieurs frises disparaît seulement quand toutes sont décochées. Une scène sans frise est toujours montrée.
- Les scènes d'un calendrier associé suivent la case de ce calendrier. Leurs dates sont converties.

### Scènes et frises

Une **scène** est rangée dans un dossier, comme une note. Elle peut être sur une ou plusieurs **frises**, ou sur aucune. Sa page a deux onglets : **Scène**, et **Frise** (le dessin de ses frises). Elle a un mode lecture et un mode édition, et s'enregistre toute seule.

L'onglet **Scène** montre une bannière, un résumé et un texte, tous facultatifs. Le texte est :

- soit **écrit dans la scène**, avec la barre d'outils des notes ;
- soit celui d'une **note liée**, montré avec la bannière de la note. Il se modifie dans la note (bouton « Modifier la note »). Une note peut servir à plusieurs scènes.

À droite, un **encadré** montre le temps, le statut (?, Prévu, Joué, Abandonné), la position par rapport à d'autres scènes, le lieu (un texte, relié si on veut à un objet de l'appli, sauf une scène, qu'un clic ouvre), les participants et des lignes personnalisées. Le texte passe à gauche de l'encadré, puis dessous sur toute la largeur. Dans une fenêtre étroite, l'encadré est au-dessus.

En édition, le cadre **Apparence** choisit l'image, l'icône et la couleur de la scène. Elles se changent aussi au clic droit sur la scène.

- L'**image** est dans le carré de la pellicule, dans les dossiers, et en rond sur la frise. Elle est personnelle : elle n'est pas proposée aux autres scènes.
- L'**icône** se choisit parmi les dessins des épingles, comme pour les évènements. Elle sert dans les calendriers, et sur la frise si la scène n'a pas d'image.
- La **couleur** sert dans les dossiers, sur la frise et dans les calendriers.

Lier une note efface le texte et la bannière de la scène (l'appli prévient avant). Retirer la note ne copie rien. Si la note est supprimée, la scène garde une copie de son texte et de sa bannière.

Une frise a un nom, une couleur et, si on veut, un calendrier. Ouverte, elle dessine ses scènes dans le temps. À 100 %, toute sa hauteur tient à l'écran ; un bouton y revient après un zoom.

- Une frise se crée **en même temps qu'une scène**, dans la fenêtre « Nouvelle scène », et seulement là. Si on annule la scène, la frise n'est pas gardée.
- Une scène ne peut être sur plusieurs frises que si elles ont le même calendrier, des calendriers associés, ou toutes aucun calendrier. Changer le calendrier d'une frise, supprimer un calendrier ou une association est refusé si cela casse cette règle ; le message nomme les scènes concernées.
- Le clic droit sur une frise permet de la renommer, de changer sa couleur ou son calendrier, et de la supprimer. Ses scènes restent dans leurs dossiers.
- Dans un calendrier, le bouton **Frises**, en haut à droite, dessine toutes ses frises ensemble. La légende permet de les cocher et de les placer en haut ou en bas.
- Supprimer un calendrier ne supprime pas ses frises : elles n'ont simplement plus de calendrier. C'est refusé si des scènes ont une date de ce calendrier.
- Le clic droit sur une scène permet de **changer ses frises** : on coche parmi celles qui existent.
- Dupliquer une scène garde tout son contenu, ses frises et ses étiquettes, mais pas son temps ni ses positions.

#### Temps et positions

Le **temps** d'une scène est une date, une période (début et fin) ou une durée seule.

- Pour une date, seule l'année est obligatoire. « An 3 » veut dire « à un moment de l'an 3 ». Dans une période, un début ou une fin au jour près compte en entier : « du 1 au 31 Janvier » occupe tout le mois.
- La date s'écrit dans le calendrier d'une frise de la scène (à choisir s'il y en a plusieurs). Sans calendrier, seule une durée est possible.
- À gauche de la date, une icône ouvre ce calendrier : un clic sur un jour remplit la date, au jour près.
- Si la scène quitte sa frise, ou si la frise est supprimée, elle garde sa date.

La **position** place une scène avant, après, pendant (entièrement dedans) ou en parallèle (en même temps, au moins en partie) d'une autre.

- Elle appartient à une seule frise, et se voit des deux scènes : « Après : Le bal » d'un côté, « Avant : La bataille » de l'autre. L'inverse de « Pendant » s'écrit « Contient ».
- Si B quitte la suite A, B, C (ou est supprimée), A reste avant C.
- Supprimer une frise supprime ses positions.

Un changement qui crée une **contradiction** est refusé, et le message nomme les scènes. Cela vaut aussi pour les réglages d'un calendrier et le changement de calendrier d'une frise. La vérification porte sur toutes les frises à la fois.

Quand une frise passe à un calendrier associé, les dates de ses scènes sont converties. Un mois ou une année seuls ne tombent pas juste : on prend celui qui contient leur milieu.

#### Participants

Un **participant** est un nom écrit dans l'encadré. En lecture, un clic sur son nom ouvre une fenêtre avec ce qui est rempli : image, rôle, âge, effet de la scène sur lui, et liens vers des objets de l'appli. En édition, un clic sur son nom modifie tout cela.

- L'**âge** s'écrit à la main, ou se calcule : « Choisir sa naissance » ouvre le calendrier, et un clic sur un jour suffit : rien n'est ajouté au calendrier. Les naissances déjà notées, celles des calendriers associés comprises, y sont montrées. Si le jour en a déjà, sa carte s'ouvre : on en choisit une, ou « + Nouvelle » prend simplement ce jour. L'âge écrit à la main passe avant l'âge calculé.
- L'âge calculé est celui au début de la scène, compté dans le calendrier de sa date. Si la naissance est notée dans un calendrier, il suit ses corrections. Si la date est incomplète, il s'écrit « 24 ou 25 ans ». Il reste vide sans date, ou avant la naissance.
- Chaque scène a ses propres participants. **Reprendre d'une autre scène** copie un participant d'une scène des mêmes frises : son nom, son image, sa naissance et ses liens, mais pas son rôle, l'effet ni l'âge écrit à la main.
- Supprimer une naissance, ou le calendrier de sa date, ne supprime pas le participant.

#### Lignes personnalisées

**Ajouter une ligne** ajoute une ligne à l'encadré d'une scène : on choisit son nom et son type, puis on la remplit dans l'encadré. Une ligne vide n'est pas montrée en lecture.

- Types : texte simple, nombre (avec une unité si on veut), photo, jauge (« 7/10 » et sa barre), date. Le type ne change plus une fois la ligne créée ; le crayon change son nom et ses réglages.
- La poignée ≡ la déplace n'importe où dans l'encadré, même entre deux lignes de base.
- Une date s'écrit dans le calendrier d'une frise de la scène. Sans calendrier, le type Date n'est pas proposé. Supprimer le calendrier vide la date (l'appli prévient avant) ; la ligne reste.
- **Reprendre les lignes d'une autre scène** copie les lignes d'une scène des mêmes frises, sans leurs valeurs. Celles dont le nom existe déjà ne sont pas reprises.

---

## 4. Outils communs

### Barre d'outils de texte

La même barre sert partout, avec plus ou moins de boutons selon l'endroit :

- annuler et rétablir ;
- 12 polices, taille, titres ;
- gras, italique, souligné, barré, indice, exposant, code ;
- couleur du texte (y compris doré et marbres) et couleur de fond ;
- alignement, listes, cases à cocher, citation, retrait ;
- lien web, lien interne, mot du dictionnaire (sauf dans les templates de fiche) ;
- image, recherche dans le texte et bannière (notes et scènes seulement).

### Liens internes

Un texte peut contenir un lien vers un dossier, une note, une fiche, une rubrique ou une carte. En lecture, un clic ouvre l'objet. Un lien web s'ouvre dans le navigateur, après confirmation.

Quand la cible est supprimée, le lien est retiré et le texte reste.

### Cité par

Le menu du clic gauche liste les notes, fiches, rubriques, cartes et scènes dont le texte contient un lien vers l'objet. Il liste aussi les scènes dont l'objet est la note liée ou le lieu, ou est lié à un participant.

### Étiquettes

Des étiquettes colorées peuvent être posées sur les dossiers, notes, fiches, rubriques, cartes et scènes. On les crée dans **Paramètres → Gestion des designs → Étiquettes**, puis on les ajoute depuis le menu du clic gauche.

### Recherche

- Elle ignore les majuscules et les accents, et porte sur les **noms** et les **étiquettes**, pas sur le contenu des textes.
- Depuis l'accueil, elle couvre toute l'appli (dossiers, notes, fiches, rubriques, cartes, scènes, dictionnaires et leurs mots, calendriers, frises) et montre le chemin de chaque résultat. Les templates n'en font pas partie.
- Dans un dossier, elle filtre son contenu.

### Export et import

Un objet s'exporte dans un fichier **`.mytho`**, qui contient ses données et ses images. Un dossier est exporté avec tout son contenu.

- Un dossier ou une scène emporte les frises de ses scènes, leur calendrier et les calendriers associés dont leurs dates ont besoin. Une frise emporte toutes ses scènes ; un calendrier emporte ses évènements, mais pas ses frises.
- Les scènes d'une frise rangées hors du dossier exporté ne partent pas ; l'ordre entre les autres est gardé.
- Si un calendrier du même nom existe déjà, l'appli propose de l'utiliser (seulement si les réglages sont identiques) ou d'ajouter celui du fichier.
- Une frise importée depuis l'accueil demande dans quel dossier ranger ses scènes.
- L'export embarque aussi ce dont l'objet a besoin : designs, jauges et formes personnalisés, templates de rubrique, dictionnaires des mots cités.
- Un nom déjà pris devient « Nom 2 ».
- Un dictionnaire cité est fusionné avec celui qui porte le même nom ; une template de rubrique identique est réutilisée.
- Une rubrique emporte aussi le calendrier de ses champs Date.
- Une fiche importée n'est plus reliée à sa template.
- Les liens vers des objets absents du fichier deviennent du texte simple.
- Une note, une fiche, une rubrique, une carte ou une scène importée depuis l'accueil va dans un dossier « Import ».

---

## 5. Paramètres et personnalisation

- **Tri**, commun à toute l'appli : par catégorie, alphabétique ou dernière modification.
- **Restaurer une copie** : revenir à une copie de la base, choisie par sa date (voir [Protection des données](#protection-des-données)).
- **Gestion des designs** : créer, renommer ou supprimer ses propres images.

| Élément | Ce qu'on peut créer |
|---|---|
| Dossier, note, fiche, rubrique, épingle | Une icône en plusieurs couches, coloriables ou non |
| Dossier, note, fiche | Une image découpée dans la forme de l'icône |
| Rubrique | Un sceau |
| Jauge | Une icône vide, une pleine et un contour facultatif |
| Zone photo | Une forme, à partir d'un PNG transparent |

Chaque couche coloriable d'une icône accepte une couleur unie, du doré, du marbre clair ou du marbre sombre. Supprimer un design rend l'apparence par défaut aux objets qui l'utilisaient.

---

## 6. Raccourcis et gestes

| Geste | Effet | Où |
|---|---|---|
| Ctrl + molette | Zoom vers la souris | Fiches, templates de fiche, cartes, frises |
| Molette / Maj + molette | Défilement vertical / horizontal | Fiches, templates de fiche, cartes |
| Molette / Maj + molette | Écarter les scènes (graduations plus fines) / défilement horizontal | Frises |
| Clic molette maintenu | Déplacer la vue | Fiches, templates de fiche, cartes |
| Ctrl + D | Dupliquer la zone sélectionnée | Templates de fiche |
| Suppr | Supprimer la zone sélectionnée | Templates de fiche |
| Double clic sur une zone | Modifier le texte, la taille des icônes ou les options | Templates de fiche |
| Glisser une icône de texte | Poser la zone à l'endroit voulu | Templates de fiche |
| Ctrl + Z | Annuler | Éditeurs de texte |

---

## 7. Lancer le projet

Il faut le SDK Flutter (Dart 3.12.2 ou plus récent) et les outils C++ de Visual Studio pour compiler sous Windows.

```bash
flutter pub get               # installe les dépendances
flutter run -d windows        # lance l'appli
flutter analyze               # vérifie le code
flutter build windows         # fabrique la version finale
```

La version finale est créée dans `build/windows/x64/runner/Release/`.

### Dépendances principales

| Besoin | Paquet |
|---|---|
| Interface | `material_ui` |
| État de l'appli | `provider` |
| Base de données | `sqflite`, `sqflite_common_ffi` |
| Texte mis en forme | `flutter_quill` |
| Images | `image`, `image_picker` |
| Couleurs | `flutter_colorpicker` |
| Fichiers et partage | `path_provider`, `file_picker`, `archive`, `share_plus` |
| Empreinte des images | `crypto` |
| Réglages mémorisés | `shared_preferences` |
| Liens web | `url_launcher` |

---

## 8. Organisation du code

```
Modèle   →   Service   →   Provider   →   Écran
(forme)      (base SQL)    (mémoire)      (affichage)
```

- **Modèle** : la forme d'un objet et sa conversion vers et depuis la base.
- **Service** : lit et écrit dans la base et les fichiers.
- **Provider** : garde les données en mémoire et prévient les écrans quand elles changent.
- **Écran** : affiche les données et réagit aux gestes.

Les dictionnaires, les calendriers, les frises, les étiquettes et les pins n'ont pas de provider : leurs écrans appellent directement les services.

```
lib/
├── main.dart        Démarrage : vérification de la base, réglages, icônes, providers
├── models/          Objets de l'appli
├── services/        Base de données, fichiers, export et import, sauvegarde, ménage
├── providers/       État partagé entre les écrans
├── screens/         Un fichier par écran
│   └── widgets/     Fenêtres, menus, zones, barres d'outils
├── utils/           Calculs de dates, tri, liens, images, thème, catalogues
└── graphism/        Images de l'appli
assets/fonts/        Polices
```

### Fichiers à connaître

| Fichier | Rôle |
|---|---|
| [database_helper.dart](lib/services/database_helper.dart) | Schéma de la base et migrations |
| [page_canvas.dart](lib/screens/widgets/page_canvas.dart) | Page zoomable, commune aux fiches et à leurs templates |
| [quill_toolbar_editor.dart](lib/screens/widgets/quill_toolbar_editor.dart) | Barres d'outils de texte |
| [framed_page.dart](lib/screens/widgets/framed_page.dart) | Cadre commun à l'accueil et aux dossiers |
| [object_actions.dart](lib/screens/widgets/object_actions.dart) | Actions du clic droit |
| [calendar_math.dart](lib/utils/calendar_math.dart) | Calculs de dates |
| [internal_links.dart](lib/utils/internal_links.dart) | Ouverture des liens |
| [icon_catalog.dart](lib/utils/icon_catalog.dart) | Détection des designs d'icônes d'après le nom des images |
| [graphism.md](lib/graphism/graphism.md) | Règles graphiques : noms, tailles et rôles des images |

---

## 9. Données et fichiers

### Emplacement

Sous Windows, tout est dans `%APPDATA%\com.example\mythopolis\` :

```
database.db          Base de données
backups/             Copies de la base : une par jour d'utilisation, sur 10 jours
database_abimee_….db, database_avant_restauration_….db   Anciennes bases mises de côté
backgrounds/         Fonds de page
photos/              Photos des fiches et des rubriques
banners/             Bannières des notes
note_images/         Images insérées dans les notes
maps/                Images des cartes
user_graphism/       Designs, jauges et formes créés dans l'appli
shared_preferences.json   Réglages mémorisés (tri, thème)
```

### Base de données

- Le schéma est en **version 60**. Pour le modifier : augmenter `_schemaVersion` et ajouter l'étape correspondante dans `_migrate`.
- Les identifiants indiquent le type d'objet : `folder_00001`, `note_00012`, `word_00003`… Ceux du tutoriel contiennent `_tuto_` : `note_tuto_000001`.
- Les textes mis en forme sont enregistrés en **Delta JSON**, le format de Quill. Un lien interne y est écrit `https://note_00012`.
- Les positions des zones et des pins sont des **fractions** (0 à 1) de la page ou de l'image : elles restent justes à toutes les tailles d'affichage.

| Domaine | Tables |
|---|---|
| Rangement | `folders`, `tags`, `objectTags` |
| Notes | `notes` |
| Fiches | `templates`, `sheets`, `pages`, `textZones`, `photoZones`, `ratingZones`, `ratings`, `choiceZones`, `zoneChoices` |
| Rubriques | `rubricTemplates`, `rubricTabs`, `rubricCategories`, `rubricGrids`, `rubricFields`, `rubricChoices`, `rubrics`, `rubricRows`, `rubricValues` |
| Cartes | `maps`, `pins` |
| Dictionnaires | `dictionaries`, `dictionaryWords` |
| Calendriers | `calendars`, `calendarWeekdays`, `calendarMonths`, `calendarEras`, `calendarSeasons`, `calendarWeekNames`, `calendarLinks`, `calendarShown`, `calendarEvents`, `calendarEventItems` |
| Scènes et frises | `scenes`, `timelines`, `sceneTimelines`, `scenePositions`, `sceneParticipants`, `sceneParticipantLinks`, `sceneFields` |

### Images

Les images choisies sont copiées dans le dossier de l'appli : le fichier d'origine peut ensuite être déplacé ou supprimé. Pour les images partagées (fonds, photos, bannières, images de notes, cartes), le nom du fichier est l'empreinte de son contenu ; une même image n'est donc enregistrée qu'une fois.

### Protection des données

- **Au démarrage**, l'appli vérifie la base, en fait une copie, puis supprime les images devenues inutiles et les liens morts.
- **Copies** : une par jour d'utilisation (celle du dernier lancement de ce jour), pour les 10 derniers jours.
- **Si la base est abîmée**, un écran de secours propose de repartir de la dernière copie ou d'une base vide. La base abîmée est renommée, jamais supprimée.
- **Paramètres → Restaurer une copie** revient à une copie au choix. La base actuelle est d'abord mise de côté ; elle apparaît ensuite dans la liste (« Avant une restauration »), pour pouvoir y revenir.
- **Tant qu'une base est de côté** (`database_abimee_…` ou `database_avant_restauration_…`), l'appli n'efface plus aucune image, car cette base peut en avoir besoin. Pour que le ménage des images reprenne, supprimer ces fichiers à la main, appli fermée.
- Les copies contiennent seulement la base, **pas les images**, et sont sur le même ordinateur. Pour une sauvegarde complète, il faut copier tout le dossier de l'appli.

---

## 10. Limites actuelles

- **Windows uniquement** : les dossiers Android, iOS, macOS, Linux et web sont présents, mais l'appli n'y est pas adaptée.
- **Thème sombre uniquement** : le thème clair est désactivé (`SettingsProvider.themeLocked`).
- **Compte** : la section des paramètres est affichée, mais inactive.
- **Synchronisation** : aucune ; le passage d'un ordinateur à l'autre se fait par fichiers `.mytho`.
- **Tests** : pas de tests automatiques.
