# Index des ADR

Un ADR (Architecture Decision Record) est la trace écrite d'une décision de conception : ce qui a été choisi, pourquoi, quelles alternatives ont été écartées et ce que le choix coûte. Dans ce projet, on n'en écrit un que pour une vraie décision avec alternatives.

Chaque fichier a les mêmes parties : le statut, le contexte, la décision, les alternatives écartées, les conséquences et les notes. Le corps d'un ADR est un enregistrement : seuls le statut et les notes changent. Les notes, en bas du fichier, sont datées et disent ce qui a changé après coup ; le corps garde la décision telle qu'elle a été prise. Les 23 ADR sont « Accepté », aucun n'a été remplacé.

Le tableau suit l'ordre des numéros, qui est aussi l'ordre chronologique. La colonne « Lot » mène à la phase du projet décrite dans [historique.md](../historique.md).

| ADR | Décision | Lot | Accepté le |
|---|---|---|---|
| [0001](0001-procedures-stockees.md) | Les règles métier sont dans des procédures stockées. | [2a](../historique.md#1-les-fondations) | 2026-10-18 |
| [0002](0002-tests-sur-base-reelle.md) | Les tests d'intégration tournent sur une vraie base SQL Server. | [2a](../historique.md#1-les-fondations) | 2026-10-18 |
| [0003](0003-verrou-sur-le-lot.md) | Un verrou sur le lot protège deux mouvements simultanés. | [2a](../historique.md#1-les-fondations) | 2026-10-18 |
| [0004](0004-index-simple-sur-mouvement-par-lot.md) | Un index simple sur les mouvements par lot. | [2b](../historique.md#1-les-fondations) | 2026-10-19 |
| [0005](0005-ado-net-sans-dapper.md) | Accès aux données en ADO.NET, sans Dapper. | [3b](../historique.md#2-lapi-et-linterface) | 2026-10-20 |
| [0006](0006-interface-web-vite-react.md) | L'interface web en Vite, React et TypeScript. | [4a](../historique.md#2-lapi-et-linterface) | 2026-10-21 |
| [0007](0007-cors-dans-l-api.md) | CORS dans l'API, plutôt qu'un proxy de développement. | [4a](../historique.md#2-lapi-et-linterface) | 2026-10-21 |
| [0008](0008-listbatches-page-avant-jointure-total-recompile.md) | `ListBatches` : page découpée avant la jointure, total refait à chaque appel, index sur la ferme. | [5](../historique.md#2-lapi-et-linterface) | 2026-10-23 |
| [0009](0009-integration-continue-github-actions.md) | Intégration continue avec GitHub Actions : SQL Server en conteneur (authentification SQL), déclenchement à chaque push et pull request. | [6](../historique.md#3-la-ci-et-les-conteneurs) | 2026-10-26 |
| [0010](0010-protection-de-main-par-ruleset.md) | Protection de `main` par un ruleset GitHub : pull request obligatoire et vérifications exigées pour fusionner. | [6](../historique.md#3-la-ci-et-les-conteneurs) | 2026-10-26 |
| [0011](0011-api-dans-une-image-docker.md) | L'API dans une image Docker, construite par un `Dockerfile` à la racine ; environnement et secrets donnés au lancement. | [8](../historique.md#3-la-ci-et-les-conteneurs) | 2026-11-03 |
| [0012](0012-keycloak-serveur-d-identification.md) | Keycloak comme serveur d'identification (OAuth 2.0 et OpenID Connect), réglages gardés dans `identity/traceability-realm.json`. | [10a](../historique.md#4-lidentité-et-les-rôles) | 2026-11-05 |
| [0013](0013-jetons-keycloak-et-roles-dans-l-api.md) | L'API vérifie les jetons de Keycloak (signature, émetteur, expiration, public visé) et applique les rôles `reader` et `writer`. | [10b](../historique.md#4-lidentité-et-les-rôles) | 2026-11-07 |
| [0014](0014-connexion-dans-l-interface-web-pkce-et-jeton-en-memoire.md) | L'interface web se connecte avec le flux code d'autorisation et PKCE, garde le jeton en mémoire et le renouvelle automatiquement. | [10c](../historique.md#4-lidentité-et-les-rôles) | 2026-11-09 |
| [0015](0015-auteur-des-mouvements.md) | Chaque mouvement enregistre son auteur, lu dans le jeton, avec son identifiant et son nom. | [11](../historique.md#4-lidentité-et-les-rôles) | 2026-11-10 |
| [0016](0016-correction-des-mouvements.md) | Un mouvement ne se modifie pas, il se corrige par une ligne de plus, faite par un rôle `supervisor`. | [12a](../historique.md#4-lidentité-et-les-rôles) | 2026-11-12 |
| [0017](0017-correction-de-la-fiche-du-lot.md) | La fiche d'un lot se corrige par une ligne de plus, les anciens codes restent réservés, et les noms des auteurs ne sont montrés qu'à `auditor` et `supervisor`. | [12b](../historique.md#4-lidentité-et-les-rôles) | 2026-11-16 |
| [0018](0018-heure-des-mouvements.md) | Une heure à plus de 5 minutes dans le futur, ou qui n'est pas après l'étape précédente, est refusée par la base (erreurs 50310 et 50311). | [12c](../historique.md#4-lidentité-et-les-rôles) | 2026-11-20 |
| [0019](0019-chaine-d-approvisionnement.md) | Licence MIT, images fixées par tag et empreinte, Dependabot sans regroupement avec un délai, CodeQL en réglage par défaut. | [15](../historique.md#6-la-chaîne-dapprovisionnement-la-sécurité-et-la-qualité) | 2026-11-27 |
| [0020](0020-compte-limite-pour-l-api.md) | Un compte SQL limité pour l'API (exécution des procédures du schéma `trace`, refus explicite de modifier ou supprimer les journaux), mot de passe jetable en CI ; un administrateur n'est pas limité. | [16a](../historique.md#6-la-chaîne-dapprovisionnement-la-sécurité-et-la-qualité) | 2026-11-29 |
| [0021](0021-audit-sql-server.md) | L'audit SQL Server enregistre les actes de l'administrateur du serveur (fichier d'audit) ; déclencheurs et tables ledger essayés et écartés. | [16b](../historique.md#6-la-chaîne-dapprovisionnement-la-sécurité-et-la-qualité) | 2026-11-30 |
| [0022](0022-recette-automatisee.md) | 20 scénarios du cahier rejoués par la CI sur la pile Docker Compose, avec de vrais jetons de Keycloak. | [17a](../historique.md#6-la-chaîne-dapprovisionnement-la-sécurité-et-la-qualité) | 2026-12-01 |
| [0023](0023-qualite-du-code-et-ci-reproductible.md) | Règles de code décrites par `.editorconfig`, avertissements bloquants en CI seulement, paquets NuGet verrouillés (CI et image Docker), tableau de couverture sans seuil, tests de la pile jamais ignorés. | [17b](../historique.md#6-la-chaîne-dapprovisionnement-la-sécurité-et-la-qualité) | 2026-12-02 |

Un nouvel ADR prend le numéro suivant, et sa ligne s'ajoute à ce tableau.
