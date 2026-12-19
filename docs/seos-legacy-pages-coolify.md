# Reprise privée des six pages SEOS (Coolify)

## Ce que le redéploiement ajoute

Le service **migrate** du Compose exécute déjà **./bin/rails db:prepare**. La migration 20261219155000 y ajoute au plus **un brouillon Studio** nommé **Ancien site SEOS — six pages à vérifier**, plus une entrée d’audit. Les liens **Échanger** et **À propos**, ainsi que les six liens du pied de page, sont proposés dans ce même brouillon. Le fichier de transport n’est pas utilisé pour le rendu : après l’import, le contenu et le CSS des pages sont éditables dans le Studio. L’import ne change ni les utilisateurs, ni les rôles, ni le contenu ou la navigation de la version publiée.

- Pages : /gift, /service-exchanges, /service-points, /about-us, /faq, /professional-exchanges. Avant validation humaine elles sont visibles seulement dans **Super-admin → Studio du site → sélection de page**, dans l’espace de l’auteur du brouillon de base. Les routes publiques restent 404 s’il n’y avait pas déjà de page publiée.
- Base : brouillon du super-admin créé après la dernière publication (même filtre que le Studio), sinon dernière version publiée. Plusieurs super-admins en train d’éditer ? L’import automatique s’arrête sans écriture ; utilisez alors un ID et une empreinte vérifiés. L’inspection vérifie chaque slug, la corbeille du Studio et le contenu éditorial existant. Si une page a déjà été personnalisée, même une seule, les six sont bloquées ; aucune retouche n’est écrasée.
- L’accueil / n’est pas un slug du lot. Le nouveau brouillon reprend l’accueil, les réglages, documents, autres pages et liens existants de sa base. L’accueil public, l’ancienne version et les autres brouillons ne sont jamais réécrits. En revanche, ce code contient des changements visuels globaux (logo légèrement agrandi, navigation d’accueil transparente en haut), qui s’affichent quand cette version du code est effectivement déployée.
- Aucun seed dans le mécanisme de reprise. Sur une base existante la commande normale de migration ne refait pas les seeds. Ne pas exécuter db:reset, db:seed ni relancer une importation générale.
- Pas de logique commerciale importée, seulement les textes historiques. Vérifier avant publication : promesse de compensation d’une arnaque, barèmes/exemples Points Services, chiffres/témoignages et liens de contact ou d’entraide. La page Don concerne le don **d’aide**, pas une collecte. Les demandes d’aide utilisent /annonces?intent=request. La question « Comment publier une annonce ? » renvoie vers le vrai formulaire d’annonce après connexion si elle contenait encore l’ancien lien guide et son texte d’origine. Les liens personnalisés ne sont pas modifiés.

## Avant / après le déploiement

1. Vérifier qu’une sauvegarde PostgreSQL Coolify existe, qu’elle est restaurable et reste hors du conteneur web. Relever le nom et l’ID du brouillon Studio à préserver ; si la super-admin est en cours de retouches, lui demander d’enregistrer sa version avant le redéploiement.
2. Sur un conteneur **contenant le nouveau code**, effectuer la simulation sans écriture :

       ./bin/rails studio:legacy_pages_202612

   Le résultat ready fournit le source_id, le source_digest et les pages à ajouter. On peut pin ces valeurs via SEOS_LEGACY_SOURCE_ID/SEOS_LEGACY_SOURCE_DIGEST dans le service de migration, ou laisser agir le choix automatique si le brouillon est non ambigu.
3. Redéployer avec le service Compose habituel. Dans ses logs, lire studio.legacy_pages_202612 : imported = un nouveau brouillon ; already_imported/already_present = rien à faire ; conflict/skipped = rien n’a été changé par l’import et le démarrage continue. Une collision ne valide jamais le reçu d’import. Le journal Rails marque le hook comme exécuté, même si le lot a été ignoré.
4. Si le hook a été ignoré, traiter explicitement le conflit sans supprimer de version, puis refaire une simulation. Un import manuel nécessite les deux valeurs fraîches :

       APPLY=1 SOURCE_ID=... SOURCE_DIGEST=... ./bin/rails studio:legacy_pages_202612

   Aucune option « forcer ». Un reçu existe après le premier vrai ajout, donc les relances ne recréent pas le brouillon.
5. Ouvrir le nouveau brouillon en super-admin. Vérifier l’accueil existant, les six pages en aperçu desktop/mobile et la navigation. Dans le Studio, **Navigation du site** permet d’adapter les deux menus ; **Tester le brouillon** ouvre la version enregistrée et permet d'essayer les liens et accordéons. Le bloc **FAQ / Question-réponse** permet d’ajouter une question et son contenu. Publier depuis le Studio uniquement après revue explicite de tous les changements de ce brouillon. Une publication est celle de **toute la version**, pas de la seule page affichée.

## Retour arrière

Avant publication : ne pas publier le nouveau brouillon ; revenir à l’identifiant enregistré de l’ancienne version. On ne supprime pas automatiquement une version, qui a pu être modifiée par la super-admin. Après publication : préparer et faire valider le retour vers la précédente version de site via le Studio, sans restaurer la base entière. La migration inverse ne supprime volontairement aucun brouillon, aucun audit et aucune donnée. En cas de retour du code, les anciennes versions demeurent en base.

## Provenance

Les textes, images et mises en page viennent des six adresses publiques de référence fournies par SEOS. Les scripts Angular d’origine ne sont ni importés ni exécutés. Les images sont servies localement et le manifeste inclut les sources et empreintes. Les accordéons utilisent details/summary sans JavaScript. Le Studio reste le seul outil d’édition, et le site public garde le layout Rails (navigation, pied de page et contrôles déjà existants).
