# SEOS France

SEOS est une application d’entraide locale en **version de développement**, construite avec Rails 8.1. Elle permet de publier des annonces de services, organiser des échanges, suivre les Points Services, parrainer des membres et participer à des actions associatives.

L’administration comprend la modération, les organisations, les quêtes, les témoignages, les chaînes d’entraide, les demandes de confidentialité et un **éditeur visuel V2 basé sur GrapesJS**.

## Démarrer en développement

### Prérequis

| Outil | Version ou usage |
| --- | --- |
| Ruby | 3.4.7, défini dans `.ruby-version` |
| Bundler | 2.7.2 |
| Node.js | 24.8.0 |
| Yarn Classic | 1.22.22 |
| SQLite 3 | Base locale et tests habituels |
| libvips | Traitement des images |
| FFmpeg et FFprobe | Traitement des vidéos |

Depuis la racine du dépôt :

```sh
bin/setup --skip-server
bin/dev
```

Ouvrir **http://localhost:3000**. `bin/setup` installe les dépendances, prépare la base, charge les données de développement sur une base neuve et compile les assets. `bin/dev` lance Rails et la compilation JavaScript/CSS en continu.

Aucun fichier `.env` n’est nécessaire pour utiliser la démonstration locale. Les e-mails sont enregistrés dans **`tmp/mail/`**, sans envoi externe. Après une inscription, ouvrir le lien de confirmation contenu dans le fichier mail.

Pour mettre à jour une base locale existante et compléter ses données de démonstration :

```sh
bin/rails db:migrate
bin/rails db:seed
yarn build
```

Les seeds ne réinitialisent pas les mots de passe ou les contenus déjà personnalisés. Redémarrer Rails après une modification des routes ou de la configuration. La base et les téléversements locaux sont conservés dans `storage/`.

### Comptes de démonstration

Connexion : **http://localhost:3000/auth/connexion**. Mot de passe initial commun : **`SeosDemo2026!`**.

| E-mail | Parcours de démonstration |
| --- | --- |
| `membre@seos.test` | Compte personnel et annonces |
| `association@seos.test` | Responsable de l’association vérifiée « Entraide solidaire — Démo » |
| `admin@seos.test` | Modération et droits administratifs de démonstration |
| `partenaire@seos.test` | Membre lié à une organisation en attente de vérification |
| `superadmin@seos.test` | Administration complète, permissions et éditeur du site |

Ces comptes sont actifs et confirmés. Le jeu local comprend aussi des profils, catégories, annonces illustrées, missions solidaires, quêtes, barèmes de points et contenus de présentation. Il est réservé au développement.

## Utiliser l’application

| Espace | Accès et fonctions |
| --- | --- |
| Site public | `/` ; annonces `/annonces` ; communauté `/communaute` ; associations `/associations` ; missions `/voyage-solidaire` |
| Compte membre | `/compte` : profil, annonces, échanges, favoris, notifications et réglages |
| Engagement | `/compte/points`, `/compte/engagement`, `/compte/chaines` et `/compte/confiance` |
| Organisations | `/compte/organisations` : présentation, équipe et missions selon le rôle du membre |
| Administration | `/admin` : modération, membres, activité et outils accessibles selon les permissions |
| Éditeur du site | `/admin/site`, réservé au super-admin |
| Confidentialité | `/preferences-confidentialite` et `/compte/confidentialite` |

Les échanges peuvent se faire sous forme de don, de troc ou de Points Services. Les transferts de points accompagnent la confirmation de l’échange ; les récompenses et les ajustements sont enregistrés dans le portefeuille. Le parrainage actuel utilise un lien personnel permanent, accessible depuis l’espace Confiance.

### Supprimer ou récupérer son compte

Dans **Mon compte → Réglages → Supprimer mon compte** (également accessible depuis le tableau de bord et **Compte & sécurité**), le membre confirme son mot de passe et sa demande. Le compte est immédiatement désactivé, ses sessions sont révoquées, ses annonces et son profil sont retirés de la vue publique. Ses échanges et conversations sont mis en pause. Ses données restent conservées pendant **15 jours**.

