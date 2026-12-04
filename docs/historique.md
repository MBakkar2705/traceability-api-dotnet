# Historique du projet

Le projet avance par lots. Chaque lot est vérifié, et ce qui a été exécuté et observé est écrit dans une section de [verification.md](verification.md). Quand un lot a demandé une décision de conception, elle est écrite dans un ADR (l'index est dans [adr/README.md](adr/README.md)). Ce document donne l'ordre des lots et renvoie, pour chacun, vers sa section et son ADR.

## 1. Les fondations

Une base SQL Server avec les règles métier dans des procédures stockées, essayée sur un grand volume de données inventées avant d'écrire la moindre ligne d'API.

| Lot | Ce qui a été fait | Pour en savoir plus |
|---|---|---|
| 0 | La documentation de départ : ce qu'on trace, les règles métier, le modèle de données. |  |
| 1 | La base de données : les scripts SQL qui créent le schéma `trace` et ses tables. | [verification, section 1](verification.md#1-lot-1--la-base-de-données) |
| 2a | Les procédures stockées, qui portent les règles métier, et leurs scripts de tests. | [verification, section 6](verification.md#6-lot-2a--procédures-stockées) ; [ADR 0001](adr/0001-procedures-stockees.md) ; [ADR 0002](adr/0002-tests-sur-base-reelle.md) ; [ADR 0003](adr/0003-verrou-sur-le-lot.md) |
| 2b | Un grand volume de données inventées (jusqu'à 1 000 000 de lots), des index et des mesures. | [verification, section 7](verification.md#7-lot-2b--données-volumineuses-index-et-mesures) ; [ADR 0004](adr/0004-index-simple-sur-mouvement-par-lot.md) |
| 3a | Les évolutions SQL pour l'API : lister les fermes et les stations, lire une station, compter les lots. | [verification, section 8](verification.md#8-lot-3a--procédures-de-lecture-pour-lapi) |

## 2. L'API et l'interface

L'API ASP.NET Core appelle les procédures stockées ; l'interface web React appelle l'API. Le lot 5 optimise la liste des lots.

| Lot | Ce qui a été fait | Pour en savoir plus |
|---|---|---|
| 3b | L'API : les fermes et les stations (6 routes). | [verification, section 9](verification.md#9-lot-3b--api-pour-les-fermes-et-les-stations) ; [ADR 0005](adr/0005-ado-net-sans-dapper.md) |
| 3c | L'API : les lots et leurs mouvements (4 routes). | [verification, section 10](verification.md#10-lot-3c--api-pour-les-lots) |
| 4a | L'interface web en lecture (5 écrans), et le CORS de l'API. | [verification, section 11](verification.md#11-lot-4a--interface-web-de-lecture-react) ; [ADR 0006](adr/0006-interface-web-vite-react.md) ; [ADR 0007](adr/0007-cors-dans-l-api.md) |
| 4b | L'interface web en écriture : formulaires et erreurs par champ. | [verification, section 12](verification.md#12-lot-4b--interface-web-décriture-formulaires) |
| 5 | L'optimisation de la liste des lots : le total, la dernière page, un index, des mesures. | [verification, section 13](verification.md#13-lot-5--optimisation-de-la-liste-des-lots) ; [ADR 0008](adr/0008-listbatches-page-avant-jointure-total-recompile.md) |

## 3. La CI et les conteneurs

La CI contrôle chaque changement. Les lots 7 et 8 ont mis la base, puis l'API, dans des conteneurs lancés à la main sur un poste de développement ; la pile Docker Compose du lot 14 les a remplacés par une seule commande. Les mises à jour de Dependabot, depuis le lot 15, sont listées dans [ci.md](ci.md#8-mises-à-jour-de-dependabot-fusionnées).

| Lot | Ce qui a été fait | Pour en savoir plus |
|---|---|---|
| 6 | L'intégration continue (GitHub Actions) : SQL Server en conteneur, tests à chaque push et pull request, `main` protégée. | [verification, section 14](verification.md#14-lot-6--intégration-continue) ; [ADR 0009](adr/0009-integration-continue-github-actions.md) ; [ADR 0010](adr/0010-protection-de-main-par-ruleset.md) |
| 7 | SQL Server en conteneur Docker : la base reconstruite par les scripts, l'API et l'interface essayées à la main (sur les fermes seulement). | [verification, section 15](verification.md#15-lot-7--sql-server-en-conteneur-application-lancée-à-la-main) |
| 8 | L'API dans une image Docker (`Dockerfile`), lancée à côté de SQL Server en conteneur, l'interface essayée (sur les fermes seulement). | [verification, section 16](verification.md#16-lot-8--lapi-dans-un-conteneur-docker) ; [ADR 0011](adr/0011-api-dans-une-image-docker.md) |
| 9 | La CI construit l'image Docker et rejoue `006` et `012` ; le mot de passe est limité aux étapes `sqlcmd`, les actions sont fixées par empreinte, et `docker` devient exigée pour fusionner. | [verification, section 17](verification.md#17-lot-9--la-ci-construit-limage-docker) ; [ADR 0009](adr/0009-integration-continue-github-actions.md) ; [ADR 0010](adr/0010-protection-de-main-par-ruleset.md) (notes du lot 9) |

## 4. L'identité et les rôles

Keycloak donne les jetons, l'API les vérifie et applique les rôles, l'interface s'y connecte. Puis l'auteur de chaque mouvement, les corrections (une ligne de plus, jamais une modification) et le contrôle de l'heure.

| Lot | Ce qui a été fait | Pour en savoir plus |
|---|---|---|
| 10a | Keycloak comme pseudo annuaire : realm, rôles `reader` et `writer`, jetons obtenus par deux comptes d'essai, dans Docker et sous Windows. L'API n'est pas modifiée. | [verification, section 18](verification.md#18-lot-10a--le-pseudo-annuaire-keycloak-dans-docker-et-sous-windows) ; [ADR 0012](adr/0012-keycloak-serveur-d-identification.md) |
| 10b | L'API vérifie les jetons de Keycloak (signature, émetteur, expiration, public visé) et applique les rôles. | [verification, section 19](verification.md#19-lot-10b--lapi-vérifie-les-jetons-de-keycloak-et-applique-les-rôles) ; [ADR 0013](adr/0013-jetons-keycloak-et-roles-dans-l-api.md) |
| 10c | La connexion dans l'interface web (code d'autorisation avec PKCE) ; les boutons d'écriture sont cachés sans le rôle `writer`. | [verification, section 20](verification.md#20-lot-10c--la-connexion-dans-linterface-web) ; [ADR 0014](adr/0014-connexion-dans-l-interface-web-pkce-et-jeton-en-memoire.md) |
| 11 | L'auteur de chaque mouvement, lu dans le jeton, et une colonne « Auteur » dans l'interface. | [verification, section 21](verification.md#21-lot-11--lauteur-de-chaque-mouvement) ; [ADR 0015](adr/0015-auteur-des-mouvements.md) |
| 12a | La correction des mouvements, par une ligne de plus, faite par le rôle `supervisor` (2 routes). | [verification, section 22](verification.md#22-lot-12a--la-correction-des-mouvements) ; [ADR 0016](adr/0016-correction-des-mouvements.md) |
| 12b | La correction de la fiche d'un lot (les anciens codes restent réservés) et le rôle `auditor`, seul avec `supervisor` à voir les noms des auteurs. | [verification, section 23](verification.md#23-lot-12b--la-correction-de-la-fiche-du-lot) ; [ADR 0017](adr/0017-correction-de-la-fiche-du-lot.md) |
| 12c | L'heure des mouvements : une heure à plus de 5 minutes dans le futur, ou qui n'est pas après l'étape précédente, est refusée par la base. | [verification, section 24](verification.md#24-lot-12c--lheure-des-mouvements) ; [ADR 0018](adr/0018-heure-des-mouvements.md) |

## 5. La recette et la démonstration

Un cahier de recette rejoué à la main sur une base dédiée, puis une pile de démonstration qui se lance en une commande.

| Lot | Ce qui a été fait | Pour en savoir plus |
|---|---|---|
| 13a | La base de recette `TraceabilityAcceptance`, ses outils PowerShell et le début du cahier de recette. | [verification, section 25](verification.md#25-lot-13a--la-base-de-recette-et-ses-outils) ; [ADR 0002](adr/0002-tests-sur-base-reelle.md) (note du lot 13a) |
| 13b | Les scénarios du cahier de recette, joués à la main avec de vrais jetons de Keycloak. Le code de l'application ne change pas. | [verification, section 26](verification.md#26-lot-13b--les-scénarios-de-la-recette) |
| 14 | La pile de démonstration : `docker compose up -d` lance SQL Server (avec des lots de démonstration), Keycloak, l'API et l'interface. | [verification, section 27](verification.md#27-lot-14--la-pile-de-démonstration-docker-compose) |

## 6. La chaîne d'approvisionnement, la sécurité et la qualité

Ces lots traitent les images, les dépendances, les droits d'accès à la base, l'audit et la qualité du code.

| Lot | Ce qui a été fait | Pour en savoir plus |
|---|---|---|
| 15 | L'hygiène du dépôt : licence MIT, `SECURITY.md`, images fixées par tag et empreinte, Dependabot, CodeQL. | [verification, section 28](verification.md#28-lot-15--hygiène-du-dépôt-et-de-la-chaîne-dapprovisionnement) ; [ADR 0019](adr/0019-chaine-d-approvisionnement.md) |
| 16a | Un compte limité pour l'API : elle n'utilise plus `sa`, mais un compte qui exécute les procédures et rien d'autre. | [verification, section 29](verification.md#29-lot-16a--un-compte-limité-pour-lapi) ; [ADR 0020](adr/0020-compte-limite-pour-l-api.md) |
| 16b | L'audit SQL Server : les actes de l'administrateur laissent une trace dans un fichier d'audit. | [verification, section 30](verification.md#30-lot-16b--laudit-sql-server) ; [ADR 0021](adr/0021-audit-sql-server.md) |
| 17a | La recette automatisée : la CI rejoue sur la pile Compose les scénarios de la recette qui passent par l'API, avec de vrais jetons. | [verification, section 31](verification.md#31-lot-17a--la-recette-automatisée-partie-api) ; [ADR 0022](adr/0022-recette-automatisee.md) |
| 17b | La qualité du code et la CI reproductible : analyseurs en mode strict, paquets NuGet verrouillés, tableau de couverture. | [verification, section 32](verification.md#32-lot-17b--qualité-du-code-et-ci-reproductible) ; [ADR 0023](adr/0023-qualite-du-code-et-ci-reproductible.md) |

## 7. Le lot 18 : la documentation

Le lot 18 reprend toute la documentation : un README court qui sert d'entrée, un document par sujet (démarrage, API, CI, historique, pistes, index des ADR, catalogue des scripts SQL) et une refonte de `verification.md`. Il précède la première version, `v1.0.0`.
