# traceability-api-dotnet

[![CI](https://github.com/MBakkar2705/traceability-api-dotnet/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/MBakkar2705/traceability-api-dotnet/actions/workflows/ci.yml)

API ASP.NET Core et SQL Server de traçabilité (projet d'apprentissage).

Elle suit le parcours de lots de tomates, de la ferme à l'expédition : fermes, stations, lots et mouvements.

Ce projet est réalisé avec l'assistance de Claude (Anthropic), sous ma supervision.

## Ce que fait le système

- **Un lot de tomates** passe d'une étape à l'autre (`RECEIVED`, `SORTED`, `PACKED`, `SHIPPED`). Chaque étape est un mouvement.
- **13 routes** pour lire et écrire les fermes, les stations, les lots et les mouvements.
- **4 rôles** (Keycloak) : `reader` lit, `writer` lit et saisit, `supervisor` lit et corrige, `auditor` lit et voit le nom des auteurs.
- **12 règles métier** (ordre des étapes, quantité qui ne monte pas, heure cohérente, etc.), appliquées par des procédures stockées SQL Server : [docs/fonctionnel.md](docs/fonctionnel.md).
- **Un journal qui ne se modifie jamais** : un mouvement ne se change pas, il se corrige par une ligne de plus. Le compte SQL de l'API n'a pas le droit de modifier le journal, et un audit enregistre les actes de l'administrateur du serveur.

## Architecture

```mermaid
flowchart LR
    U[Navigateur] -->|5173| W[Interface web<br/>React, TypeScript, Vite]
    U -->|8180 : connexion| K[Keycloak<br/>comptes, rôles, jetons]
    W -->|8081 : jeton| A[API ASP.NET Core]
    A -->|vérifie les jetons| K
    A -->|compte limité, procédures stockées| S[(SQL Server<br/>schéma trace, audit)]
```

Les nombres du schéma sont les ports de la pile Docker Compose, sur la machine qui la lance. Technologies : ASP.NET Core (.NET 10), ADO.NET, SQL Server 2025 (procédures stockées T-SQL), Keycloak, React, Docker Compose et GitHub Actions.

## Démarrage rapide

Seul Docker est nécessaire (Docker Desktop sous Windows). C'est une **démonstration locale, pas un modèle de production**.

1. Depuis la racine du dépôt, copier le modèle : `Copy-Item .env.example .env` (PowerShell) ou `cp .env.example .env` (Linux, macOS). Le fichier `.env` est ignoré par git.
2. Remplir les quatre mots de passe de `.env` : `MSSQL_SA_PASSWORD` (12 caractères au moins, avec majuscules, minuscules et chiffres, sans symbole), `API_DB_PASSWORD` (12 caractères au moins, ne commence pas par `$`, lettres et chiffres de préférence), `KC_BOOTSTRAP_ADMIN_PASSWORD` et `DEMO_USER_PASSWORD`. Aucun mot de passe ne s'écrit dans `.env.example`.
3. Lancer : `docker compose up -d`. Le premier lancement dure plusieurs minutes. La pile est prête quand `api` et `web` sont `Up` et que `db-init` et `keycloak-init` sont `Exited (0)` (`docker compose ps -a`).
4. Ouvrir `http://localhost:5173` et se connecter avec `reader-test`, `writer-test`, `supervisor-test` ou `auditor-test` et le mot de passe `DEMO_USER_PASSWORD`. Vingt lots de démonstration sont déjà là.
5. Tout effacer : `docker compose down` (la base, les comptes et ce qui a été saisi disparaissent).

Essayée sous Windows avec Docker Desktop ; la CI la démarre aussi sous Linux. Les adresses, l'audit, le chemin « à la main » (scripts SQL, API, interface) et les incidents connus : [docs/demarrage.md](docs/demarrage.md).

## Ce qui est démontré

Chiffres relevés dans la CI au 2 décembre 2026 :

- **375 tests C#** : 118 tests unitaires et 257 tests d'intégration, joués sur une vraie base SQL Server.
- **150 tests des procédures stockées** (script `006`) : 142 vérifiés par le script, 8 relus à l'œil.
- **339 tests de l'interface** (Vitest).
- **20 tests de la pile** : ils rejouent 20 scénarios de recette avec de vrais jetons de Keycloak.
- **138 scénarios de recette** ([docs/recette.md](docs/recette.md)) : la CI en rejoue 20, les 118 autres sont joués à la main.

**Intégration continue** (`.github/workflows/ci.yml`) : elle tourne à chaque push et à chaque pull request. Quatre tâches, toutes exigées pour fusionner dans `main` :

- `backend` : SQL Server en conteneur, scripts de tests des procédures, compilation (un avertissement fait échouer la CI), format du code, tests C# et tableau de couverture ;
- `frontend` : lint, compilation et tests de l'interface ;
- `docker` : construction de l'image de l'API ;
- `stack` : démarrage de la pile Docker Compose et 20 scénarios avec de vrais jetons.

Chaîne d'approvisionnement : images Docker fixées par empreinte, restauration NuGet verrouillée, Dependabot et CodeQL. Détail : [docs/ci.md](docs/ci.md).

Comment le projet a été construit, étape par étape : [docs/historique.md](docs/historique.md).

## Limites connues

Ce que le projet ne prouve pas, par thème. Le détail de chaque point, lot par lot, est dans les sections « Ce qui n'est pas essayé » de [docs/verification.md](docs/verification.md).

- **Périmètre** : le scénario est simplifié et inventé. Le projet donne une base de travail, pas une expérience de production.
- **Pile de démonstration** : locale, en HTTP, avec Keycloak en mode développement et sans volume (`docker compose down` efface tout). Essayée sous Windows et, en CI, sous Linux (AMD64) ; non essayée sur un Mac à puce Apple.
- **Administrateur de la base** : le compte `sa` n'est pas limité par les droits. L'audit SQL Server trace ses actes, mais dans la démonstration le fichier d'audit est dans le même conteneur. En production, il serait écrit hors de portée de l'administrateur et lu par un compte d'auditeur.
- **Identité** : les jetons sont essayés avec Keycloak en mode développement ; ni mode de production, ni HTTPS, ni révocation de jeton. Le message au destinataire d'un lot expédié n'est ni enregistré ni envoyé.
- **Tests et recette** : 118 scénarios de recette sur 138 sont joués à la main, pas par la CI. Les tests automatiques de l'interface tournent dans un navigateur simulé ; aucun ne pilote un vrai navigateur (l'interface a été essayée à la main dans Edge et Chrome). La couverture de code ne mesure que le C#.
- **Volumétrie** : les mesures portent sur un million de lots inventés et une seule machine.

## Hors périmètre et pistes d'évolution

### Hors périmètre

Ce sont des choses qui se font en entreprise, mais elles sont hors périmètre de ce projet d'apprentissage :

- l'interfaçage avec un ERP, un DataWarehouse et des outils BI ;
- la livraison et le déploiement continus (le « CD » de CI/CD) et la mise en production ;
- le support applicatif de niveau 2 ;
- la découpe ou la fusion de lots.

### Pistes d'évolution

Des intentions, pas des promesses. Détail : [docs/pistes.md](docs/pistes.md).

- **Métier** : les retours de marchandise, l'archivage ou la purge des anciennes données, des données et écrans de contrôle qualité.
- **Performance** : un index sur le statut des lots, une pagination par clé (elle changerait le contrat de l'API et de l'interface).
- **Tests** : des tests d'interface avec un vrai navigateur et un essai sur téléphone ; les 118 scénarios de recette restants.
- **Données saisies** : les espaces au début ou à la fin des textes ne sont pas retirés (décision du lot 12b) ; les anciennes données hors ordre.
- **Versions et plateformes** : React Router 8, l'écart de Node entre la CI et l'image `web`, la pile de démonstration sur un Mac à puce Apple.
- **Journal et santé de l'API** : un appel annulé par le navigateur est écrit comme une erreur grave ; pas de point de santé.

## Documentation

- [Documentation fonctionnelle](docs/fonctionnel.md) : ce qu'on trace et les règles métier.
- [API et interface web](docs/api.md) : les 13 routes, les rôles, les réponses, les erreurs et l'interface.
- [Modèle de données](docs/modele-de-donnees.md) : tables, colonnes et contraintes.
- [Contrat des procédures](docs/procedures.md) : paramètres, contrôles et erreurs des 13 procédures.
- [Scripts SQL](database/README.md) : le rôle de chaque script du dossier `database/`.
- [Vérification](docs/verification.md) : ce qui a été exécuté et observé, et ce qui ne l'est pas encore.
- [Cahier de recette](docs/recette.md) : les scénarios rejouables sur la base `TraceabilityAcceptance`, avec les outils PowerShell de [docs/recette-outils.ps1](docs/recette-outils.ps1).
- [Mesures](docs/mesures.md) : hypothèses, mesures avant et après chaque index, décisions.
- [Glossaire](docs/glossaire.md) : les termes techniques expliqués simplement.
- [Démarrage](docs/demarrage.md) : les adresses, l'audit, le chemin « à la main » et les incidents connus.
- [Intégration continue](docs/ci.md) : les quatre tâches, les secrets, Dependabot et CodeQL.
- [Index des ADR](docs/adr/README.md) : les décisions de conception.
- [Historique](docs/historique.md) : comment le projet a été construit, lot par lot.
- [Pistes d'évolution](docs/pistes.md) : ce qui pourrait venir ensuite.
- [Politique de sécurité](SECURITY.md) : comment signaler une faille. Licence : [MIT](LICENSE).