Pendant ce délai, une connexion avec ses identifiants habituels ou son identité Google déjà liée ouvre uniquement l’écran de récupération, qui affiche la date limite. Le bouton **Annuler la suppression et récupérer mon compte** restaure l’accès sans effacer ses données ni sa progression. Les dates d’expiration habituelles et les décisions de modération continuent de s’appliquer. Le dernier super administrateur et le propriétaire unique d’une association doivent d’abord transférer cette responsabilité.

À l’échéance, la récupération est définitivement refusée. `AccountErasureJob` efface les identifiants, coordonnées, contenus personnels, messages envoyés, fichiers, preuves et exports du membre. Le compte devient un enregistrement technique sans identité, affiché comme **Ancien membre**. Les écritures et soldes PS, les transferts déjà effectués, les positions et liens des chaînes sont conservés ; aucun point n’est retiré aux autres membres. Les contenus propres aux autres participants et aux associations ne sont pas supprimés.

En production, Solid Queue conserve le travail différé et `AccountClosureMaintenanceJob` recherche toutes les 15 minutes les suppressions arrivées à échéance, y compris après une interruption du worker. Les traitements sont réessayés en cas d’échec et une ancienne tâche ne peut pas effacer un compte récupéré. Le service `jobs` doit rester actif. En développement, les tâches différées de l’adaptateur asynchrone ne survivent pas à un redémarrage ; pour traiter les échéances locales, utiliser `bin/rails runner 'AccountClosure.due.find_each { |closure| Accounts::Closure.erase!(closure: closure) }'`.

L’effacement concerne la base et le stockage actifs de l’application. Les sauvegardes externes et les e-mails déjà reçus restent soumis à leur propre conservation. Une restauration de sauvegarde doit réappliquer les demandes de suppression intervenues depuis sa création avant la remise en ligne ; elle ne doit jamais rouvrir un compte dont le délai de récupération est terminé.

### Gérer la plateforme

La **Vue d’ensemble** de l’administration comporte les onglets **Activité**, **Outils de gestion**, **Accès des membres**, **Demandes de données** et **Journal d’audit**, selon les permissions du compte. Les accès des membres sont réservés aux super administrateurs : suspension groupée avec prévisualisation et seconde confirmation, ou blocage temporaire d’une adresse e-mail. Les champs indiquent les formats attendus avec des exemples.

Les moteurs de recherche et robots d’IA peuvent parcourir les pages publiques par défaut. Cette configuration est définie dans le code ; les espaces privés et les aperçus administratifs restent exclus.

**Conversations privées**, réservé au super administrateur, permet de retrouver les échanges entre membres et les conversations de candidature aux missions. Le contenu reste masqué jusqu’à une consultation avec motif, journalisée et valable 15 minutes. Les pièces jointes suivent le même contrôle. La lecture ne marque aucun message comme lu. Dans les échanges entre membres, un message peut être masqué ou restauré avec un motif sans effacer son contenu original. La fiche du membre donne accès à ses conversations et aux actions de suspension existantes. Les administrateurs ordinaires conservent l’accès lié à un signalement ouvert.

**Règles des Points Services**, également réservé au super administrateur, propose deux rubriques : récompenses et plafonds, puis barème indicatif des services. Une nouvelle version est simulée avant confirmation ; elle peut s’appliquer dès publication ou à une date future. L’historique, les montants déjà crédités et les accords existants sont conservés. Le montant du parrainage suit désormais le barème applicable, y compris dans les informations affichées aux membres.

Les nouveaux prix de services et accords se choisissent par multiples de **10 PS**. Une demande d’aide en PS doit être couverte par le solde de son auteur ; si celui-ci baisse, l’annonce est masquée du catalogue jusqu’à ce que le budget soit à nouveau suffisant. Une offre de service peut être publiée sans solde : c’est la personne qui demande ce service qui doit disposer des PS. Les contrôles sont répétés à la prise de contact, à l’acceptation, à la négociation et aux confirmations ; le débit final reste atomique. Les anciens montants d’annonces hors de ce pas doivent être actualisés avant de redevenir disponibles ; les accords déjà enregistrés restent inchangés.

### Activer ou désactiver des fonctionnalités

