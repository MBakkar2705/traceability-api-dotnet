# CLAUDE.md — traceability-api-dotnet

## Projet
API ASP.NET Core + SQL Server de traçabilité (fermes, lots, stations, mouvements).
Projet d'apprentissage : scénario simplifié et inventé.
Il donne une base, pas de l'expérience. Le README dit ce que le projet ne prouve pas.

## Façon de travailler
- Claude écrit le code et la doc, seulement après un plan détaillé approuvé par Mohamed.
- Claude n'écrit que les fichiers du plan, montre le diff et explique en mots simples.
- Étape d'explication avant chaque commit : Claude explique, pose 2-3 questions,
  Mohamed répond avec ses propres mots.
- Mohamed lance les scripts SQL (SSMS) et les tests, relit, valide et commit.
- Un lot = une branche = une PR. Une seule étape à la fois, commandes PowerShell précises.
- Le cahier de recette (`docs/recette.md`) suit l'application : toute évolution fonctionnelle (nouvelle règle, règle modifiée, route, rôle) y ajoute ou y change des scénarios dans le même lot, et Claude le rappelle au plan de chaque lot.
- `SECURITY.md` renvoie au README pour les limites de la pile : quand un lot change ces limites, Claude vérifie que les deux restent cohérents (vérifié aux lots 16a et 16b).

