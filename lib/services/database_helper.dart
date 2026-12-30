import 'package:mythopolis/models/rating_zone.dart';
import 'package:mythopolis/models/sheet_template.dart';
import 'package:mythopolis/models/tag.dart';
import 'package:mythopolis/services/app_storage.dart';
import 'package:sqflite/sqflite.dart';


//////////////////////////////////////////////////////
//                    SINGLETON                     //
//////////////////////////////////////////////////////

/// Point d'accès unique à la base de données SQLite.
/// Le pattern Singleton garantit qu'une seule instance
/// de la base est ouverte pendant toute la durée de vie de l'app.
class DatabaseHelper {

  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  Database? _database;

  /// Retourne la base de données, en l'initialisant si nécessaire.
  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  /// Ferme la base (si elle est ouverte). Le prochain accès à [database]
  /// la rouvrira. Sert à remplacer le fichier par une copie de secours
  /// (voir DatabaseBackup).
  Future<void> close() async {
    final Database? db = _database;
    _database = null;
    if (db != null) await db.close();
  }


  //////////////////////////////////////////////////////
  //                 INITIALISATION                   //
  //////////////////////////////////////////////////////

  /// Version actuelle du schéma. À augmenter de 1 à chaque changement
  /// de structure, en ajoutant l'étape correspondante dans _migrate.
  static const int _schemaVersion = 62;