Le super administrateur dispose de **Fonctionnalités** dans le menu Outils. Associations, quêtes, chaînes, parrainage, témoignages, mises en avant, Voyage solidaire, carte, journal et connexion Google peuvent être activés ou désactivés séparément. Chaque changement passe par une prévisualisation de ses conséquences, un motif et une confirmation ; l’historique conserve l’auteur et la date.

La désactivation masque les pages, menus et blocs concernés, bloque les formulaires et les accès directs, et suspend leurs notifications. Les données et leur statut sont conservés. Les dossiers restent consultables en lecture seule par le super administrateur. Le Voyage solidaire dépend des associations : désactiver les associations le rend indisponible tout en conservant son propre réglage. Les dates d’expiration continuent de s’appliquer et les anciennes notifications ne sont pas renvoyées à la réactivation.

Les annonces, les échanges et le moteur de Points Services sont toujours disponibles. Les soldes, écritures, barèmes et calculs de points restent inchangés ; les récompenses déjà prises en charge par ce moteur continuent de suivre ses règles. La connexion Google exige les identifiants du serveur ; sa désactivation demande le mot de passe SEOS du super administrateur et ne coupe pas l’envoi Gmail.

Dans le Studio, **Avancé → Afficher avec une fonctionnalité** permet d’associer un élément libre à un module. Les compositions prédéfinies concernées sont déjà associées. Un bloc désactivé reste dans l’éditeur avec un repère, mais disparaît du rendu public et de la vérification avant publication, sans réécrire la composition enregistrée.

### Modifier le site avec le Studio V2

1. Se connecter avec le super-admin, ouvrir **Administration → Outils → Éditeur visuel**.
2. Choisir la page dans le sélecteur du constructeur.
3. Ajouter une composition ou un élément, puis sélectionner les éléments pour modifier leur texte, leur apparence et leur disposition.
4. Cliquer sur **Enregistrer** pour conserver un brouillon privé.
5. Cliquer sur **Vérifier et publier**, relire l’aperçu pleine page, régler sa largeur avec le curseur ou les boutons d’appareil, puis confirmer avec **Enregistrer et publier**.

Les modifications deviennent publiques après cette dernière confirmation. Les contenus dynamiques, comme les annonces ou les missions, sont alimentés par l’application. Les anciennes URL d’ouverture de l’éditeur redirigent vers la V2.

Les réglages courants sont présentés en français dans **Style** ; les propriétés CSS détaillées restent dans **Avancé → Réglages techniques**. Le **Plan de la page** présente les sections et leurs éléments avec des noms tirés des textes et des descriptions d’images. Dépliez une section pour sélectionner un élément, puis ouvrez **Réglages** pour le modifier ; les poignées permettent de déplacer les éléments. Les vagues existantes se sélectionnent aussi depuis ce plan : direction, courbure, hauteur, couleur et inclinaison sont réglables. Les boutons miroir retournent aussi les autres éléments. Un changement de page enregistre les modifications en cours ; une erreur d’enregistrement maintient la page ouverte.

Dans **Ajouter → Créer une section libre**, partez d’une section entièrement vide. Les éléments ajoutés avec le bouton **+** de la bibliothèque sont placés dans la section libre sélectionnée ; le glisser-déposer permet aussi de choisir leur emplacement. L’indication affichée dans une section vide appartient uniquement à l’éditeur.

Pour créer un **modèle de section réutilisable**, sélectionnez une section libre ou une composition existante, puis **Réglages → Modèle de section → Enregistrer comme modèle**. Donnez-lui un nom, une description facultative et, si nécessaire, une fonctionnalité associée. Le modèle conserve la composition, les textes, médias, styles, polices, vagues, animations et règles pour les différentes tailles d’écran. Les widgets métier restent alimentés par l’application.

Retrouvez vos créations dans **Ajouter → Compositions → Mes modèles**, sur toutes les pages du Studio. Chaque ajout crée une copie indépendante avec ses propres styles. Le lien à une fonctionnalité masque la section lorsque ce module est désactivé, sans supprimer ses données. Pour modifier le contenu d’un modèle, ajoutez-le à une page, personnalisez sa copie, puis **Mettre à jour le modèle d’origine** dans les réglages de la section. Cela ne modifie pas les copies déjà placées. **Gérer mes modèles** permet de renommer, changer le lien à une fonctionnalité, archiver ou restaurer un modèle. La bibliothèque est privée ; les sections ajoutées suivent le processus habituel d’enregistrement et de publication.