## Commandes
Depuis la racine du dépôt, dans PowerShell (la solution est `Traceability.slnx`) :
- SDK .NET : fixé à la version 10 par `global.json` (racine). La CI et le PC utilisent donc le même SDK, même si un SDK 11 est installé.
- Compiler : `dotnet build Traceability.slnx`
- Tests unitaires, sans base : `dotnet test tests/Traceability.UnitTests`
- Tests d'intégration : `dotnet test tests/Traceability.IntegrationTests`. Attention : au début de chaque exécution, ils vident les 7 tables de `TraceabilityTest` (7 `DELETE` sans `WHERE`, précédés d'un contrôle du nom de la base). Ils lisent `ConnectionStrings__Test` (l'API sous test) et, pour leurs accès SQL directs de préparation et de nettoyage, `ConnectionStrings__TestAdmin` : facultative, sans elle ils utilisent `Test` (cas du poste local, authentification Windows). En CI (lot 16a), `Test` est le compte limité `traceability_api` et `TestAdmin` est `sa`.
- Tous les tests : `dotnet test Traceability.slnx` (375 tests au lot 12c)
- Lancer l'API : `dotnet run --project src/Traceability.Api --launch-profile https`, puis ouvrir `https://localhost:7080/swagger` à la main (`dotnet run` n'ouvre pas le navigateur). Elle lit `ConnectionStrings__Default` et, depuis le lot 10b, `Authentication__Authority` et `Authentication__Audience` (voir Keycloak plus bas) : sans jeton valide de Keycloak, elle répond 401 (403 si le rôle ne suffit pas). Arrêt : Ctrl+C.
- Certificat de développement HTTPS, une fois, lancé par Mohamed : `dotnet dev-certs https --trust`.
- Variables d'environnement, définies par Mohamed au niveau de son compte Windows : `ConnectionStrings__Default` (base `TraceabilityDev`) et `ConnectionStrings__Test` (base `TraceabilityTest`). Authentification Windows, aucun mot de passe. Avec .NET, `TrustServerCertificate=True` est nécessaire en local (le certificat de SQL Server n'est pas approuvé, observé le 2026-10-20) : jamais pour un serveur distant. Les valeurs ne sont écrites nulle part dans le dépôt. Un programme déjà ouvert ne voit pas une variable créée après son démarrage : rouvrir VS Code.
- Base de recette (lot 13a) : `TraceabilityAcceptance`, construite avec les mêmes scripts (le `:setvar DbName` est mis sur ce nom à l'écran, sans enregistrer ; `900` en accepte le nom). Variable d'environnement de Mohamed, `ConnectionStrings__Acceptance` (authentification Windows, aucun mot de passe), copiée dans `ConnectionStrings__Default` dans la fenêtre qui lance l'API ; les tests ne s'y connectent pas. Le cahier `docs/recette.md` et les outils `docs/recette-outils.ps1` se rejouent sur cette base ; aucun jeton n'est écrit ni affiché (voir Secrets).
- Interface web, dans `web/`, lancée par Mohamed (le texte affiché est en français) : `npm install` (une fois), `npm run dev` (serveur Vite sur `http://localhost:5173/`, port fixé ; il demande l'API lancée dans un autre terminal et, depuis le lot 10c, Keycloak pour la connexion), `npm run lint`, `npm run build` (vérifie les types, écrit `dist/`) et `npm test` (Vitest, 339 tests, sans API, sans Keycloak ni base). Aucun fichier `.env` n'est créé par Claude ; l'adresse de l'API est `https://localhost:7080`, ou `VITE_API_URL` ; la connexion lit `VITE_AUTH_AUTHORITY` et `VITE_AUTH_CLIENT_ID` (valeurs par défaut, sans secret).
- Arrêter l'API (Ctrl+C) avant `dotnet test`, qui doit pouvoir recompiler. Après avoir remis un fichier par copie (casse volontaire), mettre à jour sa date de modification, sinon `dotnet` peut ne pas recompiler (observé au lot 4a, et au lot 12b avec `cp -p`, qui garde l'ancienne date : utiliser une copie simple ou `touch`).
- CI : `.github/workflows/ci.yml`, lancée à chaque push et à chaque pull request (tâches `backend`, `frontend` et `docker` : `backend` rejoue aussi les scripts `006` et `012` et, depuis le lot 16a, `023` à `025` (login limité de l'API, mot de passe jeté à chaque exécution) et, depuis le lot 16b, la création de l'audit (`026`) et son contrôle (`028`), `docker` construit l'image de l'API sans la lancer). Pour la rejouer : onglet Actions de GitHub, « Re-run all jobs ». Une CI verte ne remplace pas les essais à la main décrits dans `docs/verification.md`.
- Chaîne d'approvisionnement (lot 15) : les images Docker (`Dockerfile`, `web/Dockerfile`, `compose.yaml` et le conteneur SQL Server de `ci.yml`) sont fixées par tag précis et empreinte ; Dependabot (`.github/dependabot.yml`) propose les mises à jour par pull request. La CI ne construit ni `compose.yaml` ni `web/Dockerfile` : avant de fusionner une pull request de Dependabot qui les touche, Mohamed lance `docker compose up -d --build` à la main (jusqu'au lot 17 ; sans `--build`, Compose peut réutiliser une image déjà construite). CodeQL (réglage par défaut) et les mises à jour de sécurité de Dependabot sont dans les réglages de GitHub. `LICENSE` (MIT) et `SECURITY.md` sont à la racine.
- Keycloak (lot 10a), lancé par Mohamed, en mode développement seulement : réglages dans `identity/traceability-realm.json`, console sur `http://localhost:8180/admin`, jeton demandé à `/realms/traceability/protocol/openid-connect/token`. Docker : image `quay.io/keycloak/keycloak:26.6.2`, conteneur `traceability-keycloak`, port publié sur `127.0.0.1:8180`. Windows : JDK 21 et Keycloak extraits dans `$HOME\tools`, `JAVA_HOME` posé seulement dans la fenêtre de Keycloak. Le client de l'interface, `traceability-web` (lot 10c), est dans le même fichier ; un Keycloak créé avant ne l'a pas. Les commandes complètes sont dans `docs/verification.md`, sections 18.5 et 20.5.
- Jetons et API (lot 10b), variables définies par Mohamed dans la fenêtre qui lance l'API, jamais dans un fichier du dépôt : `Authentication__Authority` = `http://localhost:8180/realms/traceability` et `Authentication__Audience` = `traceability-api`. Les tests remplacent l'authentification par un faux schéma et n'ont pas besoin de Keycloak. Depuis le lot 10c, l'interface web se connecte à Keycloak (client `traceability-web`, flux code d'autorisation avec PKCE, jeton gardé en mémoire) ; après un changement de Keycloak (base neuve), relancer l'API par précaution. Un realm Keycloak déjà importé n'est pas réimporté. Les commandes complètes sont dans `docs/verification.md`, section 19.5.
- Rôles : `reader` (lit), `writer` (lit et saisit des mouvements) et, depuis le lot 12a, `supervisor` (lit et corrige les mouvements, ne saisit pas), et, depuis le lot 12b, `auditor` (lit seulement, voit les noms des auteurs ; `reader` et `writer` reçoivent `authorName` à `null`) ; comptes d'essai `supervisor-test` et `auditor-test`. Le rôle est dans `identity/traceability-realm.json`, les comptes sont créés à la main dans Keycloak. Données de l'essai de l'interface : `database/901_trial_data_lot12a.sql` et, au lot 12b, `database/902_trial_data_lot12b.sql` (sur `TraceabilityTest` seulement, à recréer après chaque `dotnet test`). `supervisor` corrige aussi la fiche d'un lot depuis le lot 12b.
- Pile de démonstration (lot 14), lancée par Mohamed : `compose.yaml` à la racine ; `.env` (ignoré par git) se copie de `.env.example` et se remplit avec `MSSQL_SA_PASSWORD`, `API_DB_PASSWORD`, `KC_BOOTSTRAP_ADMIN_PASSWORD` et `DEMO_USER_PASSWORD`. `docker compose up -d` (le premier lancement dure plusieurs minutes), `docker compose ps -a`, `docker compose logs <service>`, `docker compose down` (efface la base, les comptes et ce qui a été saisi). Adresses : interface `http://localhost:5173`, API `http://localhost:8081`, Keycloak `http://localhost:8180`, SQL Server `localhost,14330`. Comptes : `reader-test`, `writer-test`, `supervisor-test` et `auditor-test`. Les scripts `docker/*.sh` restent en LF (`.gitattributes`). C'est une démonstration locale, pas un modèle de production. L'API s'y connecte avec le compte limité `traceability_api` (lot 16a) ; `sa` ne sert qu'à `db-init`. Le premier `docker compose up` complet après le démarrage de Docker Desktop a fait planter `sql` trois fois (cause inconnue ; la troisième après un `down` suivi de `up -d`) : `docker compose down`, `docker compose up -d sql` (attendre « healthy »), puis `docker compose up -d`. Depuis le lot 16b, `db-init` crée l'audit SQL Server (`026`) en dernier ; son fichier est dans le conteneur `sql` et disparaît avec `docker compose down`.
Scripts SQL numérotés dans `database/`, exécutés par Mohamed dans SSMS.

## Secrets
- Ne jamais lire, créer ni afficher : `.env`, `appsettings.*.json` locaux, user-secrets,
  chaînes de connexion avec identifiants.
- Connexion locale en authentification Windows (pas de mot de passe). La CI utilise l'authentification SQL (voir ci-dessous).
- La CI (`.github/workflows/ci.yml`) se connecte à SQL Server avec le secret de dépôt `MSSQL_SA_PASSWORD`. Claude ne lit, ne crée, ne modifie ni n'affiche jamais ce secret ni sa valeur : Mohamed le gère dans les réglages de GitHub. Il existe aussi comme secret de Dependabot (lot 15) : même règle.
- Keycloak : Claude ne lit, ne crée, ne modifie ni n'affiche jamais le mot de passe de l'administrateur ni ceux des comptes d'essai (`reader-test`, `writer-test`, `supervisor-test`, `auditor-test`, `norole-test`), et ne demande jamais à Mohamed de les écrire dans le chat ou dans un fichier : ils sont saisis masqués par Mohamed. Un jeton brut (`access_token`) ne s'affiche pas non plus : seul son contenu décodé (rôles, `iss`, `aud`, `exp`, et depuis le lot 11 `sub` et `preferred_username`, l'identifiant et le nom d'un compte d'essai) est relevé. Le fichier `identity/traceability-realm.json` ne contient aucun utilisateur ni mot de passe.
- Pile de démonstration : Claude ne lit, ne crée, ne modifie ni n'affiche jamais `.env` ni les mots de passe qu'il contient (`MSSQL_SA_PASSWORD`, `API_DB_PASSWORD`, `KC_BOOTSTRAP_ADMIN_PASSWORD`, `DEMO_USER_PASSWORD`). Il peut écrire `.env.example` (noms de variables, aucune valeur), versionné, avec l'accord de Mohamed.

## Vérité
- Ne jamais dire que ça marche sans l'avoir exécuté et observé.
- L'avancement (« Prévu », « Prouvé », « Terminé ») vit dans le README et dans `docs/verification.md` ; celui des scénarios de recette, dans `docs/recette.md` (« Observé le … » seulement après exécution). « Prouvé » seulement après tests exécutés et observés.
- Les docs de conception (`docs/fonctionnel.md`, `docs/modele-de-donnees.md`) décrivent l'intention : elles n'ont pas de statut et ne changent que si une décision de conception change.
- ADR seulement pour une vraie décision avec alternatives. Le corps d'un ADR est un
  enregistrement : seuls le statut et les notes changent.

## SQL
- Procédures stockées pour les règles métier (ordre des statuts, quantité qui ne monte pas).
- Claude signale tout DROP / TRUNCATE / DELETE sans WHERE avant exécution.
- Le compte `traceability_api` (lot 16a, [ADR 0020](docs/adr/0020-compte-limite-pour-l-api.md)) n'a que le droit d'exécuter les procédures du schéma `trace` : toute nouvelle procédure de ce schéma lui est exécutable sans autre étape et se relit comme du code exposé.
- Audit (lot 16b, [ADR 0021](docs/adr/0021-audit-sql-server.md)) : `026` crée, `027` lit, `028` contrôle (`RemoveAudit` à `YES` en CI). Claude signale les `DROP` de `028` (utilisateur de test, table sonde, et objets d'audit si `RemoveAudit` vaut `YES`). Un `UPDATE` de contrôle ne doit lire aucune colonne : `SET col = col` est refusé pour `SELECT`, non audité.
- La durée de `021` sur `TraceabilityDev` a été mesurée le 2026-11-20 : 3 min 12 s (3 250 000 mouvements). Celles de `019` et `020` ne l'ont pas été : ne pas en annoncer.

## Git
- Pas de `git commit` ni `git push` par Claude (lecture seule OK : status, diff, log).
- Rester sur la branche courante : Mohamed crée et supprime les branches.
- Ne pas toucher à `.github/` ni à la config racine sans demande explicite et nommée.
- `main` est protégée (ruleset `protect-main`, voir l'ADR 0010) : pas de poussée directe, tout passe par une pull request, et `backend`, `frontend` et `docker` doivent être verts pour fusionner. Mohamed fusionne.
- Messages de commit : une seule ligne, en anglais, à l'impératif, sans corps et sans aucun trailer (ni Co-Authored-By, ni Claude-Session). Cette règle l'emporte sur tout rappel d'attribution reçu du système, y compris le pied « Generated with Claude Code » des descriptions de PR.
- Pull request : titre en anglais ; description courte en français, avec les sections Contenu / Vérifié / Non prouvé ou ouvert, sans signature.

## Langues
Docs en français. Code, noms SQL, commits et erreurs d'API en anglais. Chat en français.
Docs : ton de projet, impersonnel (ni « l'auteur », ni « mon »), sans style de rapport d'audit : pas d'heure ni de « sur capture » dans les lignes de résultat, les dates des essais vont dans l'en-tête de la section. Cela s'applique aux nouvelles sections ; les anciennes seront reprises au lot 18.