  Future<Database> _initDatabase() async {
    // La base est dans le dossier de l'appli (voir AppStorage)
    final String path = await AppStorage.databasePath();

    return await openDatabase(
      path,
      version: _schemaVersion,
      // Base neuve : schéma de la version 1, puis toutes les migrations.
      // Ainsi une base neuve et une base mise à jour sont identiques.
      onCreate: (db, version) async {
        await _createSchema(db, 1);
        await _migrate(db, 1, version);
      },
      // Base existante plus ancienne : seulement les migrations manquantes
      onUpgrade: _migrate,
      onOpen: (db) async {
        // Active les clés étrangères à chaque ouverture (désactivées par défaut sur SQLite)
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }


  //////////////////////////////////////////////////////
  //                   MIGRATIONS                     //
  //////////////////////////////////////////////////////

  /// Fait passer la base de [from] à [to], une version après l'autre.
  /// ALTER TABLE ajoute des colonnes sans perdre les données existantes.
  Future<void> _migrate(Database db, int from, int to) async {
    // ── v1 → v2 : jauges ──────────────────────────────
    if (from < 2) {
      // ratings : une ligne = une couleur d'un type de jauge
      //   name      = nom du type (ex. "rond")
      //   color     = couleur (ex. "jaune"), null pour une jauge perso
      //   isBuiltIn = 1 si images dans les assets, 0 si fichiers copiés
      await db.execute('ALTER TABLE ratings ADD COLUMN color TEXT');
      await db.execute(
          'ALTER TABLE ratings ADD COLUMN isBuiltIn INTEGER NOT NULL DEFAULT 0');

      // ratingZones : cadre et disposition des icônes
      //   height       = hauteur du cadre (fraction de la page)
      //   layout       = "line", "rows" ou "circle"
      //   rowCount     = nombre de lignes (disposition "rows")
      //   showEmpty    = 1 si les icônes vides sont visibles en lecture
      await db.execute(
          'ALTER TABLE ratingZones ADD COLUMN height REAL NOT NULL DEFAULT 0.05');
      await db.execute(
          "ALTER TABLE ratingZones ADD COLUMN layout TEXT NOT NULL DEFAULT 'line'");
      await db.execute(
          'ALTER TABLE ratingZones ADD COLUMN rowCount INTEGER NOT NULL DEFAULT 2');
      await db.execute(
          'ALTER TABLE ratingZones ADD COLUMN showEmpty INTEGER NOT NULL DEFAULT 1');
    }

    // ── v2 → v3 : fiches ──────────────────────────────
    if (from < 3) {
      // sheets ne contenait que l'id. Une fiche :
      //   name          = nom affiché
      //   parentFolder  = dossier qui la contient (supprimée avec lui)
      //   templateId    = template d'origine, pour y piocher de nouvelles
      //                   pages ; mis à NULL si la template est supprimée
      //   canvasWidth / canvasHeight = taille des pages, copiée de la
      //                   template : la fiche reste affichable sans elle
      //   iconPath      = icône (fournie plus tard)
      // (SQLite autorise REFERENCES dans ADD COLUMN si la valeur par
      // défaut est NULL.)
      await db.execute("ALTER TABLE sheets ADD COLUMN name TEXT NOT NULL DEFAULT ''");
      await db.execute(
          'ALTER TABLE sheets ADD COLUMN parentFolder TEXT '
          'REFERENCES folders(id) ON DELETE CASCADE');
      await db.execute(
          'ALTER TABLE sheets ADD COLUMN templateId TEXT '
          'REFERENCES templates(id) ON DELETE SET NULL');
      await db.execute(
          'ALTER TABLE sheets ADD COLUMN canvasWidth INTEGER NOT NULL DEFAULT 1240');
      await db.execute(
          'ALTER TABLE sheets ADD COLUMN canvasHeight INTEGER NOT NULL DEFAULT 1754');
      await db.execute('ALTER TABLE sheets ADD COLUMN iconPath TEXT');
    }

    // ── v3 → v4 : placeholder des zones de texte ─────
    if (from < 4) {
      // placeholder = le texte de remplissage de la template, AVEC son
      // design (Delta JSON). Copié avec la page dans la fiche : quand une
      // zone est vidée, on le remet ; le texte tapé prend son design.
      await db.execute('ALTER TABLE textZones ADD COLUMN placeholder TEXT');
      // Zones existantes : dans une template, le contenu d'une zone de
      // texte EST son placeholder. (Pour une zone de fiche déjà remplie,
      // ce sera son texte actuel : il servira de modèle de design.)
      await db.execute('UPDATE textZones SET placeholder = content WHERE isLocked = 0');
    }

    // ── v4 → v5 : icônes visibles d'une jauge ────────
    if (from < 5) {
      // visibleCount = nombre d'icônes affichées dans la fiche (pleines et
      // vides comprises), parmi les maxValue de la template.
      // NULL = toutes visibles (cas de la template).
      await db.execute('ALTER TABLE ratingZones ADD COLUMN visibleCount INTEGER');
    }

    // ── v5 → v6 : image d'origine de la bannière ─────
    if (from < 6) {
      // bannerOriginalPath = image choisie AVANT recadrage, gardée pour
      // pouvoir recadrer la bannière plus tard. bannerPath reste la
      // version recadrée (8:1) affichée.
      await db.execute('ALTER TABLE notes ADD COLUMN bannerOriginalPath TEXT');
    }

    // ── v6 → v7 : cartes et pins ──────────────────────
    if (from < 7) {
      // maps : une carte = une image dans un dossier
      //   imagePath               = image (stockage partagé, FileStore)
      //   imageWidth / imageHeight = taille de l'image en pixels
      await db.execute('''
        CREATE TABLE maps(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          parentFolder TEXT NOT NULL,
          imagePath TEXT NOT NULL,
          imageWidth INTEGER NOT NULL,
          imageHeight INTEGER NOT NULL,
          iconPath TEXT,
          FOREIGN KEY (parentFolder) REFERENCES folders(id) ON DELETE CASCADE
        )
      ''');

      // pins : les repères posés sur une carte (supprimés avec elle)
      //   x, y      = position en fraction de l'image (0..1)
      //   content   = texte facultatif (Delta JSON)
      //   shapePath = image de la forme (null = punaise provisoire)
      //   size      = "normal" ou "large"
      //   color     = prévue pour plus tard
      await db.execute('''
        CREATE TABLE pins(
          id TEXT PRIMARY KEY,
          parentMap TEXT NOT NULL,
          x REAL NOT NULL,
          y REAL NOT NULL,
          name TEXT NOT NULL,
          content TEXT,
          shapePath TEXT,
          size TEXT NOT NULL DEFAULT 'normal',
          color TEXT,
          FOREIGN KEY (parentMap) REFERENCES maps(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v7 → v8 : date de dernière modification ──────
    if (from < 8) {
      // lastModified = millisecondes depuis le 1er janvier 1970, pour le
      // tri « Dernière modification ». Mise à jour à la création et à
      // chaque ouverture (notes, fiches, cartes), au renommage / au
      // déplacement (dossiers). Les lignes existantes prennent la date
      // de la migration.
      final int now = DateTime.now().millisecondsSinceEpoch;
      for (final String table in ['folders', 'notes', 'sheets', 'maps']) {
        await db.execute(
            'ALTER TABLE $table ADD COLUMN lastModified INTEGER NOT NULL DEFAULT 0');
        await db.rawUpdate('UPDATE $table SET lastModified = ?', [now]);
      }
    }

    // ── v8 → v9 : jauges à colorier ───────────────────
    if (from < 9) {
      // ratings.outlinePath = image du contour d'une jauge à colorier
      // (NULL pour les autres jauges)
      await db.execute('ALTER TABLE ratings ADD COLUMN outlinePath TEXT');

      // ratingZones : couleurs choisies (ARGB en entier), pour les jauges
      // à colorier. Valeurs par défaut : voir RatingZone.
      //   fillColor    = fond de l'icône pleine
      //   outlineColor = contour de l'icône pleine
      //   emptyColor   = icône vide
      await db.execute('ALTER TABLE ratingZones ADD COLUMN fillColor INTEGER '
          'NOT NULL DEFAULT ${RatingZone.defaultFillColor}');
      await db.execute('ALTER TABLE ratingZones ADD COLUMN outlineColor INTEGER '
          'NOT NULL DEFAULT ${RatingZone.defaultOutlineColor}');
      await db.execute('ALTER TABLE ratingZones ADD COLUMN emptyColor INTEGER '
          'NOT NULL DEFAULT ${RatingZone.defaultEmptyColor}');
    }

    // ── v9 → v10 : suppression des anciennes jauges prédéfinies ──
    if (from < 10) {
      // Leurs images n'existent plus : l'ancienne "rond jaune" (une image
      // par couleur) et les noms anglais, renommés en français
      // (cercle, losange, coeur, etoile_ronde, etoile).
      const List<String> oldIds = [
        'builtin_rond_jaune',
        'builtin_circle',
        'builtin_diamond',
        'builtin_heart',
        'builtin_round_star',
        'builtin_star',
      ];
      for (final String id in oldIds) {
        // Les jauges posées avec elles d'abord : pendant une migration, les
        // clés étrangères (suppression en cascade) ne sont pas encore
        // activées (voir onOpen)
        await db.delete('ratingZones', where: 'ratingId = ?', whereArgs: [id]);
        await db.delete('ratings', where: 'id = ?', whereArgs: [id]);
      }
    }

    // ── v10 → v11 : icônes coloriées ──────────────────
    if (from < 11) {
      // Couleurs en ARGB (entier). (Valeurs écrites en dur : celles de
      // l'époque. Ces colonnes ne servent plus depuis la v14.)
      // folders   : design = n° de l'image folder_N.png, color = sa couleur
      await db.execute('ALTER TABLE folders ADD COLUMN design INTEGER '
          'NOT NULL DEFAULT 1');
      await db.execute('ALTER TABLE folders ADD COLUMN color INTEGER '
          'NOT NULL DEFAULT ${0xFFF68318}');
      // sheets    : design = n° de l'avant sheet_N.png ; couleur de
      //             l'avant et de l'arrière
      await db.execute('ALTER TABLE sheets ADD COLUMN design INTEGER '
          'NOT NULL DEFAULT 1');
      // (Valeurs écrites en dur : les couleurs de l'époque, inversées
      // ensuite par la v12. Les nouvelles fiches reçoivent de toute façon
      // les couleurs par défaut de Sheet.)
      await db.execute('ALTER TABLE sheets ADD COLUMN frontColor INTEGER '
          'NOT NULL DEFAULT ${0xFFF68318}');
      await db.execute('ALTER TABLE sheets ADD COLUMN backColor INTEGER '
          'NOT NULL DEFAULT ${0xFF321951}');
      // templates : couleur du canva (le chevalet ne change pas)
      await db.execute('ALTER TABLE templates ADD COLUMN canvasColor INTEGER '
          'NOT NULL DEFAULT ${SheetTemplate.defaultCanvasColor}');
    }

    // ── v11 → v12 : couleurs des fiches inversées ─────
    if (from < 12) {
      // L'avant prend la couleur de l'arrière et inversement. (Dans un
      // UPDATE, SQLite lit toujours les ANCIENNES valeurs à droite du « = » :
      // l'échange se fait donc correctement en une seule requête.)
      await db.execute(
          'UPDATE sheets SET frontColor = backColor, backColor = frontColor');
    }

    // ── v12 → v13 : icônes coloriées des cartes ───────
    if (from < 13) {
      // maps : une couleur par calque de l'icône (ARGB en entier)
      //   ribbonColor = ruban (dessus), lineColor = trait (milieu),
      //   backColor   = fond (dessous)
      // (Valeurs écrites en dur : celles de l'époque. Ces colonnes ne
      // servent plus depuis la v14.)
      await db.execute('ALTER TABLE maps ADD COLUMN ribbonColor INTEGER '
          'NOT NULL DEFAULT ${0xFFF68318}');
      await db.execute('ALTER TABLE maps ADD COLUMN lineColor INTEGER '
          'NOT NULL DEFAULT ${0xFF000000}');
      await db.execute('ALTER TABLE maps ADD COLUMN backColor INTEGER '
          'NOT NULL DEFAULT ${0xFFF6EEDC}');
    }

    // ── v13 → v14 : icônes en couches ─────────────────
    if (from < 14) {
      // Nouvelle façon de décrire une icône (voir IconStyle) :
      //   iconDesign = nom du design (ex. "default", "sun")
      //   iconColors = couleur de chaque couche, du fond vers l'avant,
      //                séparées par des virgules
      // NULL = valeurs par défaut du modèle. Les anciennes colonnes
      // (design, color, frontColor, backColor, ribbonColor, lineColor)
      // restent en base mais ne sont plus lues : les objets existants
      // reprennent l'apparence par défaut.
      for (final String table in ['folders', 'sheets', 'maps']) {
        await db.execute('ALTER TABLE $table ADD COLUMN iconDesign TEXT');
        await db.execute('ALTER TABLE $table ADD COLUMN iconColors TEXT');
      }
    }

    // ── v14 → v15 : icônes en couches des pins ────────
    if (from < 15) {
      // Les pins ont maintenant le même système d'icônes que les
      // dossiers (images pin_<design>_<n>.png). NULL = valeurs par défaut
      // (voir MapPin). Les anciennes colonnes shapePath et color restent
      // en base mais ne sont plus lues.
      await db.execute('ALTER TABLE pins ADD COLUMN iconDesign TEXT');
      await db.execute('ALTER TABLE pins ADD COLUMN iconColors TEXT');
    }

    // ── v15 → v16 : design par défaut des fiches ──────
    if (from < 16) {
      // Le design par défaut des fiches devient « default »
      // (sheet_default_1, _2, _3) au lieu de « sun ». Toutes les fiches
      // existantes reprennent l'apparence par défaut : NULL = valeurs par
      // défaut du modèle (voir Sheet).
      await db.execute('UPDATE sheets SET iconDesign = NULL, iconColors = NULL');
    }

    // ── v16 → v17 : icônes en couches des notes ───────
    if (from < 17) {
      // Les notes ont maintenant le même système d'icônes que les fiches
      // (images note_<design>_<n>.png). NULL = valeurs par défaut (voir
      // Note) : toutes les notes existantes prennent le design « default ».
      await db.execute('ALTER TABLE notes ADD COLUMN iconDesign TEXT');
      await db.execute('ALTER TABLE notes ADD COLUMN iconColors TEXT');
    }

    // ── v17 → v18 : index (rapidité) ──────────────────
    if (from < 18) {
      // Un INDEX est comme l'index d'un livre : pour trouver « les notes du
      // dossier X », SQLite va directement aux bonnes lignes au lieu de
      // relire toute la table. Invisible tant qu'il y a peu d'objets, mais
      // évite que l'ouverture d'un dossier ou d'une fiche ralentisse quand
      // il y en aura des milliers. Les données ne changent pas.
      // Une colonne « parent » par table (et les deux liens vers une
      // jauge et une template, utilisés quand on en supprime une).
      const List<(String table, String column)> indexed = [
        ('folders', 'parentFolder'),
        ('notes', 'parentFolder'),
        ('sheets', 'parentFolder'),
        ('sheets', 'templateId'),
        ('maps', 'parentFolder'),
        ('pins', 'parentMap'),
        ('pages', 'parentSheet'),
        ('pages', 'parentTemplate'),
        ('textZones', 'parentPage'),
        ('photoZones', 'parentPage'),
        ('ratingZones', 'parentPage'),
        ('ratingZones', 'ratingId'),
      ];
      for (final (table, column) in indexed) {
        await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_${table}_$column ON $table($column)');
      }
    }

    // ── v18 → v19 : rubriques ─────────────────────────
    if (from < 19) {
      // rubricTemplates : une template de rubrique (un formulaire, pas de
      // canevas). Rangée à part, comme les templates de fiche.
      await db.execute('''
        CREATE TABLE rubricTemplates(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL
        )
      ''');

      // rubricCategories : les catégories d'une template de rubrique
      //   zOrder = position (la plus petite en haut)
      await db.execute('''
        CREATE TABLE rubricCategories(
          id TEXT PRIMARY KEY,
          parentTemplate TEXT NOT NULL,
          name TEXT NOT NULL,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentTemplate) REFERENCES rubricTemplates(id) ON DELETE CASCADE
        )
      ''');

      // rubricFields : les champs d'une catégorie
      //   label  = texte à gauche de la case (ex. « Âge »)
      //   type   = "text" ou "number" (voir RubricFieldType ; avant v22 :
      //            "shortText", "longText" ou "number")
      //   unit   = unité d'un nombre (ex. « ans »), NULL = aucune
      //   zOrder = position dans la catégorie (la plus petite en haut)
      await db.execute('''
        CREATE TABLE rubricFields(
          id TEXT PRIMARY KEY,
          parentCategory TEXT NOT NULL,
          label TEXT NOT NULL,
          type TEXT NOT NULL,
          unit TEXT,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentCategory) REFERENCES rubricCategories(id) ON DELETE CASCADE
        )
      ''');

      // rubrics : une rubrique remplie, dans un dossier
      //   templateId = template utilisée. ON DELETE RESTRICT : SQLite
      //                REFUSE de supprimer une template encore utilisée
      //                (l'appli prévient avant, mais la base le garantit).
      //   iconDesign / iconColors = icône, comme pour les fiches
      await db.execute('''
        CREATE TABLE rubrics(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          parentFolder TEXT NOT NULL,
          templateId TEXT NOT NULL,
          lastModified INTEGER NOT NULL DEFAULT 0,
          iconDesign TEXT,
          iconColors TEXT,
          FOREIGN KEY (parentFolder) REFERENCES folders(id) ON DELETE CASCADE,
          FOREIGN KEY (templateId) REFERENCES rubricTemplates(id) ON DELETE RESTRICT
        )
      ''');

      // rubricValues : ce qui est écrit dans un champ d'une rubrique.
      // Une ligne = (rubrique, champ) → texte. Pas de ligne = champ vide.
      // Supprimée avec la rubrique OU avec le champ (champ retiré de la
      // template : ses valeurs disparaissent de toutes les rubriques).
      await db.execute('''
        CREATE TABLE rubricValues(
          rubricId TEXT NOT NULL,
          fieldId TEXT NOT NULL,
          value TEXT NOT NULL,
          PRIMARY KEY (rubricId, fieldId),
          FOREIGN KEY (rubricId) REFERENCES rubrics(id) ON DELETE CASCADE,
          FOREIGN KEY (fieldId) REFERENCES rubricFields(id) ON DELETE CASCADE
        )
      ''');

      // Index (voir v18) : pour retrouver vite les enfants d'un parent
      const List<(String table, String column)> indexed = [
        ('rubricCategories', 'parentTemplate'),
        ('rubricFields', 'parentCategory'),
        ('rubrics', 'parentFolder'),
        ('rubrics', 'templateId'),
        ('rubricValues', 'fieldId'), // (rubricId : déjà couvert par la clé)
      ];
      for (final (table, column) in indexed) {
        await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_${table}_$column ON $table($column)');
      }
    }

    // ── v19 → v20 : étiquettes ────────────────────────
    if (from < 20) {
      // tags : la liste des étiquettes, commune à toute l'appli
      //   (ex. « PNJ », « Ville », « Secret MJ »)
      await db.execute('''
        CREATE TABLE tags(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL
        )
      ''');

      // objectTags : quelle étiquette est posée sur quel objet.
      // Une ligne = (objet, étiquette). objectId peut être un dossier, une
      // note, une fiche ou une carte : pas de clé étrangère possible vers
      // 4 tables, c'est LinkCleaner qui retire les lignes des objets
      // supprimés. Une étiquette supprimée disparaît de tous les objets
      // (ON DELETE CASCADE).
      await db.execute('''
        CREATE TABLE objectTags(
          objectId TEXT NOT NULL,
          tagId TEXT NOT NULL,
          PRIMARY KEY (objectId, tagId),
          FOREIGN KEY (tagId) REFERENCES tags(id) ON DELETE CASCADE
        )
      ''');
      // Index (voir v18) : retrouver vite les objets d'une étiquette
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_objectTags_tagId ON objectTags(tagId)');
    }

    // ── v20 → v21 : couleur des étiquettes ────────────
    if (from < 21) {
      // color = couleur de la pastille (ARGB en entier), ou le nombre
      // d'une texture (doré, marbres : voir IconTextures). Les étiquettes
      // existantes deviennent dorées.
      await db.execute('ALTER TABLE tags ADD COLUMN color INTEGER '
          'NOT NULL DEFAULT ${Tag.defaultColor}');
    }

    // ── v21 → v22 : un seul type de texte dans les rubriques ──
    if (from < 22) {
      // « Texte court » et « Texte long » deviennent « Texte » ; les
      // valeurs déjà écrites ne changent pas
      await db.execute("UPDATE rubricFields SET type = 'text' "
          "WHERE type IN ('shortText', 'longText')");
    }

    // ── v22 → v23 : lignes en grille dans les rubriques ──
    if (from < 23) {
      // rubricGrids : une ligne en grille d'une catégorie (2 à 5 cases,
      // un champ par case). Elle se range parmi les champs simples de sa
      // catégorie (même zOrder).
      //   columns = nombre de cases
      //   widths  = largeur de chaque case, en part de la ligne (JSON,
      //             ex. "[0.5,0.25,0.25]") ; NULL = cases égales
      await db.execute('''
        CREATE TABLE rubricGrids(
          id TEXT PRIMARY KEY,
          parentCategory TEXT NOT NULL,
          columns INTEGER NOT NULL,
          widths TEXT,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentCategory) REFERENCES rubricCategories(id) ON DELETE CASCADE
        )
      ''');
      // Un champ peut être dans une case d'une grille :
      //   gridId = la grille (NULL = ligne simple). Grille supprimée →
      //            ses champs aussi (ON DELETE CASCADE ; pour « défaire »
      //            une grille, l'appli sort d'abord ses champs).
      //   cell   = numéro de la case (0 = la plus à gauche)
      // Un champ en grille garde son parentCategory (= celle de sa grille).
      await db.execute('ALTER TABLE rubricFields ADD COLUMN gridId TEXT '
          'REFERENCES rubricGrids(id) ON DELETE CASCADE');
      await db.execute('ALTER TABLE rubricFields ADD COLUMN cell INTEGER');
      // Index (voir v18)
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricGrids_parentCategory '
          'ON rubricGrids(parentCategory)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricFields_gridId '
          'ON rubricFields(gridId)');
    }

    // ── v23 → v24 : largeur des cartes de rubrique ──
    if (from < 24) {
      // width = largeur de la carte de la catégorie dans la rubrique :
      // "third", "half", "twoThirds" ou "full" (voir RubricCardWidth).
      // Les catégories existantes prennent toute la largeur.
      await db.execute("ALTER TABLE rubricCategories ADD COLUMN width TEXT "
          "NOT NULL DEFAULT 'full'");
    }

    // ── v24 → v25 : tuiles dans les rubriques ──
    if (from < 25) {
      // presentation = présentation par défaut des champs de la catégorie :
      // "list" ou "tiles" (voir RubricPresentation)
      await db.execute("ALTER TABLE rubricCategories ADD COLUMN presentation TEXT "
          "NOT NULL DEFAULT 'list'");
      // style = "auto" (selon la catégorie), "line" ou "tile"
      // (voir RubricFieldStyle)
      await db.execute("ALTER TABLE rubricFields ADD COLUMN style TEXT "
          "NOT NULL DEFAULT 'auto'");
      // parentField = pour la « petite valeur » d'une tuile : le champ
      // auquel elle est accrochée (NULL = champ normal). Elle disparaît
      // avec lui (ON DELETE CASCADE). Elle n'est pas une ligne de la
      // catégorie : elle s'affiche avec son champ.
      await db.execute('ALTER TABLE rubricFields ADD COLUMN parentField TEXT '
          'REFERENCES rubricFields(id) ON DELETE CASCADE');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricFields_parentField '
          'ON rubricFields(parentField)');
    }

    // ── v25 → v26 : onglets dans les rubriques ──
    if (from < 26) {
      // rubricTabs : les onglets d'une template de rubrique. Chaque
      // catégorie est dans un onglet.
      //   zOrder = position dans la barre (la plus petite à gauche)
      await db.execute('''
        CREATE TABLE rubricTabs(
          id TEXT PRIMARY KEY,
          parentTemplate TEXT NOT NULL,
          name TEXT NOT NULL,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentTemplate) REFERENCES rubricTemplates(id) ON DELETE CASCADE
        )
      ''');
      // tabId = l'onglet de la catégorie. Onglet supprimé → ses catégories
      // aussi (ON DELETE CASCADE), avec leurs champs et leurs valeurs.
      // (SQLite oblige ici une valeur par défaut NULL ; l'appli en met
      // toujours une.) Le zOrder d'une catégorie = sa place dans l'onglet.
      await db.execute('ALTER TABLE rubricCategories ADD COLUMN tabId TEXT '
          'REFERENCES rubricTabs(id) ON DELETE CASCADE');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricTabs_parentTemplate '
          'ON rubricTabs(parentTemplate)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricCategories_tabId '
          'ON rubricCategories(tabId)');

      // Chaque template existante reçoit un onglet « Général » qui prend
      // toutes ses catégories (ids : rubricTab_00001, rubricTab_00002…)
      final templates = await db.query('rubricTemplates', columns: ['id'], orderBy: 'id ASC');
      for (int i = 0; i < templates.length; i++) {
        final String tabId = 'rubricTab_${(i + 1).toString().padLeft(5, '0')}';
        final Object? templateId = templates[i]['id'];
        await db.insert('rubricTabs',
            {'id': tabId, 'parentTemplate': templateId, 'name': 'Général', 'zOrder': 0.0});
        await db.update('rubricCategories', {'tabId': tabId},
            where: 'parentTemplate = ?', whereArgs: [templateId]);
      }
    }

    // ── v26 → v27 : champ Photo dans les rubriques ──
    if (from < 27) {
      // Pour un champ de type "photo" seulement (NULL sinon) :
      //   shapePath  = forme de la photo (comme photoZones.shapePath) ;
      //                NULL = forme par défaut (carré arrondi)
      //   photoWidth = largeur en px ; NULL = largeur par défaut (150)
      // La valeur d'un champ photo dans rubricValues = chemin du fichier
      // de la photo (stockage partagé, voir FileStore).
      await db.execute('ALTER TABLE rubricFields ADD COLUMN shapePath TEXT');
      await db.execute('ALTER TABLE rubricFields ADD COLUMN photoWidth INTEGER');
    }

    // ── v27 → v28 : champ Menu déroulant dans les rubriques ──
    if (from < 28) {
      // rubricChoices : les choix d'un champ de type "choice"
      //   label     = texte (NULL = image seule)
      //   imagePath = image recadrée en carré (NULL = texte seul) ; au
      //               moins l'un des deux est rempli
      //   zOrder    = position dans la liste (la plus petite en haut)
      // La valeur d'un menu déroulant dans rubricValues = l'id du choix.
      await db.execute('''
        CREATE TABLE rubricChoices(
          id TEXT PRIMARY KEY,
          parentField TEXT NOT NULL,
          label TEXT,
          imagePath TEXT,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentField) REFERENCES rubricFields(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricChoices_parentField '
          'ON rubricChoices(parentField)');
    }