Dans **Réglages → Style → Couleurs de la section**, choisissez une couleur dans la palette ou utilisez le sélecteur libre. Le fond uni remplace les dégradés de cette section, et les vagues voisines suivent sa couleur. Le texte s’adapte pour rester lisible tant que sa couleur n’a pas été choisie manuellement. Les couleurs déjà personnalisées sur les éléments sont conservées.

**Style du site** permet de choisir séparément les polices des textes et des titres pour toutes les pages, avec aperçu immédiat. Dans les réglages de chaque élément, **Police**, **Taille du texte** et **Taille précise (px)** permettent une personnalisation locale. Choisir **Police du site** rétablit la police générale pour cet élément. DM Sans et Playfair Display sont intégrées ; les autres familles dépendent des polices disponibles sur l’appareil. Ces choix restent privés jusqu’à la publication du Studio.

Dans ce même panneau, les cartes **Logo · Barre de navigation** et **Logo · Pied de page** permettent de choisir une image importée ou d’importer un PNG, JPEG ou WebP de 5 Mo maximum. La transparence des nouveaux imports est conservée. Chaque logo a sa description pour les lecteurs d’écran et son bouton **Rétablir le logo SEOS**. Cliquer sur un logo dans le canevas ouvre aussi ces réglages. Les changements s’appliquent à toutes les pages après enregistrement et publication ; les images des brouillons restent privées.

Pour les CGU, la confidentialité, les cookies et les mentions légales, ouvrir **Documents légaux**. Chaque document a son titre, son résumé et un texte avec boutons de mise en forme. Les textes restent privés jusqu’à la publication du Studio, qui crée des versions légales séparées et auditées. **Reprendre la version publique** remplace le brouillon local du document sélectionné par le contenu public actuel. Une publication devenue obsolète est refusée pour préserver les corrections faites entre-temps.

Le bouton **Durées de conservation des données**, dans ce même panneau, permet de préparer et simuler les réglages de conservation, exprimés en jours. Leur activation conserve la validation juridique et la confirmation par un autre super administrateur. Les demandes personnelles d’accès, d’export ou d’effacement se traitent dans **Vue d’ensemble → Demandes de données**. Les anciennes entrées « Journal & textes légaux » et « Confidentialité » ont été retirées du menu.

## Configuration d’environnement

**Le seul modèle de configuration est [`.env.example`](.env.example), à la racine.** Il présente les variables utilisées par le déploiement de production et les options facultatives de l’application.

```sh
cp .env.example .env
```

Remplacer les valeurs `REPLACE_WITH_…` avant de démarrer le Compose. Le fichier `.env` est ignoré par Git et exclu de l’image Docker.

- **Docker Compose** charge automatiquement `.env` depuis la racine. Un autre fichier peut être choisi avec `--env-file /chemin/seos.env`.
- **Coolify** reçoit ces variables dans son interface de configuration ; ne pas ajouter les secrets au dépôt.
- **Rails en développement** utilise les variables exportées dans le terminal. `bin/dev` ne charge pas le `.env` de production. Pour activer une option locale, exporter uniquement les variables utiles avant de le lancer.

### Messagerie et connexion Google

| Usage | Variables |
| --- | --- |
| Expéditeur des e-mails de l’application | `SEOS_MAIL_FROM` |
| Mot de passe d’application Google pour le SMTP Gmail | `GMAIL_APP_PASSWORD` |
| Compte Gmail si l’expéditeur est un alias | `GMAIL_SMTP_USER` (facultatif) |
| Connexion facultative avec Google | `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` |
| Fond de carte facultatif | `MAP_TILE_URL`, avec les paramètres `{z}`, `{x}`, `{y}` |

