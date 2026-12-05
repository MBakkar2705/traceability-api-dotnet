# Intégration continue

La CI est le fichier `.github/workflows/ci.yml`. Elle se lance à chaque push et à chaque pull request, et contrôle que le projet se construit et que ses tests passent. Ce document dit ce que contrôle chaque tâche, ce que la fusion dans `main` exige et comment les dépendances sont suivies. Le constat, les limites et les hypothèses sont dans [verification.md](verification.md), sections [14](verification.md#14-lot-6--intégration-continue), [17](verification.md#17-lot-9--la-ci-construit-limage-docker), [28](verification.md#28-lot-15--hygiène-du-dépôt-et-de-la-chaîne-dapprovisionnement), [29](verification.md#29-lot-16a--un-compte-limité-pour-lapi), [30](verification.md#30-lot-16b--laudit-sql-server), [31](verification.md#31-lot-17a--la-recette-automatisée-partie-api) et [32](verification.md#32-lot-17b--qualité-du-code-et-ci-reproductible).

## 1. Les quatre tâches

Les quatre tâches sont indépendantes et tournent sur `ubuntu-24.04` (et non `ubuntu-latest`, pour qu'une mise à jour de GitHub ne change pas le résultat sans qu'on le voie).

| Tâche | Ce qu'elle fait |
|---|---|
| `backend` | Démarre SQL Server 2025 dans un conteneur, reconstruit la base `TraceabilityTest` avec les scripts SQL, rejoue les tests des procédures, crée le compte limité de l'API et l'audit en les contrôlant, puis compile le C#, vérifie son format et lance les tests. |
| `frontend` | Node 22 : `npm ci`, lint, build et tests de l'interface. |
| `docker` | Construit l'image de l'API avec le `Dockerfile` (lot 8, voir [historique.md](historique.md)). Elle ne la lance pas, ne l'envoie dans aucun registre et n'utilise aucun secret. |
| `stack` | Démarre la pile Docker Compose avec des mots de passe jetables, puis rejoue 20 scénarios de la recette avec de vrais jetons de Keycloak. |

## 2. La tâche `backend`, étape par étape

1. **SQL Server** : le conteneur est fixé par tag et par empreinte, comme dans `compose.yaml`. La tâche installe `sqlcmd` (trois essais) et attend que le serveur réponde (60 secondes au plus).
2. **Construction de la base** : les scripts `001`, `002`, `004`, `005`, `011` et `017` sont lancés sur `TraceabilityTest`. Chacun passe par une copie temporaire où seule la ligne `:setvar DbName` change : les fichiers du dépôt ne sont pas modifiés, et la tâche échoue si la ligne n'a pas été remplacée.
3. **Tests des procédures** : `006` et `012` sont lancés avec `sqlcmd -b`. Un test en échec déclenche une erreur, ce qui met la CI au rouge. Les tests « à vérifier à l'œil » ne sont contrôlés que pour leur forme, pas pour leur contenu.
4. **Compte limité (lot 16a)** : un mot de passe aléatoire est tiré pour l'exécution et masqué dans les journaux ; `023` et `024` créent le login et l'utilisateur de l'API, puis `025` contrôle ses droits.
5. **Audit (lot 16b)** : `026` crée l'audit et `028` contrôle que les 11 actes y sont enregistrés. En CI, `028` supprime l'audit à la fin, pour que les tests qui suivent ne le remplissent pas.
6. **Compilation et tests** : la compilation (les avertissements sont bloquants, voir la section 5), la vérification du format C# (`dotnet format --verify-no-changes`), puis `dotnet test` sur les trois projets de test, un après l'autre. Un tableau de couverture du C# s'affiche dans le résumé de la tâche (sans seuil).

Les tests d'intégration se connectent à la base de deux façons : l'API sous test utilise le compte limité `traceability_api` (`ConnectionStrings__Test`), et les accès SQL directs des tests (nettoyage, vérifications) utilisent `sa` (`ConnectionStrings__TestAdmin`). Sur la machine de développement, tout passe par l'authentification Windows : `TestAdmin` n'est pas définie et retombe sur `Test`. Le code C# ne change pas.

Les échecs de `025` et de `028` doivent mettre la CI au rouge ; cela n'a pas été provoqué en CI (voir [verification.md](verification.md), sections [29.3](verification.md#293-ce-qui-nest-pas-essayé) et [30.3](verification.md#303-ce-qui-nest-pas-essayé)).

## 3. La tâche `stack`

1. Un fichier `.env` est écrit avec quatre mots de passe jetables (`MSSQL_SA_PASSWORD`, `API_DB_PASSWORD`, `KC_BOOTSTRAP_ADMIN_PASSWORD`, `DEMO_USER_PASSWORD`), tirés à chaque exécution et masqués dans les journaux. Aucun secret n'est à créer.
2. SQL Server démarre seul, et la tâche attend qu'il soit « healthy » ; même précaution que sur un poste de développement.
3. `docker compose up -d --build` démarre le reste de la pile.
4. Le compte `norole-test` (sans rôle, pour voir le refus 403) est créé avec `kcadm.sh` : la démonstration garde un compte par rôle.
5. Un contrôle vérifie que `.env` ne part pas dans les contextes de construction des images.
6. Les 20 tests de `tests/Traceability.StackTests` sont joués contre `http://localhost:8081`.
7. L'étape « Check that no stack test was skipped » fait échouer la tâche si un de ces tests est ignoré ou si aucun n'est joué.
8. En cas d'échec, les journaux des conteneurs sont affichés.

Sans les variables `STACK_*`, ces tests s'ignorent : `dotnet test Traceability.slnx` reste utilisable sur un poste sans pile. Décision et constat : [ADR 0022](adr/0022-recette-automatisee.md) et [verification.md](verification.md), section [31](verification.md#31-lot-17a--la-recette-automatisée-partie-api).

## 4. Secrets et mots de passe

- **`MSSQL_SA_PASSWORD`** est le seul secret à créer : un secret de dépôt (réglages de GitHub, Secrets and variables, Actions). C'est le mot de passe du compte `sa` du conteneur de la tâche `backend`. Il doit respecter la politique de mot de passe de SQL Server et il n'est jamais écrit dans le dépôt.
- **Côté Dependabot** : d'après la documentation de GitHub, les secrets d'Actions ne sont pas transmis aux exécutions lancées par Dependabot. Le même secret doit donc aussi être créé dans Secrets and variables, Dependabot ; sinon `backend` est rouge sur ses pull requests.
- Tous les autres mots de passe de la CI sont jetables : tirés à chaque exécution, masqués dans les journaux, jamais stockés.
- `SQLCMDPASSWORD` n'est défini que sur les étapes qui appellent `sqlcmd`, et le mot de passe n'apparaît donc sur aucune ligne de commande.
- Le workflow n'a que le droit de lire le dépôt (`contents: read`), et les actions de GitHub sont fixées par empreinte de commit (la version est notée en commentaire).

## 5. Qualité du code et compilations reproductibles (lot 17b)

- **Analyse du code** : `Directory.Build.props` et `.editorconfig`, à la racine, règlent l'analyse du code. Sous `CI=true` (GitHub le définit), un avertissement du compilateur fait échouer la compilation, sauf les avertissements d'audit NuGet (`NU1901` à `NU1904`) : la base d'avis change sans qu'un fichier du dépôt change, et Dependabot les suit. Sur un poste de développement, ce sont de simples avertissements.
- **Paquets verrouillés** : chaque projet a un `packages.lock.json`. En CI et dans le `Dockerfile`, la restauration est verrouillée et échoue (`NU1004`) si un fichier n'est plus cohérent avec son projet. Sur le poste, un `dotnet restore` ordinaire réécrit le fichier : la modification se commite avec le changement de version.
- **Couverture** : le tableau du résumé de `backend` est informatif, sans seuil.

Décision et constat : [ADR 0023](adr/0023-qualite-du-code-et-ci-reproductible.md) et [verification.md](verification.md), section [32](verification.md#32-lot-17b--qualité-du-code-et-ci-reproductible).

## 6. Protection de `main`

Le ruleset `protect-main` impose une pull request et la réussite des quatre vérifications (`backend`, `frontend`, `docker` et `stack`) pour fusionner dans `main`. `docker` en fait partie depuis le lot 9, `stack` depuis le lot 17a. C'est un réglage de GitHub, hors du dépôt : le fichier `ci.yml` ne le contient pas. Décision : [ADR 0010](adr/0010-protection-de-main-par-ruleset.md). Le badge sous le titre du [README](../README.md) affiche l'état du dernier run de `main`.

## 7. Chaîne d'approvisionnement (lot 15)

- **Images fixées** : le `Dockerfile`, `web/Dockerfile`, `compose.yaml` et le conteneur SQL Server de `ci.yml` désignent leurs images par tag précis et par empreinte (`tag@sha256:...`). Un changement d'image ne peut donc venir que d'une modification visible dans le dépôt.
- **Dependabot** (`.github/dependabot.yml`) : une pull request par dépendance périmée, une fois par semaine, 3 ouvertes au plus par bloc. Rien n'est fusionné automatiquement : chaque pull request est lue et fusionnée à la main.

| Écosystème | Dossiers | Délai avant de proposer une nouvelle version |
|---|---|---|
| NuGet | `/src/*`, `/tests/*` | 7 jours |
| npm | `/web` | 7 jours |
| Docker | `/`, `/web` | 7 jours |
| Docker Compose | `/` | 7 jours |
| Actions GitHub | `/` | aucun |

Dependabot signale qu'il ne peut pas appliquer ce délai aux images de `mcr.microsoft.com` et de `quay.io`.

- **Licence et sécurité** : `LICENSE` (MIT) et `SECURITY.md` sont à la racine.
- **Hors du dépôt** : CodeQL, les alertes et les mises à jour de sécurité de Dependabot, et la double authentification du compte sont des réglages de GitHub. Décision et constat : [ADR 0019](adr/0019-chaine-d-approvisionnement.md) et [verification.md](verification.md), section [28](verification.md#28-lot-15--hygiène-du-dépôt-et-de-la-chaîne-dapprovisionnement).

## 8. Mises à jour de Dependabot fusionnées

| Date | Pull request | Mise à jour |
|---|---|---|
| 2026-11-27 | #42 | `node` 22.23.5-slim → 26.13.0-slim (`web/Dockerfile`) |
| 2026-11-27 | #43 | Keycloak 26.6.2 → 26.8.2-3 (`compose.yaml`) |
| 2026-11-27 | #44 | `oxlint` 1.89.0 → 1.94.0 |
| 2026-11-27 | #45 | `vitest` 5.0.5 → 5.1.1 |
| 2026-11-27 | #46 | `jsdom` 29.1.1 → 31.0.1 |
| 2026-11-27 | #47 | `Microsoft.AspNetCore.Authentication.JwtBearer` 10.0.13 → 10.0.15 |
| 2026-11-27 | #48 | `Microsoft.AspNetCore.OpenApi` 10.0.13 → 10.0.15 |
| 2026-11-27 | #49 | `Microsoft.Data.SqlClient` 7.1.1 → 7.1.2 |
| 2026-12-01 | #56 | `react-router` 7.18.4 → 7.18.5 |

Keycloak 26.8.2-3 est la version que lance `compose.yaml` ; c'est aussi celle de la commande `docker run` de [Démarrage](demarrage.md#24-keycloak-dans-docker).

## 9. Voir et rejouer

- Les exécutions sont dans l'onglet Actions de GitHub.
- Pour rejouer : « Re-run all jobs » dans une exécution, ou un nouveau push.