    // ── v28 → v29 : champ Jauge dans les rubriques ──
    if (from < 29) {
      // gaugeMax = pour un champ de type "gauge" : y, le maximum (entier) ;
      // NULL = 10. La valeur dans rubricValues = x (entier) ; pas de
      // valeur = x vaut y.
      await db.execute('ALTER TABLE rubricFields ADD COLUMN gaugeMax INTEGER');
    }

    // ── v29 → v30 : les grilles deviennent des tableaux ──
    if (from < 30) {
      // rubricRows : les lignes d'un tableau (rubricGrids) dans UNE
      // rubrique (chaque rubrique a ses propres lignes).
      //   zOrder = position dans le tableau (la plus petite en haut)
      // Supprimée avec sa rubrique ou avec son tableau.
      await db.execute('''
        CREATE TABLE rubricRows(
          id TEXT PRIMARY KEY,
          rubricId TEXT NOT NULL,
          gridId TEXT NOT NULL,
          zOrder REAL NOT NULL,
          FOREIGN KEY (rubricId) REFERENCES rubrics(id) ON DELETE CASCADE,
          FOREIGN KEY (gridId) REFERENCES rubricGrids(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricRows_rubricId ON rubricRows(rubricId)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricRows_gridId ON rubricRows(gridId)');

      // rubricValues reçoit rowId : la ligne de tableau de la valeur
      // ('' = champ seul, pas dans un tableau). La clé devient (rubrique,
      // champ, ligne). SQLite ne sait pas changer une clé : on refait la
      // table, en recopiant les valeurs.
      await db.execute('''
        CREATE TABLE rubricValues_new(
          rubricId TEXT NOT NULL,
          fieldId TEXT NOT NULL,
          rowId TEXT NOT NULL DEFAULT '',
          value TEXT NOT NULL,
          PRIMARY KEY (rubricId, fieldId, rowId),
          FOREIGN KEY (rubricId) REFERENCES rubrics(id) ON DELETE CASCADE,
          FOREIGN KEY (fieldId) REFERENCES rubricFields(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('INSERT INTO rubricValues_new (rubricId, fieldId, value) '
          'SELECT rubricId, fieldId, value FROM rubricValues');
      await db.execute('DROP TABLE rubricValues');
      await db.execute('ALTER TABLE rubricValues_new RENAME TO rubricValues');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricValues_fieldId ON rubricValues(fieldId)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_rubricValues_rowId ON rubricValues(rowId)');

      // Chaque rubrique reçoit UNE ligne dans chaque tableau de sa
      // template, qui prend les valeurs déjà écrites dans ses cases (et
      // dans leurs petites valeurs). Ids : rubricRow_00001, …
      final pairs = await db.rawQuery('''
        SELECT r.id AS rubricId, g.id AS gridId FROM rubrics r
        JOIN rubricCategories c ON c.parentTemplate = r.templateId
        JOIN rubricGrids g ON g.parentCategory = c.id
        ORDER BY r.id, g.id
      ''');
      for (int i = 0; i < pairs.length; i++) {
        final String rowId = 'rubricRow_${(i + 1).toString().padLeft(5, '0')}';
        final Object? rubricId = pairs[i]['rubricId'];
        final Object? gridId = pairs[i]['gridId'];
        await db.insert('rubricRows', {'id': rowId, 'rubricId': rubricId, 'gridId': gridId, 'zOrder': 0.0});
        await db.rawUpdate('''
          UPDATE rubricValues SET rowId = ?
          WHERE rubricId = ? AND fieldId IN (
            SELECT id FROM rubricFields WHERE gridId = ?
            UNION SELECT id FROM rubricFields
              WHERE parentField IN (SELECT id FROM rubricFields WHERE gridId = ?)
          )
        ''', [rowId, rubricId, gridId, gridId]);
      }

      // Une carte 1/3 n'a plus droit qu'à 4 colonnes (les grilles en
      // avaient jusqu'à 5) : la 5e colonne et son champ sont supprimés
      await db.rawDelete('''
        DELETE FROM rubricFields WHERE cell >= 4 AND gridId IN (
          SELECT g.id FROM rubricGrids g
          JOIN rubricCategories c ON c.id = g.parentCategory
          WHERE c.width = 'third'
        )
      ''');
      await db.rawUpdate('''
        UPDATE rubricGrids SET columns = 4, widths = NULL WHERE columns > 4 AND parentCategory IN (
          SELECT id FROM rubricCategories WHERE width = 'third'
        )
      ''');
    }

    // ── v30 → v31 : plus de présentation par catégorie ──
    if (from < 31) {
      // Chaque champ choisit lui-même ligne ou tuile ; le style « auto »
      // (selon la catégorie) disparaît. Les champs « auto » gardent leur
      // aspect : tuile pour un type court (nombre, menu déroulant) d'une
      // catégorie en tuiles, ligne pour tous les autres.
      // (La colonne rubricCategories.presentation reste, inutilisée.)
      await db.rawUpdate('''
        UPDATE rubricFields SET style = 'tile'
        WHERE style = 'auto' AND type IN ('number', 'choice') AND parentField IS NULL
          AND parentCategory IN (SELECT id FROM rubricCategories WHERE presentation = 'tiles')
      ''');
      await db.rawUpdate("UPDATE rubricFields SET style = 'line' WHERE style = 'auto'");
    }

    // ── v31 → v32 : dictionnaires ──
    if (from < 32) {
      // dictionaries : les dictionnaires (onglet « Dictionnaires » de
      // l'accueil, pas rangés dans des dossiers)
      //   color = couleur de la plume de l'icône ; NULL = par défaut
      await db.execute('''
        CREATE TABLE dictionaries(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          color INTEGER
        )
      ''');
      // dictionaryWords : les mots (entrées) d'un dictionnaire
      //   name          = le mot
      //   definition    = sa définition (Delta JSON de Quill), obligatoire
      //   pronunciation = prononciation (texte libre), NULL = aucune
      //   wordType      = type du mot (texte libre : nom, verbe…), NULL = aucun
      //   gender        = genre : 'm', 'f', 'mf' (les deux), 'n' (neutre),
      //                   NULL = aucun (voir WordGender)
      // Supprimés avec leur dictionnaire (ON DELETE CASCADE).
      await db.execute('''
        CREATE TABLE dictionaryWords(
          id TEXT PRIMARY KEY,
          parentDictionary TEXT NOT NULL,
          name TEXT NOT NULL,
          definition TEXT NOT NULL,
          pronunciation TEXT,
          wordType TEXT,
          gender TEXT,
          FOREIGN KEY (parentDictionary) REFERENCES dictionaries(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_dictionaryWords_parentDictionary '
          'ON dictionaryWords(parentDictionary)');
    }

    // ── v32 → v33 : icônes des cartes et des rubriques échangées ──
    if (from < 33) {
      // Les cartes ont maintenant une boussole (icône Flutter) d'une seule
      // couleur : leur ancien design (sceau) et leurs anciennes couleurs
      // (rouleau, ruban, sceau) ne veulent plus rien dire → valeurs par
      // défaut (NULL : couleur par défaut du thème, voir resolvedColors).
      // Les rubriques prennent le rouleau, le ruban et les sceaux : elles
      // gardent leurs valeurs (« default », couleurs par défaut).
      await db.rawUpdate('UPDATE maps SET iconDesign = NULL, iconColors = NULL');
    }

    // ── v33 → v34 : menus déroulants dans les templates de fiche ──
    if (from < 34) {
      // choiceZones : un menu déroulant posé sur une page (template ou
      // fiche). Position et taille en fractions de la page, comme les
      // autres zones.
      //   textSize  = taille du texte, en pixels de la page
      //   textColor = couleur du texte (ARGB en entier)
      await db.execute('''
        CREATE TABLE choiceZones(
          id TEXT PRIMARY KEY,
          parentPage TEXT NOT NULL,
          width REAL NOT NULL,
          height REAL NOT NULL,
          topLeftCornerX REAL NOT NULL,
          topLeftCornerY REAL NOT NULL,
          textSize REAL NOT NULL,
          textColor INTEGER NOT NULL,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentPage) REFERENCES pages(id) ON DELETE CASCADE
        )
      ''');
      // zoneChoices : ses choix (copiés avec la zone dans chaque fiche)
      //   label      = texte (NULL = image seule)
      //   imagePath  = image carrée (NULL = texte seul)
      //   isSelected = 1 pour le choix fait dans la fiche, 0 sinon
      //   zOrder     = position dans la liste (la plus petite en haut)
      await db.execute('''
        CREATE TABLE zoneChoices(
          id TEXT PRIMARY KEY,
          parentZone TEXT NOT NULL,
          label TEXT,
          imagePath TEXT,
          isSelected INTEGER NOT NULL DEFAULT 0,
          zOrder REAL NOT NULL,
          FOREIGN KEY (parentZone) REFERENCES choiceZones(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_choiceZones_parentPage '
          'ON choiceZones(parentPage)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_zoneChoices_parentZone '
          'ON zoneChoices(parentZone)');
    }

    // ── v34 → v35 : calendriers ──
    if (from < 35) {
      // calendars : les calendriers (onglet « Calendriers » de l'accueil,
      // pas rangés dans des dossiers)
      //   color = couleur de l'icône ; NULL = par défaut
      await db.execute('''
        CREATE TABLE calendars(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          color INTEGER,
          hoursPerDay INTEGER NOT NULL,
          minutesPerHour INTEGER NOT NULL
        )
      ''');
      // calendarWeekdays : les jours de la semaine d'un calendrier
      // calendarMonths   : ses mois (days = nombre de jours du mois)
      //   position = place dans la semaine ou l'année (0 = le premier) ;
      //   calendrier + position identifient la ligne (pas d'autre ID)
      // Supprimés avec leur calendrier (ON DELETE CASCADE).
      await db.execute('''
        CREATE TABLE calendarWeekdays(
          parentCalendar TEXT NOT NULL,
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          PRIMARY KEY (parentCalendar, position),
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        CREATE TABLE calendarMonths(
          parentCalendar TEXT NOT NULL,
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          days INTEGER NOT NULL,
          PRIMARY KEY (parentCalendar, position),
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v35 → v36 : réglages complets des calendriers ──
    if (from < 36) {
      // calendars :
      //   weekRestarts = 1 si la semaine recommence à chaque mois, 0 si
      //                  elle continue d'un mois à l'autre
      //   leapEvery / leapExcept / leapUnless = années bissextiles : tous
      //                  les X ans, sauf tous les Y ans, mais quand même
      //                  tous les Z ans (leapEvery NULL = aucune)
      //   nameBeforeYearOne = nom des années avant l'an 1 (« av. J.-C. »)
      await db.execute('ALTER TABLE calendars ADD COLUMN weekRestarts INTEGER NOT NULL DEFAULT 0');
      await db.execute('ALTER TABLE calendars ADD COLUMN leapEvery INTEGER');
      await db.execute('ALTER TABLE calendars ADD COLUMN leapExcept INTEGER');
      await db.execute('ALTER TABLE calendars ADD COLUMN leapUnless INTEGER');
      await db.execute("ALTER TABLE calendars ADD COLUMN nameBeforeYearOne TEXT NOT NULL DEFAULT ''");
      // calendarMonths :
      //   isMonth    = 1 pour un mois, 0 pour un jour hors mois
      //   hasWeekday = jour hors mois : 1 s'il est aussi un jour de la
      //                semaine, 0 sinon
      //   hasLeapDay = 1 pour le mois qui reçoit le jour en plus des
      //                années bissextiles
      await db.execute('ALTER TABLE calendarMonths ADD COLUMN isMonth INTEGER NOT NULL DEFAULT 1');
      await db.execute('ALTER TABLE calendarMonths ADD COLUMN hasWeekday INTEGER NOT NULL DEFAULT 1');
      await db.execute('ALTER TABLE calendarMonths ADD COLUMN hasLeapDay INTEGER NOT NULL DEFAULT 0');
      // calendarEras : les ères (startYear = année où elle commence)
      await db.execute('''
        CREATE TABLE calendarEras(
          parentCalendar TEXT NOT NULL,
          startYear INTEGER NOT NULL,
          name TEXT NOT NULL,
          PRIMARY KEY (parentCalendar, startYear),
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v36 → v37 : dernier mois consulté d'un calendrier ──
    if (from < 37) {
      // Le calendrier se rouvre là. Au départ : 1er mois de l'an 1.
      //   lastYear  = année (0 = l'an 1 avant, voir CalendarMath)
      //   lastMonth = place parmi les vrais mois (0 = le premier)
      await db.execute('ALTER TABLE calendars ADD COLUMN lastYear INTEGER NOT NULL DEFAULT 1');
      await db.execute('ALTER TABLE calendars ADD COLUMN lastMonth INTEGER NOT NULL DEFAULT 0');
    }

    // ── v37 → v38 : correspondances entre calendriers ──
    if (from < 38) {
      // calendarMonths.monthId : identifiant fixe du mois dans son
      // calendrier (la position, elle, change quand on déplace un mois)
      await db.execute('ALTER TABLE calendarMonths ADD COLUMN monthId INTEGER NOT NULL DEFAULT 0');
      await db.rawUpdate('UPDATE calendarMonths SET monthId = position + 1');
      // calendarLinks : deux calendriers associés, et leur date commune
      // (le même jour, à minuit, écrit dans chacun des deux). Supprimé avec
      // l'un ou l'autre (ON DELETE CASCADE).
      await db.execute('''
        CREATE TABLE calendarLinks(
          calendarA TEXT NOT NULL,
          yearA INTEGER NOT NULL,
          monthA INTEGER NOT NULL,
          dayA INTEGER NOT NULL,
          calendarB TEXT NOT NULL,
          yearB INTEGER NOT NULL,
          monthB INTEGER NOT NULL,
          dayB INTEGER NOT NULL,
          PRIMARY KEY (calendarA, calendarB),
          FOREIGN KEY (calendarA) REFERENCES calendars(id) ON DELETE CASCADE,
          FOREIGN KEY (calendarB) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v38 → v39 : saisons d'un calendrier ──
    if (from < 39) {
      // calendarSeasons : une saison commence chaque année le jour [day] du
      // mois [monthId] et dure jusqu'à la suivante.
      //   wordId = l'entrée de dictionnaire qui la décrit (facultatif). Si
      //            l'entrée est supprimée, la saison reste, sans lien
      //            (ON DELETE SET NULL).
      await db.execute('''
        CREATE TABLE calendarSeasons(
          parentCalendar TEXT NOT NULL,
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          color INTEGER NOT NULL,
          monthId INTEGER NOT NULL,
          day INTEGER NOT NULL,
          wordId TEXT,
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE,
          FOREIGN KEY (wordId) REFERENCES dictionaryWords(id) ON DELETE SET NULL
        )
      ''');
    }

    // ── v39 → v40 : noms des semaines du mois ──
    if (from < 40) {
      // calendars.hasWeekNames : 1 = les semaines ont un nom
      await db.execute('ALTER TABLE calendars ADD COLUMN hasWeekNames INTEGER NOT NULL DEFAULT 0');
      // calendarWeekNames : position 0 = la 1re semaine de chaque mois
      await db.execute('''
        CREATE TABLE calendarWeekNames(
          parentCalendar TEXT NOT NULL,
          position INTEGER NOT NULL,
          name TEXT NOT NULL,
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v40 → v41 : évènements d'un calendrier ──
    if (from < 41) {
      // calendarEvents : startMonth / endMonth = calendarMonths.monthId.
      //   startHour… endMinute : NULL = toute la journée
      //   placeTarget = l'objet que le lieu ouvre (NULL = aucun)
      await db.execute('''
        CREATE TABLE calendarEvents(
          id TEXT PRIMARY KEY,
          parentCalendar TEXT NOT NULL,
          name TEXT NOT NULL,
          color INTEGER NOT NULL,
          startYear INTEGER NOT NULL,
          startMonth INTEGER NOT NULL,
          startDay INTEGER NOT NULL,
          startHour INTEGER,
          startMinute INTEGER,
          endYear INTEGER NOT NULL,
          endMonth INTEGER NOT NULL,
          endDay INTEGER NOT NULL,
          endHour INTEGER,
          endMinute INTEGER,
          description TEXT NOT NULL DEFAULT '',
          place TEXT NOT NULL DEFAULT '',
          placeTarget TEXT,
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
      // calendarEventItems : les listes d'un évènement. Selon kind, value est
      //   'participant' ou 'link' : l'ID d'un objet de l'appli
      //   'image'                 : le chemin de l'image
      await db.execute('''
        CREATE TABLE calendarEventItems(
          parentEvent TEXT NOT NULL,
          kind TEXT NOT NULL,
          position INTEGER NOT NULL,
          value TEXT NOT NULL,
          FOREIGN KEY (parentEvent) REFERENCES calendarEvents(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v41 → v42 : couleur et image des mois ──
    if (from < 42) {
      // color : NULL = doré ; imagePath : NULL = pas d'image
      await db.execute('ALTER TABLE calendarMonths ADD COLUMN color INTEGER');
      await db.execute('ALTER TABLE calendarMonths ADD COLUMN imagePath TEXT');
    }

    // ── v42 → v43 : champ Date dans les rubriques ──
    if (from < 43) {
      // calendarId = pour un champ de type "date" : le calendrier où l'on
      // choisit la date (calendrier supprimé → NULL). La valeur dans
      // rubricValues = « année;mois;jour » (voir RubricDateService).
      await db.execute('ALTER TABLE rubricFields ADD COLUMN calendarId TEXT '
          'REFERENCES calendars(id) ON DELETE SET NULL');
    }

    // ── v43 → v44 : icône des templates de rubrique ──
    if (from < 44) {
      // iconDesign : « default » (timbre vide) ou une icône globale au
      // centre (« global:potion ») ; iconColors : la couleur du timbre.
      // NULL = valeurs par défaut.
      await db.execute('ALTER TABLE rubricTemplates ADD COLUMN iconDesign TEXT');
      await db.execute('ALTER TABLE rubricTemplates ADD COLUMN iconColors TEXT');
    }

    // ── v44 → v45 : icône d'un évènement ──
    if (from < 45) {
      // icon : un design de pin (NULL = pas d'icône, juste une bande)
      await db.execute('ALTER TABLE calendarEvents ADD COLUMN icon TEXT');
    }

    // ── v45 → v46 : répétition d'un évènement ──
    if (from < 46) {
      // repeatUnit : 'day', 'week', 'month' ou 'year' (NULL = pas répété)
      // repeatWeekdays : jours de la semaine en plus, « 0;3 »
      // Fin : untilYear / Month / Day, ou repeatCount fois (NULL = jamais)
      // Les fois enlevées sont dans calendarEventItems : kind = 'skipped',
      // value = « année;mois;jour ».
      for (final String column in [
        'repeatUnit TEXT', 'repeatEvery INTEGER', 'repeatWeekdays TEXT',
        'untilYear INTEGER', 'untilMonth INTEGER', 'untilDay INTEGER',
        'repeatCount INTEGER',
      ]) {
        await db.execute('ALTER TABLE calendarEvents ADD COLUMN $column');
      }
    }

    // ── v46 → v47 : calendriers affichés dans un autre ──
    if (from < 47) {
      // Quand on regarde parentCalendar, voit-on les évènements de
      // shownCalendar ? (1 = oui, 0 = non). Pas de ligne = jamais choisi :
      // oui pour lui-même, non pour les autres.
      await db.execute('''
        CREATE TABLE calendarShown(
          parentCalendar TEXT NOT NULL,
          shownCalendar TEXT NOT NULL,
          isShown INTEGER NOT NULL,
          PRIMARY KEY (parentCalendar, shownCalendar),
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE CASCADE,
          FOREIGN KEY (shownCalendar) REFERENCES calendars(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v47 → v48 : seulement des évènements répétés ──
    // Rien à changer dans les tables :
    // - un calendrier ne montre plus d'évènement unique, mais les anciens
    //   (repeatUnit NULL) restent en base, en attendant les chronologies ;
    // - calendarEventItems : nouvelle sorte, kind = 'participantText' : le
    //   nom d'un participant, simplement écrit.

    // ── v48 → v49 : « depuis toujours » et naissances ──
    if (from < 49) {
      // repeatAlways : 1 = chaque année, même avant la date de début
      // isBirth : 1 = une naissance (start = end = date de naissance)
      //   death… : la date de mort (NULL = aucune)
      //   birthTarget : la fiche, note ou rubrique de la personne (NULL =
      //   aucune)
      // Les évènements déjà là gardent leur date de début (0 partout).
      for (final String column in [
        'repeatAlways INTEGER NOT NULL DEFAULT 0', 'isBirth INTEGER NOT NULL DEFAULT 0',
        'deathYear INTEGER', 'deathMonth INTEGER', 'deathDay INTEGER',
        'birthTarget TEXT',
      ]) {
        await db.execute('ALTER TABLE calendarEvents ADD COLUMN $column');
      }
    }

    // ── v49 → v50 : frises ──
    if (from < 50) {
      // timelines : les frises
      //   color : NULL = couleur par défaut du thème
      //   parentCalendar : NULL = sans calendrier. Calendrier supprimé :
      //   la frise reste, sans calendrier (ON DELETE SET NULL).
      await db.execute('''
        CREATE TABLE timelines(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          color INTEGER,
          parentCalendar TEXT,
          FOREIGN KEY (parentCalendar) REFERENCES calendars(id) ON DELETE SET NULL
        )
      ''');
    }

    // ── v50 → v51 : scènes ──
    if (from < 51) {
      // scenes : les scènes, rangées dans un dossier (supprimées avec lui)
      //   color : NULL = couleur par défaut du thème
      await db.execute('''
        CREATE TABLE scenes(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          parentFolder TEXT NOT NULL,
          color INTEGER,
          lastModified INTEGER NOT NULL,
          FOREIGN KEY (parentFolder) REFERENCES folders(id) ON DELETE CASCADE
        )
      ''');
      // sceneTimelines : quelle scène est sur quelle frise. La ligne part
      // avec la scène ou avec la frise ; l'autre reste.
      await db.execute('''
        CREATE TABLE sceneTimelines(
          sceneId TEXT NOT NULL,
          timelineId TEXT NOT NULL,
          PRIMARY KEY (sceneId, timelineId),
          FOREIGN KEY (sceneId) REFERENCES scenes(id) ON DELETE CASCADE,
          FOREIGN KEY (timelineId) REFERENCES timelines(id) ON DELETE CASCADE
        )
      ''');
      // Index (voir v18) : retrouver vite le contenu d'un dossier ou d'une
      // frise
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_scenes_parentFolder ON scenes(parentFolder)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_sceneTimelines_timelineId '
          'ON sceneTimelines(timelineId)');
    }

    // ── v51 → v52 : contenu des scènes ──
    if (from < 52) {
      // summary : résumé court ; content : son propre texte (Delta JSON) ;
      // bannerPath, bannerOriginalPath : comme pour les notes ;
      // noteId : la note liée (alors content et les bannières sont NULL).
      //   (SET NULL : sécurité seulement. Quand une note est supprimée, son
      //   texte est d'abord copié : voir SceneService.keepNotes.)
      for (final String column in [
        'summary TEXT',
        'content TEXT',
        'bannerPath TEXT',
        'bannerOriginalPath TEXT',
        'noteId TEXT REFERENCES notes(id) ON DELETE SET NULL',
      ]) {
        await db.execute('ALTER TABLE scenes ADD COLUMN $column');
      }
    }

    // ── v52 → v53 : encadré et apparence des scènes ──
    if (from < 53) {
      // status : nom d'un SceneStatus ; place : le lieu, écrit ;
      // placeTarget : l'ID de l'objet qu'il ouvre (vidé par LinkCleaner si
      // l'objet est supprimé) ;
      // timelineImagePath, timelineColor : son apparence sur la frise
      for (final String column in [
        "status TEXT NOT NULL DEFAULT 'unknown'",
        'place TEXT',
        'placeTarget TEXT',
        'timelineImagePath TEXT',
        'timelineColor INTEGER',
      ]) {
        await db.execute('ALTER TABLE scenes ADD COLUMN $column');
      }
    }

    // ── v53 → v54 : temps et positions des scènes ──
    if (from < 54) {
      // Le temps d'une scène (voir SceneTime). Tout est NULL au départ.
      //   timeCalendar : le calendrier de la date (il ne peut pas être
      //   supprimé tant qu'une date l'utilise)
      //   start… : la date, ou le début de la période (mois, jour et heure
      //   facultatifs) ; end… : la fin de la période
      //   durationCount, durationUnit : une durée seule (« 3 », « day »)
      for (final String column in [
        'timeCalendar TEXT REFERENCES calendars(id)',
        for (final String side in ['start', 'end'])
          for (final String part in ['Year', 'Month', 'Day', 'Hour', 'Minute'])
            '$side$part INTEGER',
        'durationCount INTEGER',
        'durationUnit TEXT',
      ]) {
        await db.execute('ALTER TABLE scenes ADD COLUMN $column');
      }
      // scenePositions : sur une frise, la scène sceneId se passe avant
      // (before), pendant (during) ou en parallèle (parallel) de la scène
      // otherId. « Après » est rangé dans l'autre sens. La ligne part avec
      // l'une des scènes ou avec la frise.
      await db.execute('''
        CREATE TABLE scenePositions(
          timelineId TEXT NOT NULL,
          sceneId TEXT NOT NULL,
          kind TEXT NOT NULL,
          otherId TEXT NOT NULL,
          PRIMARY KEY (timelineId, sceneId, otherId),
          FOREIGN KEY (timelineId) REFERENCES timelines(id) ON DELETE CASCADE,
          FOREIGN KEY (sceneId) REFERENCES scenes(id) ON DELETE CASCADE,
          FOREIGN KEY (otherId) REFERENCES scenes(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v54 → v55 : participants des scènes ──
    if (from < 55) {
      // sceneParticipants : une ligne = un participant d'une scène (elle
      // part avec la scène). Seul le nom est obligatoire.
      //   effect : texte mis en forme (Delta JSON)
      //   typedAge : l'âge écrit à la main
      //   birthId : sa naissance dans un calendrier, pour calculer son âge
      //   (naissance supprimée : le participant reste, sans elle)
      await db.execute('''
        CREATE TABLE sceneParticipants(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sceneId TEXT NOT NULL,
          name TEXT NOT NULL,
          imagePath TEXT,
          role TEXT,
          effect TEXT,
          typedAge TEXT,
          birthId TEXT,
          FOREIGN KEY (sceneId) REFERENCES scenes(id) ON DELETE CASCADE,
          FOREIGN KEY (birthId) REFERENCES calendarEvents(id) ON DELETE SET NULL
        )
      ''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_sceneParticipants_sceneId '
          'ON sceneParticipants(sceneId)');
      // sceneParticipantLinks : ses liens vers des objets de l'appli
      // (retirés par LinkCleaner si l'objet est supprimé)
      await db.execute('''
        CREATE TABLE sceneParticipantLinks(
          participantId INTEGER NOT NULL,
          position INTEGER NOT NULL,
          objectId TEXT NOT NULL,
          PRIMARY KEY (participantId, objectId),
          FOREIGN KEY (participantId) REFERENCES sceneParticipants(id) ON DELETE CASCADE
        )
      ''');
    }

    // ── v55 → v56 : lignes personnalisées de l'encadré des scènes ──
    if (from < 56) {
      // sceneFields : une ligne ajoutée à l'encadré d'une scène (elle part
      // avec la scène).
      //   type : comme rubricFields ; value : ce qui est rempli
      //   unit (nombre), gaugeMax (jauge), calendarId (date) : le réglage
      //   de son type
      //   slot : combien de lignes de base sont au-dessus (0 à 5) ;
      //   position : son ordre
      await db.execute('''
        CREATE TABLE sceneFields(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sceneId TEXT NOT NULL,
          name TEXT NOT NULL,
          type TEXT NOT NULL,
          value TEXT,
          unit TEXT,
          gaugeMax INTEGER NOT NULL,
          calendarId TEXT,
          slot INTEGER NOT NULL,
          position INTEGER NOT NULL,
          FOREIGN KEY (sceneId) REFERENCES scenes(id) ON DELETE CASCADE,
          FOREIGN KEY (calendarId) REFERENCES calendars(id) ON DELETE SET NULL
        )
      ''');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_sceneFields_sceneId ON sceneFields(sceneId)');
    }

    // ── v56 → v57 : les frises vues ensemble, depuis leur calendrier ──
    if (from < 57) {
      // isTop : au-dessus de la flèche commune (1) ou en dessous (0) ; NULL =
      //   pas encore choisi (voir TimelineService.getTimelinesWithSides)
      // isShown : cochée dans la légende
      await db.execute('ALTER TABLE timelines ADD COLUMN isTop INTEGER');
      await db.execute('ALTER TABLE timelines ADD COLUMN isShown INTEGER NOT NULL DEFAULT 1');
    }

    // ── v57 → v58 : une scène n'a plus qu'une couleur ──
    if (from < 58) {
      // Celle choisie pour la frise devient aussi celle de l'icône. La
      // colonne timelineColor reste, vide : elle ne sert plus.
      await db.execute('UPDATE scenes SET color = timelineColor, timelineColor = NULL '
          'WHERE timelineColor IS NOT NULL');
    }

    // ── v58 → v59 : naissance d'un participant, simple date ──
    if (from < 59) {
      // birthCalendar, birthYear, birthMonth (id du mois), birthDay : le jour
      // cliqué dans le calendrier. Vides si c'est une naissance notée dans
      // un calendrier (birthId).
      await db.execute('ALTER TABLE sceneParticipants ADD COLUMN birthCalendar TEXT '
          'REFERENCES calendars(id) ON DELETE SET NULL');
      for (final String column in ['birthYear', 'birthMonth', 'birthDay']) {
        await db.execute('ALTER TABLE sceneParticipants ADD COLUMN $column INTEGER');
      }
    }

    // ── v59 → v60 : l'icône d'une scène ──
    if (from < 60) {
      // Le nom d'un dessin de pin, comme calendarEvents.icon (NULL = aucune)
      await db.execute('ALTER TABLE scenes ADD COLUMN icon TEXT');
    }

    // ── v60 → v61 : favoris ──
    if (from < 61) {
      // Une ligne = un objet en favori (voir FavoriteService). Pas de clé
      // étrangère, comme objectTags : LinkCleaner retire les objets supprimés.
      await db.execute('CREATE TABLE favorites(objectId TEXT PRIMARY KEY)');
    }

    // ── v61 → v62 : le globe de la carte du tutoriel ──
    if (from < 62) {
      // Elle datait d'avant les globes (le pied seul). Elle reçoit l'icône
      // d'une nouvelle carte : pied blanc, fond en marbre sombre, dessin
      // doré. Les cartes de l'utilisateur ne changent pas.
      await db.execute("UPDATE maps SET iconDesign = 'Europe_et_Afrique', "
          "iconColors = '4294967295,19211826,30715703' "
          "WHERE id = 'map_tuto_000001' AND iconDesign = 'default'");
    }
  }


  //////////////////////////////////////////////////////
  //                     SCHÉMA                       //
  //////////////////////////////////////////////////////

  Future<void> _createSchema(Database db, int version) async {
    // Table des dossiers — supporte la hiérarchie via parentFolder
    await db.execute('''
      CREATE TABLE folders(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        parentFolder TEXT,
        iconPath TEXT,
        FOREIGN KEY (parentFolder) REFERENCES folders(id) ON DELETE CASCADE
      )
    ''');

    // Table des notes — toujours rattachée à un dossier
    await db.execute('''
      CREATE TABLE notes(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        parentFolder TEXT NOT NULL,
        iconPath TEXT,
        content TEXT,
        bookmarks TEXT,
        bannerPath TEXT,
        bannerAlignment TEXT NOT NULL,
        FOREIGN KEY (parentFolder) REFERENCES folders(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE templates(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        canvasHeight INTEGER NOT NULL,
        canvasWidth INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ratings(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        emptyPath TEXT NOT NULL,
        fullPath TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sheets(
        id TEXT PRIMARY KEY
      )
    ''');

    await db.execute('''
      CREATE TABLE pages(
        id TEXT PRIMARY KEY,
        parentTemplate TEXT,
        parentSheet TEXT,
        backgroundPath TEXT,
        zOrder REAL NOT NULL,
        FOREIGN KEY (parentTemplate) REFERENCES templates(id) ON DELETE CASCADE,
        FOREIGN KEY (parentSheet) REFERENCES sheets(id) ON DELETE CASCADE,
        CHECK (
          (parentTemplate IS NOT NULL AND parentSheet IS NULL)
          OR
          (parentTemplate IS NULL AND parentSheet IS NOT NULL)
        )
      )
    ''');

    await db.execute('''
      CREATE TABLE textZones(
        id TEXT PRIMARY KEY,
        parentPage TEXT NOT NULL,
        content TEXT,
        height REAL NOT NULL,
        width REAL NOT NULL,
        topLeftCornerX REAL NOT NULL,
        topLeftCornerY REAL NOT NULL,
        isLocked INTEGER NOT NULL,
        zOrder REAL NOT NULL,
        FOREIGN KEY (parentPage) REFERENCES pages(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE photoZones(
        id TEXT PRIMARY KEY,
        parentPage TEXT NOT NULL,
        shapePath TEXT,
        photoPath TEXT,
        height REAL NOT NULL,
        width REAL NOT NULL,
        topLeftCornerX REAL NOT NULL,
        topLeftCornerY REAL NOT NULL,
        belowBackground INTEGER NOT NULL DEFAULT 0,
        zOrder REAL NOT NULL,
        FOREIGN KEY (parentPage) REFERENCES pages(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE ratingZones(
        id TEXT PRIMARY KEY,
        parentPage TEXT NOT NULL,
        ratingId TEXT NOT NULL,
        width REAL NOT NULL,
        iconSize REAL NOT NULL,
        topLeftCornerX REAL NOT NULL,
        topLeftCornerY REAL NOT NULL,
        currentValue INTEGER NOT NULL,
        maxValue INTEGER NOT NULL,
        zOrder REAL NOT NULL,
        FOREIGN KEY (parentPage) REFERENCES pages(id) ON DELETE CASCADE,
        FOREIGN KEY (ratingId) REFERENCES ratings(id) ON DELETE CASCADE
      )
    ''');
  }
}