En production, SEOS envoie les confirmations, réinitialisations et notifications via `smtp.gmail.com` sur le port TCP 587 avec STARTTLS obligatoire et vérification du certificat. Autoriser les connexions sortantes sur ce port depuis le service `jobs`. En développement, les messages restent dans `tmp/mail/` sauf activation explicite de `SEOS_MAIL_DELIVERY=gmail_smtp`. Les tests utilisent la boîte locale de Rails.

#### Mise en service dans Coolify

1. Activer la validation en deux étapes de la boîte expéditrice et créer un [mot de passe d’application Google](https://myaccount.google.com/apppasswords) nommé SEOS. [Conditions de disponibilité](https://support.google.com/accounts/answer/185833?hl=fr).
2. Dans **Environment Variables → Production**, définir `GMAIL_APP_PASSWORD` avec les 16 caractères obtenus. Les espaces de présentation sont ignorés. Garder ce secret hors des images Docker, du dépôt et des journaux. Ne jamais utiliser le mot de passe principal du compte.
3. Vérifier `SEOS_MAIL_FROM`. SEOS utilise l’adresse qu’il contient pour se connecter. Si cette adresse est un alias autorisé, préciser la boîte de connexion dans `GMAIL_SMTP_USER`.
4. Déployer cette version sur `web` et `jobs`. Dans le terminal de `jobs`, lancer `bin/rails seos:mail:check`. Cette commande affiche l’état de la file et vérifie l’authentification SMTP sans envoyer d’e-mail. Vérifier que la méthode est `gmail_smtp`, que la file est active et qu’au moins un worker et un dispatcher répondent.
5. Pour un compte de test déjà créé, demander le renvoi de la confirmation, puis une nouvelle récupération de mot de passe. Contrôler les messages envoyés chez Gmail et leur réception. Les jobs déjà en échec ne repartent pas automatiquement.
6. Retirer les anciennes variables d’envoi `SEOS_MAIL_DELIVERY`, `GMAIL_CLIENT_ID`, `GMAIL_CLIENT_SECRET` et `GMAIL_REFRESH_TOKEN` de Coolify après la bascule. Conserver `GOOGLE_CLIENT_ID` et `GOOGLE_CLIENT_SECRET` pour la connexion des membres et le callback `https://VOTRE_HOTE/auth/auth/google_oauth2/callback`.

#### Suivi des envois

`bin/rails seos:mail:status` affiche les compteurs Solid Queue et les envois d’authentification enregistrés sur 24 h sans se connecter à Gmail. Une acceptation SMTP ne garantit pas la réception. Les échecs de connexion temporaires et les refus temporaires explicites donnent lieu à cinq tentatives au maximum pour l’authentification et trois pour les notifications. Un refus d’authentification exige de vérifier les identifiants. Google révoque les mots de passe d’application lors d’un changement du mot de passe principal.

Si la connexion est perdue pendant la transmission, le statut reste `uncertain`. SEOS bloque la réémission automatique du même message pour éviter un doublon. Vérifier les messages envoyés dans Gmail à l’aide de la recherche `rfc822msgid:IDENTIFIANT`. La vérification automatique par lecture de la boîte Gmail a été retirée. Les arguments des tâches d’authentification restent masqués dans les journaux.

## Bases et initialisation

| Environnement | Base | Seeds |
| --- | --- | --- |
| Développement | SQLite | Toutes les données et démonstrations locales |
| Test | SQLite par défaut ; PostgreSQL pour le contrôle de compatibilité CI | Références métier lorsqu’un test demande les seeds |
| Production | PostgreSQL | Uniquement l’accueil publié et ses dix sections de base |

`db/seeds.rb` sélectionne le fichier approprié dans `db/seeds/`. Au premier `db:prepare` d’une nouvelle production, l’accueil est initialisé dans une transaction. Un marqueur `SeedRun` empêche toute nouvelle création : un redémarrage ou même un `db:seed` manuel ne remplace ni ne recrée un accueil déjà initialisé, y compris après sa suppression.

Les bases existantes sont préservées lors de la mise à niveau. Aucun compte, annonce, quête, barème ou document légal de démonstration n’est créé par les seeds de production.

Le schéma standard est **`db/schema.rb`**. Les migrations fonctionnent sur SQLite et PostgreSQL sans renommage des fichiers historiques. Les règles métier sont écrites en Ruby, avec transactions et verrouillages ; les clés étrangères, index uniques et contraintes simples restent dans la base. Les écritures SQL directes et les méthodes qui ignorent les callbacks ne bénéficient pas des protections des modèles Rails.

## Vérifier les changements

```sh
yarn build
yarn build:check
bundle exec rspec
bin/check-ledger-concurrency
bin/check-exchange-concurrency
bin/rails zeitwerk:check
bin/rubocop
```

RSpec couvre les modèles, services, requêtes HTTP et parcours navigateur. **Compiler les assets avant les tests** : un build absent ou périmé est refusé. Pour travailler sur un groupe ciblé sans appliquer les seuils globaux de couverture :

```sh
COVERAGE=0 bundle exec rspec spec/requests/studio_builder_v2_spec.rb
```

Les tests navigateur utilisent Chrome for Testing et ChromeDriver, à la version inscrite dans `.chrome-version`. Selenium peut les installer ; `CHROME_BIN` et `CHROMEDRIVER_BIN` permettent d’utiliser une installation existante. Les captures et rapports restent dans `tmp/`. Les références visuelles et leur procédure de revue sont décrites dans `spec/fixtures/visual/foundations/README.md`.

`bin/ci` regroupe les vérifications locales. Les workflows GitHub vérifient aussi PostgreSQL, les migrations et le Compose. Les seuils de couverture sont définis dans `spec/spec_helper.rb` ; les audits de dépendances et `bin/brakeman` complètent les tests fonctionnels.

## Production avec Docker Compose et Coolify

Le [`docker-compose.yml`](docker-compose.yml) construit le code du dépôt et regroupe tous les services dans **une seule application Coolify**, sans `include:`.

| Service | Fonction |
| --- | --- |
| `postgres` | PostgreSQL 17 ; bases principale, cache, queue et cable |
| `migrate` | `bin/rails db:prepare`, puis arrêt normal avec code 0 |
| `web` | Rails/Puma derrière Thruster, port interne 80 |
| `jobs` | Solid Queue, traitement asynchrone et tâches planifiées |

Solid Cache et Solid Cable utilisent PostgreSQL. Les services et dépendances actuels ne nécessitent ni Redis ni Sidekiq. Le worker charge les tâches de `config/recurring.yml` : suppression des comptes après 15 jours, confidentialité, points, confiance, expiration des annonces et nettoyage des tâches terminées. Ne pas activer un second worker Solid Queue dans Puma avec cette configuration.

### Préparer les variables

Générer séparément le mot de passe PostgreSQL, `SECRET_KEY_BASE` et les trois clés `ACTIVE_RECORD_ENCRYPTION_*`, par exemple avec cinq exécutions de :

```sh
openssl rand -hex 32
```

Conserver ces valeurs entre les redéploiements et les sauvegarder séparément des données. Les clés de chiffrement d’origine sont nécessaires à la restauration des données chiffrées. `RAILS_MASTER_KEY` est nécessaire uniquement si des secrets sont lus dans les credentials Rails chiffrés.

Renseigner l’hôte public sans protocole ni chemin, l’adresse Gmail expéditrice et son mot de passe d’application. Ne pas définir `DATABASE_URL` pour cette stack : les quatre bases sont configurées avec les variables `POSTGRES_*`. Modifier `POSTGRES_PASSWORD` ne change pas le mot de passe d’un rôle PostgreSQL déjà créé dans un volume existant.

### Déployer dans Coolify

1. Créer une **Application depuis le dépôt Git**, sélectionner la branche et choisir le build pack **Docker Compose**.
2. Définir **Base Directory** sur `/` et **Docker Compose Location** sur `/docker-compose.yml`. Garder le mode Raw Compose désactivé.
3. Recharger la configuration et vérifier les quatre services et les deux volumes persistants.
4. Saisir les variables de `.env.example` dans Coolify, en remplaçant toutes les valeurs d’exemple.
5. Affecter le domaine HTTPS au seul service **web**, avec le port interne **80** : par exemple `https://seos.example.org:80` dans le champ Coolify. L’URL publique reste `https://seos.example.org`.
6. Déployer. PostgreSQL devient sain, `migrate` termine avec code 0, puis `web` et `jobs` démarrent.

Le proxy Coolify termine HTTPS. `SEOS_ASSUME_SSL=true` configure Rails pour cet accès. Les bases et le worker ne publient aucun port sur l’hôte.

Pour lancer la même stack hors Coolify, depuis la racine avec un `.env` rempli :

```sh
docker compose config --quiet
docker compose up --build -d
```

Un proxy HTTPS ou un override de publication du port web est nécessaire pour y accéder. Pour un essai local en HTTP, définir aussi `SEOS_ASSUME_SSL=false`.

### Premier compte et vérifications

La production ne contient aucun compte de démonstration. Créer un compte par inscription, confirmer son e-mail, puis initialiser le premier super-admin depuis le conteneur :

```sh
docker compose exec -e EMAIL=adresse-du-compte@example.org web bin/rails seos:bootstrap_super_admin
```

Cette commande refuse de s’exécuter si un super-admin existe déjà. Elle journalise l’action et révoque les sessions du compte : se reconnecter ensuite.

```sh
docker compose ps -a
docker compose logs migrate web jobs
curl --fail https://seos.example.org/up
docker compose exec web bin/rails runner 'puts ActiveRecord::Base.connection.adapter_name'
docker compose exec jobs bin/rails runner 'p SolidQueue::Process.pluck(:kind, :last_heartbeat_at)'
docker compose exec jobs bin/rails runner 'p SolidQueue::RecurringTask.pluck(:key)'
```

Vérifier PostgreSQL, une réponse HTTP 200, des processus actifs et les six tâches récurrentes, puis une inscription avec confirmation et un parcours de sauvegarde/publication V2. L’initialisation vise une nouvelle production PostgreSQL ; aucune ancienne base SQLite n’est importée automatiquement.

### Persistance et sauvegardes

- `postgres_data` conserve les quatre bases PostgreSQL.
- `app_storage`, partagé par le web et le worker, conserve les téléversements et fichiers privés.

Conserver l’identité de ces volumes lors des redéploiements. Ne pas utiliser `docker compose down -v` pour une mise à jour.

`bin/backup create-production` exporte les quatre bases avec `pg_dump`, copie les fichiers et crée un manifeste SHA-256. Arrêter les écritures et le worker pendant la sauvegarde. Sur l’hôte, préparer un dossier `backups` accessible à l’UID/GID **1000**, utilisé par l’image Rails, puis :

```sh
docker compose stop web jobs
docker compose run --rm --no-deps -e SEOS_WRITERS_STOPPED=1 \
  -v "$PWD/backups:/backups" web \
  bin/backup create-production /rails/storage /backups/instantane
docker compose start web jobs
```

Choisir un nouveau dossier pour chaque instantané et copier les sauvegardes hors de l’hôte. Les commandes suivantes vérifient une sauvegarde et préparent une copie de restauration sans écraser une base active :

```sh
bin/backup verify DOSSIER
bin/backup restore SOURCE NOUVEAU_DOSSIER
```

Pour restaurer réellement : créer quatre bases vides compatibles, charger chaque archive `primary.dump`, `cache.dump`, `queue.dump` et `cable.dump` avec `pg_restore --no-owner --no-privileges --dbname=BASE ARCHIVE.dump`, restaurer le dossier `storage` avec l’UID/GID 1000 et remettre les secrets d’origine. Relancer ensuite `db:prepare`, le web et le worker. Le marqueur d’initialisation est sauvegardé avec la base principale.

Le client PostgreSQL est inclus dans l’image. Les commandes SQLite de `bin/backup` restent disponibles pour les données locales. Les migrations qui retirent les anciennes protections SQL sont irréversibles : garder une sauvegarde avant une mise à niveau réelle. Une montée de version majeure de PostgreSQL demande une migration dédiée.

## Documentation complémentaire

Les documents de conception et suivis de livraison se trouvent dans [`docs/`](docs/README.md). Le présent README décrit les commandes et parcours de la version actuelle. Les réglages métier, contenus légaux et identifiants des services externes doivent être renseignés pour l’instance exploitée.
