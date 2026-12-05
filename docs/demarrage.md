# Démarrage

Deux façons de lancer le projet, décrites pour Windows et PowerShell :

- **La démonstration en une commande** : Docker seul, rien d'autre à installer.
- **Le poste de développement** : SQL Server, .NET et Node.js installés sur la machine, Keycloak dans Docker. C'est le montage dans lequel le projet a été construit.

Les deux publient Keycloak sur le port 8180 : n'en lancer qu'un à la fois.

## 1. Démonstration en une commande : Docker Compose (lot 14)

Seul Docker est nécessaire (Docker Desktop sous Windows) : ni .NET, ni Node, ni SQL Server, ni Keycloak à installer sur la machine.

Cette pile est une démonstration locale, pas un modèle de production : l'API se connecte à SQL Server avec un compte limité, `traceability_api` (lot 16a : il exécute les procédures et n'a aucun droit direct sur les tables ; `sa` ne sert qu'à `db-init`), elle tourne en `Development`, l'interface avec le serveur de développement de Vite, Keycloak en `start-dev`, la base n'a pas de volume, tout est en HTTP. L'audit SQL Server (lot 16b) y enregistre les actes de `sa`.

1. **Copier le modèle de configuration**, depuis la racine du dépôt : `Copy-Item .env.example .env` (PowerShell) ou `cp .env.example .env` (Linux, macOS). Le fichier `.env` est ignoré par git.
2. **Remplir les quatre variables de `.env`** :
   - `MSSQL_SA_PASSWORD` : mot de passe du compte `sa` de SQL Server (12 caractères au moins, avec des majuscules, des minuscules et des chiffres, sans symbole) ;
   - `API_DB_PASSWORD` : mot de passe du compte `traceability_api` (12 caractères au moins, qui ne commence pas par `$` ; des lettres et des chiffres de préférence, les autres caractères n'ont pas été essayés) ;
   - `KC_BOOTSTRAP_ADMIN_PASSWORD` : compte `admin` de la console de Keycloak ;
   - `DEMO_USER_PASSWORD` : mot de passe commun des quatre comptes de démonstration.

   Si `.env` existe déjà, y ajouter `API_DB_PASSWORD` : `docker compose` refuse de démarrer sans elle. Un mot de passe ne se met jamais dans `.env.example`, dans un message ni dans un commit.
3. **Lancer la pile** : `docker compose up -d`. Le premier lancement construit les images de l'API et de l'interface, puis attend Keycloak : environ 6 minutes de construction et 1 minute et demie à 3 minutes d'attente de Keycloak lors des essais sous Windows avec Docker Desktop. Les lancements suivants attendent environ 3 minutes, le temps que les comptes soient revérifiés. `docker compose ps -a` montre l'avancement : la pile est prête quand `api` et `web` sont `Up` et que `db-init` et `keycloak-init` sont `Exited (0)`.
4. **Ouvrir** `http://localhost:5173` et se connecter avec `reader-test`, `writer-test`, `supervisor-test` ou `auditor-test` et le mot de passe `DEMO_USER_PASSWORD`. Les 20 lots de démonstration sont déjà là, dont certains corrigés.
5. **Tout effacer** : `docker compose down`. Il n'y a pas de volume : la base, les comptes et ce qui a été saisi disparaissent, et le lancement suivant repart des 20 lots.
6. **Lire l'audit** (lot 16b) :

   ```powershell
   docker compose run --rm --no-deps --entrypoint /bin/bash db-init -c "/opt/mssql-tools18/bin/sqlcmd -C -S sql,1433 -U sa -b -W -i /database/027_read_audit.sql"
   ```

   L'audit est créé par `db-init` après les données de démonstration : il ne montre que ce qui se passe ensuite. Son fichier est dans le conteneur `sql`, donc `docker compose down` l'efface aussi ; en production, il est écrit hors de portée de l'administrateur de la base, et sa lecture est confiée à un compte d'auditeur.

| Quoi | Adresse | Compte |
|---|---|---|
| Interface web | `http://localhost:5173` | les quatre comptes de démonstration |
| API | `http://localhost:8081` | un jeton de Keycloak |
| Console de Keycloak | `http://localhost:8180` | `admin` |
| SQL Server | `localhost,14330` | `sa` (administrateur ; l'API utilise `traceability_api`) |

L'API est publiée sur le port 8081 et non 8080, souvent déjà pris (lors des essais, par un serveur Apache). Tous les ports sont liés à `127.0.0.1` : rien n'est joignable depuis un autre ordinateur. Les quatre comptes gardent les noms utilisés par les outils de la recette ([recette-outils.ps1](recette-outils.ps1)). Ce qui est essayé et ce qui ne l'est pas : [verification.md](verification.md), section [27](verification.md#27-lot-14--la-pile-de-démonstration-docker-compose). Depuis le lot 17a, la CI démarre cette même pile sur un runner Linux (`ubuntu-24.04`, AMD64) avec des mots de passe jetables (section 31).

## 2. Poste de développement : sans conteneur pour l'application

### 2.1 Prérequis

- **SQL Server 2025** et **SQL Server Management Studio (SSMS)**, sur l'instance locale `localhost`, avec l'authentification Windows.
- **SDK .NET 10** : `global.json` (racine) le fixe à la version 10.0.100, avec le passage automatique à un SDK 10 plus récent.
- **Node.js 22** et npm (v22.23.4 et npm 10.9.9 observés).
- **Docker Desktop**, pour Keycloak.
- **PowerShell**. Toutes les commandes se lancent depuis la racine du dépôt, sauf mention contraire.

### 2.2 Les trois bases

| Base | Sert à |
|---|---|
| `TraceabilityDev` | le développement et l'exploration ; c'est la base de l'API par défaut |
| `TraceabilityTest` | les tests automatiques (`dotnet test`) et les scripts de contrôle `006` et `012` ; **les tests d'intégration en vident les 7 tables à chaque exécution** |
| `TraceabilityAcceptance` | les essais à la main du [cahier de recette](recette.md) (lot 13a) |

### 2.3 Construire une base, dans SSMS

1. Se connecter à `localhost` avec l'authentification Windows. « Certificat de serveur de confiance » est coché : acceptable seulement en local, jamais pour un serveur distant.
2. Activer le **mode SQLCMD** dans chaque fenêtre de requête : menu Requête > Mode SQLCMD. C'est une bascule propre à chaque fenêtre : si le mode est déjà actif, ne pas cliquer (cela le désactiverait). Sans ce mode, le nom de la base n'est pas remplacé : le script affiche des erreurs ou est arrêté par sa garde, sans rien créer.
3. Choisir la base : en haut de chaque script, la ligne `:setvar DbName ...` donne le nom (`TraceabilityDev` par défaut). Pour la base de test, la remplacer par `TraceabilityTest` ; pour la base de recette, par `TraceabilityAcceptance` ; dans les deux cas sans enregistrer le changement. Le script de remise à zéro (`900`) n'accepte que ces trois noms.
4. Exécuter dans l'ordre, depuis le dossier `database/` :
   - `001_create_database.sql` : crée la base (rejouable) ;
   - `002_create_schema_and_tables.sql` : crée le schéma `trace` et les 7 tables (non rejouable : il échoue si elles existent déjà) ;
   - `003_check_schema.sql` : contrôle facultatif de la structure (rejouable sur une base vide) ;
   - `004_create_reference_procedures.sql`, `005_create_batch_procedures.sql`, `011_create_list_procedures.sql` : les procédures (`CREATE OR ALTER`, donc rejouables) ;
   - `017_optimize_list_batches.sql` : l'index `IX_Batch_FarmId` et la version optimisée de `ListBatches`.
5. Pour la base de test seulement : `006_check_procedures.sql` et `012_check_list_procedures.sql`, les scripts de tests des procédures (le mode SQLCMD n'est pas nécessaire).
6. Pour repartir de zéro : `900_reset_dev_database.sql` supprime la base indiquée par `:setvar DbName`. Il est verrouillé : il ne fait rien tant que `@confirm` n'est pas changé en `YES` (ne pas enregistrer ce changement). Puis rejouer les scripts de l'étape 4.

Si SSMS souligne en rouge des procédures « introuvables » alors qu'elles existent, actualiser le cache de l'IntelliSense (Ctrl+Maj+R). Le rôle de chaque script du dossier `database/` est décrit dans le [catalogue des scripts SQL](../database/README.md).

### 2.4 Keycloak, dans Docker

Docker Desktop démarré, depuis la racine du dépôt. Le mot de passe de l'administrateur est saisi masqué :

```powershell
docker pull quay.io/keycloak/keycloak:26.8.2-3
$env:KC_BOOTSTRAP_ADMIN_PASSWORD = [Net.NetworkCredential]::new('', (Read-Host 'Mot de passe admin Keycloak' -AsSecureString)).Password
docker run -d --name traceability-keycloak -p 127.0.0.1:8180:8080 -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD -v "${PWD}\identity\traceability-realm.json:/opt/keycloak/data/import/traceability-realm.json:ro" quay.io/keycloak/keycloak:26.8.2-3 start-dev --import-realm
```

Attendre environ 2 minutes : `docker logs traceability-keycloak` doit contenir `Realm 'traceability' imported` et `started in`.

Le fichier `identity/traceability-realm.json` décrit le realm `traceability`, les rôles `reader`, `writer`, `supervisor` et `auditor`, le client d'essai `traceability-trial` et le client `traceability-web` de l'interface. Il ne contient aucun utilisateur ni mot de passe, et un realm déjà importé n'est pas réimporté.

Créer les comptes à la main dans la console, `http://localhost:8180/admin` (compte `admin`, realm `traceability`) : Users > Create new user, avec adresse, prénom et nom renseignés et aucune action requise ; onglet Credentials : un mot de passe, avec Temporary sur Off ; onglet Role mapping : le rôle du compte.

| Compte | Rôle |
|---|---|
| `reader-test` | `reader` |
| `writer-test` | `writer` |
| `supervisor-test` | `supervisor` |
| `auditor-test` | `auditor` |
| `norole-test` | aucun (pour voir le refus 403) |

Les mots de passe se saisissent dans la console et ne s'écrivent dans aucun fichier. Pour supprimer Keycloak : `docker rm -f traceability-keycloak`.

### 2.5 Certificat HTTPS et variables d'environnement

Une seule fois, dans PowerShell :

```powershell
dotnet dev-certs https --trust

[Environment]::SetEnvironmentVariable("ConnectionStrings__Default", "Server=localhost;Database=TraceabilityDev;Integrated Security=True;TrustServerCertificate=True", "User")
[Environment]::SetEnvironmentVariable("ConnectionStrings__Test", "Server=localhost;Database=TraceabilityTest;Integrated Security=True;TrustServerCertificate=True", "User")
```

Windows affiche une fenêtre de confirmation pour le certificat : il s'agit du certificat de développement créé par .NET pour `localhost`. Les variables sont au niveau du compte Windows et ne contiennent aucun mot de passe (authentification Windows). `TrustServerCertificate=True` est nécessaire en local : sans lui, la connexion depuis .NET échoue avec une erreur de chaîne de certificats. Comme dans SSMS, il est acceptable seulement en local, jamais pour un serveur distant.

Un programme déjà ouvert ne voit pas une variable créée après son démarrage : rouvrir VS Code ou ouvrir une nouvelle fenêtre PowerShell.

Pour les essais du cahier de recette, une troisième variable se crée de la même façon, `ConnectionStrings__Acceptance`, avec `Database=TraceabilityAcceptance`. L'API ne la lit pas directement : on la copie dans `ConnectionStrings__Default` dans la fenêtre qui lance l'API ([recette.md](recette.md), section 3).

### 2.6 Lancer l'API

Dans une fenêtre PowerShell, avec Keycloak démarré :

```powershell
$env:Authentication__Authority = "http://localhost:8180/realms/traceability"
$env:Authentication__Audience = "traceability-api"
dotnet run --project src/Traceability.Api --launch-profile https
```

L'API écoute sur `https://localhost:7080` et lit `ConnectionStrings__Default`. Ces deux variables `Authentication__` ne se mettent jamais dans un fichier du dépôt. Sans jeton valide de Keycloak, l'API répond 401 (403 si le rôle ne suffit pas). Ouvrir ensuite `https://localhost:7080/swagger` à la main : `dotnet run` n'ouvre pas le navigateur. Arrêt : Ctrl+C.

### 2.7 Lancer l'interface web

Dans une autre fenêtre, depuis le dossier `web/`, l'API et Keycloak étant démarrés :

```powershell
npm install    # une seule fois
npm run dev
```

Vite écoute sur `http://localhost:5173/`. Le port est fixé : s'il est pris, le serveur s'arrête avec une erreur au lieu de changer de port, ce qui ferait échouer le CORS ([ADR 0007](adr/0007-cors-dans-l-api.md)). L'API n'accepte l'interface qu'en développement (environnement `Development`, ce que donne le profil `https`). Se connecter avec l'un des comptes créés en 2.4.

L'interface appelle l'API sur `https://localhost:7080` ; la variable `VITE_API_URL` remplace cette adresse. La connexion lit `VITE_AUTH_AUTHORITY` (par défaut `http://localhost:8180/realms/traceability`) et `VITE_AUTH_CLIENT_ID` (par défaut `traceability-web`). Aucun fichier `.env` n'est fourni pour l'interface, et aucune de ces valeurs n'est un secret.

### 2.8 Les tests

- **Tout le C#** : `dotnet test Traceability.slnx`, ou un projet à la fois (`tests/Traceability.UnitTests`, sans base ; `tests/Traceability.IntegrationTests`, sur `TraceabilityTest`, avec `ConnectionStrings__Test`). Les tests remplacent l'authentification par un faux schéma : ils n'ont pas besoin de Keycloak. Les tests de la pile (`tests/Traceability.StackTests`) sont ignorés sans la pile de démonstration.
- **L'interface**, dans `web/` : `npm test`, `npm run lint` et `npm run build`, sans API, sans Keycloak ni base.
- **Arrêter l'API** (Ctrl+C) avant `dotnet test`, qui doit pouvoir recompiler.

## 3. Pour aller plus loin

- Les essais à la main : [recette.md](recette.md) et ses outils [recette-outils.ps1](recette-outils.ps1).
- Ce qui a été exécuté et observé : [verification.md](verification.md).
- La CI et ses contrôles : [ci.md](ci.md).
- Les décisions de conception : [adr/README.md](adr/README.md).
