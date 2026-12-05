# Glossaire

Les termes techniques du projet, expliqués simplement, avec l'exemple de ce projet.

## Métier

**Traçabilité** : pouvoir reconstituer le parcours d'un produit, de son origine à sa destination. Ici : d'où vient un lot, par quelles stations il est passé, dans quel ordre.

**Journal (historique en ajout seul)** : une table où l'on ajoute des lignes mais où l'on ne modifie ni n'efface jamais rien. Ici : `trace.Movement`. Pour corriger, on ajoute une ligne de correction dans une autre table, `trace.MovementCorrection` ; le mouvement d'origine reste tel qu'il a été saisi.

**Correction d'un mouvement** : une ligne ajoutée dans `trace.MovementCorrection` qui remplace les valeurs d'un mouvement (`REPLACE` : station, quantité, heure) ou dit qu'il n'a pas eu lieu (`CANCEL`). Elle garde son motif, son commentaire, son auteur et sa date. Ici : lot 12a, faite par un compte qui a le rôle `supervisor`.

**Fiche d'un lot** : les quatre informations saisies à la création d'un lot : son code, sa ferme, sa variété et son jour de récolte. Le statut et la quantité n'en font pas partie. Ici : des colonnes de `trace.Batch`.

**Correction de la fiche** : une ligne ajoutée dans `trace.BatchCorrection`, qui garde l'ancienne et la nouvelle valeur des quatre champs, le motif, le commentaire, l'auteur et la date. Le lot reçoit les nouvelles valeurs dans la même transaction. Ici : lot 12b, procédure `CorrectBatch`, rôle `supervisor` ([ADR 0017](adr/0017-correction-de-la-fiche-du-lot.md)).

**Ancien code (code réservé)** : le code qu'un lot avait avant une correction. Il reste réservé à ce lot : aucun autre lot ne peut le prendre (erreur 50203), le lot lui-même peut le reprendre. Lire un lot par son ancien code le trouve ; écrire avec est refusé (50104). Ici : pour qu'une étiquette imprimée avec l'ancien code mène toujours au bon lot. Ce sont les procédures qui le garantissent, pas une contrainte de la base.

**Version valable (d'un mouvement)** : les valeurs qui comptent pour un mouvement : celles du journal, remplacées par celles de sa dernière correction (la plus grande `CorrectionId`). Ici : `GetBatch` renvoie les valeurs valables, et `Original…` pour celles qui ont été saisies. Une annulation est la dernière version, définitive.

**Motif de correction** : la raison donnée pour une correction : `DATA_ENTRY_ERROR` (erreur de saisie), `MEASUREMENT_ERROR` (erreur de mesure) ou `OTHER` (autre, avec un commentaire obligatoire). Pour une fiche, `MEASUREMENT_ERROR` est refusé : une mesure ne parle pas d'un code, d'une ferme, d'une variété ou d'une date.

**Message pour le destinataire** : un texte en français, affiché par l'interface après la correction (d'un mouvement ou de la fiche) d'un lot qui était expédié, que le `supervisor` copie et transmet lui-même. Ici : l'application n'envoie rien et ne garde aucune trace de la transmission ; un appel direct à l'API ne le donne pas.

## Base de données

**SSMS (SQL Server Management Studio)** : le programme de Microsoft pour se connecter à SQL Server, écrire des requêtes, lancer des scripts et lire les plans d'exécution. Ici : les scripts numérotés du dossier `database/` s'y lancent et les mesures (plans, lectures logiques) s'y lisent. Version utilisée : 22.

**Schéma SQL** : un « dossier » à l'intérieur de la base, qui regroupe des tables. Ici : `trace`.

**Clé primaire (PK)** : la colonne qui identifie une ligne de façon unique. Ici : `BatchId` dans `trace.Batch`.

**Clé composée** : une clé primaire faite de plusieurs colonnes. Ici : `StationId` + `MovementType` dans `trace.StationCapability`.

**`IDENTITY`** : un numéro que SQL Server génère tout seul (1, 2, 3…). Ici : tous les `...Id`.

**Clé étrangère (FK)** : une colonne qui pointe vers la clé d'une autre table. SQL Server refuse une valeur qui n'existe pas de l'autre côté. Ici : `Batch.FarmId` pointe vers `Farm.FarmId`.

**`UNIQUE` (UQ)** : interdit les doublons dans une colonne. Ici : `BatchCode`.

**`CHECK` (CK)** : une règle sur les valeurs acceptées. Ici : `QuantityKg > 0`, ou un statut qui doit être l'un des quatre connus.

**`NOT NULL`** : la colonne doit toujours avoir une valeur.

**`DECIMAL(10,2)`** : un nombre exact avec 2 chiffres après la virgule, sans erreur d'arrondi. Ici : les quantités en kg. Au-delà de 2 décimales ou de 8 chiffres avant la virgule, la valeur ne tient pas (voir « Troncature et arrondi silencieux »).

**`DATETIME2` et UTC** : une date et une heure précises. UTC est l'heure de référence mondiale, sans changement d'heure. Ici : `OccurredAt`.

**Transaction** : un groupe d'opérations « tout ou rien ». Si une étape échoue, tout est annulé. Dans ce projet : ajouter un mouvement et mettre à jour le lot dans la même transaction.

**Procédure stockée** : un petit programme enregistré dans la base, qu'on appelle par son nom. Dans ce projet : elle porte les règles métier (voir ADR 0001).

**Index** : comme l'index d'un livre, il aide SQL Server à retrouver des lignes plus vite. Les clés primaires et les contraintes `UNIQUE` en créent déjà. Dans ce projet : on en ajoute d'autres seulement après mesure (deux retenus : `IX_Movement_BatchId` au lot 2b, `IX_Batch_FarmId` au lot 5).

**Plan d'exécution** : la façon dont SQL Server compte exécuter une requête (quels index, dans quel ordre). Dans ce projet : on le lit pour comprendre pourquoi une requête est lente.

**Page** : l'unité de lecture de SQL Server, un bloc de 8 Ko. Une table ou un index est un ensemble de pages. Ici : la table `Batch` fait environ 10 400 pages pour un million de lots.

**Lecture logique** : une page lue en mémoire pour répondre à une requête. C'est la mesure principale du lot 2b : elle ne change pas d'une exécution à l'autre, contrairement au temps. Ici : `GetBatch` lisait 25 412 pages de `Movement` sans index.

**Scan et Seek** : un *Scan* parcourt une grande partie d'une table ou d'un index ; un *Seek* descend directement aux lignes cherchées. Dans SSMS en français : « Analyse » pour *Scan*, « Recherche » pour *Seek*. Ici : le parcours d'un lot passe d'un *Scan* de `Movement` à un *Seek* sur `IX_Movement_BatchId`.

**Index cluster et non cluster** : l'index cluster est la table elle-même, rangée dans l'ordre de la clé primaire (un seul par table). Un index non cluster est une structure séparée, à côté, qui renvoie vers les lignes par leur clé. Ici : `PK_Movement` est cluster, `IX_Movement_BatchId` est non cluster.

**Key Lookup** : pour chaque ligne trouvée par un index non cluster, SQL Server retourne lire la ligne dans la table pour récupérer les colonnes que l'index ne contient pas. Ici : 4 *Key Lookup* pour les 4 mouvements d'un lot.

**Index couvrant (colonnes incluses)** : un index qui contient aussi les colonnes demandées (`INCLUDE`), donc sans *Key Lookup*, mais plus gros. Ici : essayé sur `Movement` (3 lectures au lieu de 15, mais 184,88 Mo au lieu de 56,72 Mo) et écarté (voir ADR 0004).

**Index forcé (`WITH (INDEX (...))`)** : on impose un index précis à SQL Server au lieu de le laisser choisir. Ici : utilisé seulement pour comprendre une mesure, jamais dans les procédures.

**Authentification Windows** : se connecter à SQL Server avec son compte Windows, sans mot de passe. Utilisée en local.

**Authentification SQL** : se connecter à SQL Server avec un nom d'utilisateur et un mot de passe, au lieu du compte Windows. Ici : l'API de la pile Docker Compose et de la CI se connecte avec le compte limité `traceability_api` (lot 16a) ; `sa` (le compte administrateur du conteneur, mot de passe du secret `MSSQL_SA_PASSWORD` pour la CI) ne sert qu'aux accès directs ; le code C# ne change pas, seule la chaîne de connexion diffère.

**`THROW`** : lève une erreur avec un numéro et un message choisis, et arrête la procédure. Ici : `THROW 50301, ...` quand un mouvement saute une étape.

**Session** : une connexion ouverte à SQL Server, identifiée par un numéro (`@@SPID`). Ici : deux fenêtres SSMS sont deux sessions (56 et 55 dans l'essai du verrou).

**Verrou** : une réservation posée sur des lignes pendant qu'une transaction s'en sert. Les autres sessions qui veulent les mêmes lignes attendent. Ici : `AddMovement` réserve la ligne du lot.

**`UPDLOCK`** : un verrou « je lis cette ligne pour la modifier ». Une autre session qui veut faire pareil attend ; une simple lecture n'attend pas (observé). Ici : posé par `AddMovement`, `ReplaceMovement`, `CancelMovement` et `CorrectBatch` (voir ADR 0003).

**Blocage mutuel (deadlock)** : deux sessions qui s'attendent l'une l'autre sans fin ; SQL Server en arrête une avec l'erreur 1205. Ici : pas observé, à surveiller (voir ADR 0003).

**Mode SQLCMD et `:setvar`** : un mode de SSMS (menu Requête > Mode SQLCMD, réglé fenêtre par fenêtre) où `:setvar DbName TraceabilityTest` définit une variable, remplacée dans le script par `$(DbName)`. Ici : choisir la base de développement ou de test.

**Garde `NOEXEC`** : `SET NOEXEC ON` fait ignorer le reste du script. Ici : utilisé quand la base n'est pas la bonne, pour que rien ne soit exécuté.

**Pagination (`OFFSET` / `FETCH`)** : renvoyer les lignes par pages (la page 2 de 50 lignes, par exemple). Ici : `ListBatches`, `ListFarms` et `ListStations`, qui renvoient aussi le total ; l'API répond avec `items`, `totalCount`, `pageNumber` et `pageSize`. Limite observée au lot 4a : plus la page est loin, plus `OFFSET` fait lire de lignes sautées ; la dernière page des lots (999 990 lignes sautées) a pris de 1,9 à 11,7 s par l'API (contre 2,2 à 2,7 s dans SSMS) et a échoué 3 fois sur 7 par dépassement de délai (voir verification.md, section 11.3). Au lot 5, la page est découpée avant la jointure (voir l'[ADR 0008](adr/0008-listbatches-page-avant-jointure-total-recompile.md)) : la dernière page n'est plus triée, mais `OFFSET` reste linéaire.

**Plan réutilisé et `OPTION (RECOMPILE)`** : SQL Server garde en mémoire le plan d'une requête et le réutilise pour les appels suivants, même si leurs valeurs sont très différentes. `OPTION (RECOMPILE)` lui fait refaire le plan à chaque appel, pour les valeurs de cet appel : cela coûte un peu de calcul (environ 4 ms mesurés ici) mais permet d'utiliser un index que le plan commun ne pouvait pas utiliser. Ici : le total de `ListBatches` (voir ADR 0008).

**Parallélisme (`MAXDOP`)** : SQL Server peut répartir une requête sur plusieurs fils de travail (4 ici). `OPTION (MAXDOP 1)` l'en empêche. Ici : essayé sur la dernière page de `ListBatches` (4,7 à 5,9 fois plus rapide dans SSMS, le tri restant), puis écarté au profit d'une page sans tri (voir ADR 0008).

**Tri et déversement dans `tempdb`** : pour trier beaucoup de lignes, SQL Server réserve de la mémoire ; s'il n'en a pas assez, il écrit des pages dans `tempdb` (une zone de travail sur le disque) et les relit, ce qui est lent. Ici : l'ancienne dernière page triait 1 000 000 de lignes, avec environ 10 530 pages déversées.

**Mémoire accordée à une requête (`RESOURCE_SEMAPHORE`)** : une requête qui doit trier ou joindre beaucoup de lignes demande de la mémoire à SQL Server avant de commencer, et attend dans une file (`RESOURCE_SEMAPHORE`) tant qu'il ne lui en accorde pas. Ici : observée pendant un échec de « Fin » par l'API, et pendant environ 15 minutes dans SSMS quand le budget de mémoire des requêtes n'était que de 5 Mo, sur une machine à plus de 90 % de mémoire utilisée.

## .NET et C#

**C#** : le langage de programmation principal de .NET. Il ressemble à TypeScript : typé, avec des classes et `async` / `await`. Ici : les fichiers `.cs` (`Program.cs`, `TraceabilityDb.cs`).

**`.csproj` et `.dll`** : un fichier `.csproj` décrit un projet en XML (version de .NET, paquets utilisés). La compilation le transforme en un fichier `.dll`, le code compilé. Ici : `Traceability.Data.csproj` donne `Traceability.Data.dll`.

**Projet et solution** : un projet est une unité de code qui se compile seule. Une solution est un fichier qui liste des projets pour les traiter ensemble ; elle ne contient pas de code. Ici : `Traceability.slnx` (l'extension donnée par le SDK 10.0.402) liste 4 projets : `Data`, `Api`, `UnitTests` et `IntegrationTests`.

**Référence entre projets** : être dans la même solution ne suffit pas, un projet doit déclarer qu'il utilise un autre. Ici : `Api` utilise `Data`, les deux projets de tests utilisent `Api`, et `IntegrationTests` utilise aussi `Data`.

**Paquet NuGet et restauration** : NuGet est le registre de paquets de .NET, l'équivalent de npm. `dotnet add package` ajoute un paquet à un projet ; la restauration télécharge les paquets dont un projet a besoin (comme `npm install`). Ici : `Microsoft.Data.SqlClient` 7.1.1.

**Dépendance transitive** : un paquet que ton paquet tire avec lui, sans que tu l'aies demandé. Ici : `Microsoft.Data.SqlClient` tire `System.Security.Cryptography.Pkcs` 9.0.18, qui avait deux avis de sécurité (avertissements NU1902 et NU1903). Imposer la version 10.0.13 dans `Traceability.Data` les a fait disparaître.

**Fichier de verrouillage (`packages.lock.json`) et restauration verrouillée** : un fichier, à côté de chaque projet, qui note la version exacte de chaque paquet, direct ou transitif, et son empreinte. Sans lui, deux restaurations faites à des jours différents peuvent donner des versions différentes. Avec lui et le mode verrouillé, une restauration qui changerait le fichier échoue (erreur `NU1004`) au lieu de passer sans bruit. Ici (lot 17b) : 5 fichiers commités ; la CI et le `Dockerfile` restaurent en mode verrouillé ; sur le PC, un `dotnet restore` ordinaire réécrit le fichier après un changement de version, et la modification se commite avec ce changement.

**Variable d'environnement** : une valeur que Windows donne à chaque programme qui démarre, comme `process.env` en Node. Un programme ne voit que celles qui existaient quand il a démarré. Ici : `ConnectionStrings__Default` et `ConnectionStrings__Test`.

**Chaîne de connexion** : le texte qui dit à un programme comment joindre une base. Ici : serveur `localhost`, base `TraceabilityDev` ou `TraceabilityTest`, authentification Windows. ASP.NET Core lit `ConnectionStrings__Default` comme la clé `ConnectionStrings:Default` (le double tiret bas remplace les deux-points).

**Certificat HTTPS de développement** : un fichier qui prouve l'identité d'un serveur HTTPS. Celui de .NET est signé par lui-même, donc Windows ne lui fait pas confiance tant qu'on ne l'a pas approuvé, une fois. Ici : `dotnet dev-certs https --trust`, puis l'API répond en HTTPS sur le port 7080 sans avertissement.

**`TrustServerCertificate`** : un réglage de la chaîne de connexion qui accepte le certificat d'un serveur SQL même s'il n'est pas vérifiable. Acceptable seulement en local. Ici : sans lui, la connexion depuis .NET échoue (« autorité qui n'est pas approuvée ») ; avec lui, elle réussit.

**`async` / `await`** : écrire du code qui attend une réponse (base, réseau) sans bloquer le programme. Ici : toutes les méthodes de `TraceabilityDb` finissent par `Async`.

**Injection de dépendances** : ASP.NET Core construit lui-même les objets dont une classe a besoin et les lui donne par son constructeur, comme dans NestJS. Ici : `FarmsController(TraceabilityDb db)` reçoit la classe d'accès aux données enregistrée dans `Program.cs`.

**Contrôleur** : une classe qui reçoit les requêtes HTTP d'une ressource, avec des attributs (`[Route]`, `[HttpGet]`, `[HttpPost]`). Ici : `FarmsController` (2 routes), `StationsController` (4 routes) et `BatchesController` (7 routes).

**`DateOnly`, `DateTime` et `Kind`** : `DateOnly` est un jour sans heure ; `DateTime` est un jour et une heure, avec une indication (`Kind`) : `Utc`, `Local` (l'heure de la machine) ou `Unspecified` (rien n'est dit). Ici : la date de récolte est un `DateOnly` (`"2026-10-14"`) ; une heure sans `Z` ni décalage est refusée par l'API.

**Avertissement du compilateur** : un message qui n'empêche pas de compiler, mais signale quelque chose d'anormal. Ici : `CS1573` (un paramètre sans balise `<param>` alors que les autres en ont) a été corrigé par les balises ; `CS1591` (membre public sans commentaire) est silencié (`NoWarn`) dans `Traceability.Api.csproj`, car on documente les routes et non chaque classe. Depuis le lot 17b, la CI les traite comme des erreurs (variable `CI` à `true`), pas le PC.

**Analyseur de code et `.editorconfig`** : un analyseur est un programme livré avec le SDK .NET qui lit le code pendant la compilation et signale des fautes probables ou des habitudes à risque (par exemple `CA1310` : comparer des textes sans dire comment, avec ou sans casse, avec ou sans culture). `.editorconfig` est le fichier, à la racine, qui règle le style (4 espaces, ligne finale) et allume ou éteint des règles par dossier. Ici (lot 17b) : mode `Recommended`, 10 avertissements corrigés dans les tests (aucun dans `src/`) et trois règles éteintes pour un dossier, chacune avec sa raison dans le fichier.

**`Directory.Build.props`** : un fichier, à la racine, que .NET lit pour tous les projets : on y met une fois les réglages communs au lieu de les répéter dans chaque `.csproj`. Ici (lot 17b) : le mode d'analyse, les fichiers de verrouillage et, seulement quand la variable `CI` vaut `true` (GitHub la définit), les avertissements bloquants et la restauration verrouillée. Un fichier invalide (deux tirets dans un commentaire XML) n'est pas signalé par `dotnet restore` : observé au lot 17b.

**Commentaire XML (`///`) et `[ProducesResponseType]`** : les commentaires `///` au-dessus d'une action décrivent la route (`<summary>`, `<param>`, `<response>`) ; `[ProducesResponseType]` déclare chaque code de réponse possible. Le générateur OpenAPI a besoin des deux : `<response>` ne fait que décrire un code déjà déclaré. Ici : les 13 routes de Swagger UI.

## API et tests

**API REST** : un programme qui répond à des requêtes web (par exemple « donne-moi le lot X ») et renvoie des données. Dans ce projet : une API ASP.NET Core.

**ADO.NET** : la bibliothèque .NET de base pour parler à SQL Server et appeler une procédure stockée. Ici : retenue (voir ADR 0005), dans la classe `TraceabilityDb`.

**Dapper** : une petite bibliothèque au-dessus d'ADO.NET qui simplifie la lecture des résultats. Ici : non retenue (voir ADR 0005).

**Entity Framework Core (EF Core)** : un outil qui génère le SQL à partir du code C#. Non retenu pour les règles métier de ce projet (voir ADR 0001).

**Test d'intégration** : un test qui vérifie plusieurs éléments ensemble, ici la procédure et une vraie base SQL Server (voir ADR 0002).

**Test de bout en bout (recette automatisée)** : un test qui traverse toute la chaîne comme le ferait un vrai client : un vrai jeton de Keycloak, l'API, le compte limité et SQL Server. Il se distingue du test d'intégration, qui remplace Keycloak par un faux schéma d'authentification. Ici : le projet `tests/Traceability.StackTests` joue 20 scénarios du cahier de recette par l'API ; la tâche `stack` de la CI le lance sur la pile Docker Compose (lot 17a, voir l'[ADR 0022](adr/0022-recette-automatisee.md)).

**Test ignoré (`Skip`)** : un test qui n'est pas exécuté : il n'est ni réussi ni en échec, et le rapport le compte à part. Un test ignoré ne prouve rien. Ici : les 20 tests de la pile s'ignorent quand `STACK_API_URL` et `STACK_USER_PASSWORD` ne sont pas définies, ce qui laisse `dotnet test Traceability.slnx` utilisable sans pile ; l'attribut `[StackFact]` en décide quand le test est découvert, parce que xUnit 2 ne sait pas ignorer un test à l'exécution. Depuis le lot 17b, la tâche `stack` de la CI échoue si l'un de ces tests est ignoré.

**Couverture de code (coverage)** : la part des lignes du code que les tests ont exécutées. Elle dit quelles lignes ne sont jamais jouées, pas si les tests vérifient bien ce qu'ils jouent. Ici (lot 17b) : `coverlet` mesure les tests unitaires et les tests d'intégration ; le résumé de `backend` affiche un tableau par projet de test, sans seuil (exécution n° 176 : 170 lignes sur 1 367 pour les tests unitaires, 779 sur 1 367 pour les tests d'intégration, sur le C# de l'API et de la couche de données). Les procédures SQL et les tests de la pile ne sont pas mesurés.

**Test de refus et test témoin** : un test de refus vérifie qu'un appel interdit est refusé (bon numéro d'erreur) sans rien changer. Un test témoin vérifie qu'un appel valide passe et produit l'effet attendu. Ici : `006_check_procedures.sql`.

**Codes HTTP d'erreur utilisés** : 400 requête invalide, 404 introuvable, 409 existe déjà, 422 règle métier violée, 500 erreur imprévue du serveur. Ici : les erreurs des procédures sont traduites par famille de numéro (501xx en 404, 502xx en 409, 503xx en 422, 504xx en 400).

**Problem Details** : le format standard d'une réponse d'erreur HTTP en JSON (`type`, `title`, `status`, `detail`). Ici : un champ `errorCode` y est ajouté pour les erreurs des procédures, par exemple `errorCode` 50102 dans un 404.

**OpenAPI et Swagger UI** : OpenAPI est la description d'une API dans un fichier JSON ; Swagger UI est la page web qui l'affiche et laisse essayer les routes. Ici : `https://localhost:7080/swagger`, activée en développement seulement.

**Test unitaire** : un test d'un petit morceau de code, seul, sans base ni réseau. Ici : 118 cas au lot 12c, pour la traduction des erreurs, la forme des champs (codes, textes, quantités, heures), la page par défaut, la lecture de l'utilisateur dans le jeton (`sub` et `preferred_username`) et celle des rôles de Keycloak.

**Test par HTTP (`WebApplicationFactory`)** : un test qui lance la vraie API dans le programme de test et lui envoie de vraies requêtes. Ici : une partie des 257 tests d'intégration (au lot 12c), sur `TraceabilityTest`.

**xUnit : `[Fact]`, `[Theory]` et `[InlineData]`** : `[Fact]` est un test ; `[Theory]` avec des lignes `[InlineData]` est le même test répété avec plusieurs valeurs, et chaque ligne compte comme un cas. Ici : au lot 3b, les 8 tests unitaires du plan faisaient 49 cas ; avec le lot 3c, les tests unitaires font 74 cas.

**Fixture de test** : un objet construit une seule fois avant les tests d'un groupe et partagé par eux. Ici : `ApiFixture` vérifie la base, vide les 7 tables de `TraceabilityTest` et lance l'API.

**CORS** : une règle appliquée par le navigateur : une page web ne peut appeler une API située à une autre adresse que si l'API l'autorise. Ici : configuré en développement seulement, pour l'interface sur `http://localhost:5173`, en `GET` et `POST` seulement, avec l'en-tête `Content-Type` (voir ADR 0007).

**Casse volontaire d'un test** : on change une ligne du code pour vérifier que les tests la voient, puis on la rétablit. Ici : au lot 3b, la famille 502xx de 409 à 400 donnait 4 échecs unitaires et 3 d'intégration (4 et 5 le 2026-10-26, avec les tests ajoutés depuis : voir verification.md, section 14.12) ; le fichier rétabli a la même empreinte que l'original. Au lot 3c : 5 défauts, 4 vus par les tests, 1 non détecté (la conversion d'une heure avec décalage, sur une machine en UTC). Au lot 12b : trois casses (le nom de l'auteur toujours montré, la route `correct` ouverte au mauvais rôle, les colonnes d'auteur toujours affichées), vues par 2, 31 et 1 échec (voir [verification.md](verification.md), section 23, M19).

**Validation de forme** : l'API vérifie qu'une requête est bien formée avant d'appeler la base (champ présent, longueur, caractères, heure en UTC) et répond 400 sans `errorCode`. Les règles métier restent dans les procédures et répondent avec un `errorCode`. Ici : `FieldErrors`, `FieldLimits` et `CodeRules`.

**Troncature et arrondi silencieux** : quand une valeur ne tient pas dans une colonne, elle peut être coupée ou arrondie sans erreur, ce qui abîme la donnée sans prévenir. Observé au lot 3c avant la correction : une variété de 51 caractères enregistrée sur 50, une quantité `500.555` enregistrée `500.56`, et une quantité de 9 chiffres qui faisait lever une `ArgumentException` à SqlClient (réponse 500). Ici : l'API refuse maintenant ces valeurs (400).

**Heure explicitement en UTC (`Z` et décalage)** : `Z` à la fin d'une heure veut dire UTC (`2026-10-14T06:00:00Z`) ; un décalage dit l'écart avec UTC (`08:00:00+02:00` est `06:00:00Z`). Une heure sans rien est ambiguë : l'API la refuse (400). Limite : la conversion du décalage n'est pas prouvée, car sur une machine en UTC elle ne change rien au résultat.

**Test d'observation** : un test dont l'attente est écrite avant comme une hypothèse. S'il échoue, son message montre ce qui se passe vraiment. Ici : les tests de limites du lot 3c (valeur coupée, arrondie, ou erreur 500).

**Empreinte (SHA-256)** : un nombre calculé à partir du contenu d'un fichier ; deux fichiers identiques ont la même empreinte. Ici : elle prouve qu'une ligne cassée pour un test a bien été rétablie à l'identique.

**Délai d'attente (timeout) d'une commande SQL** : le temps maximal qu'un programme accepte d'attendre la réponse de SQL Server ; passé ce délai, la commande est abandonnée et une erreur est levée (numéro -2 dans la `SqlException`). Ici : notre code n'en fixe aucun, c'est donc la valeur par défaut du pilote (30 secondes d'après la documentation de Microsoft sur `SqlCommand.CommandTimeout`) ; observé 3 fois sur 7 essais sur la dernière page de `GET /batches` (30,15 s mesuré pour l'un d'eux) (voir verification.md, section 11.3).

**Programme compilé périmé** : `dotnet` ne recompile un projet que si un fichier source est plus récent que le programme déjà compilé. Ici : après avoir remis un fichier par copie, qui avait gardé son ancienne date, les tests ont tourné sur l'ancien programme et 4 d'entre eux ont échoué à tort ; mettre la date à jour a suffi (voir verification.md, section 11.2). Revu au lot 12b : après une remise à l'identique faite avec `cp -p`, qui garde l'ancienne date, 2 tests échouaient encore ; `touch`, puis une copie simple, ont réglé le cas (voir [verification.md](verification.md), section 23, M19).

## Interface web

**Origine** : le triplet schéma, hôte et port d'une adresse. Ici : `http://localhost:5173` (l'interface) et `https://localhost:7080` (l'API) sont deux origines différentes, même sur la même machine.

**Pré-vérification (preflight)** : une requête `OPTIONS` que le navigateur envoie avant certaines requêtes (en général un `POST` en JSON) pour demander à l'API si elle les accepte. Ici : l'interface la déclenche pour chaque écriture (lot 4b). Dans l'onglet « Réseau » d'Edge, une ligne `OPTIONS` en 204, de type `preflight`, accompagne chaque `POST` ; le filtre « Fetch/XHR » la cache, il faut choisir « All ». Testée aussi en C# : la politique accepte `POST` avec `Content-Type` et ne liste ni `PUT` ni `DELETE`. Avec l'API arrêtée, la console d'Edge dit `net::ERR_CONNECTION_REFUSED` (voir [verification.md](verification.md), section 12.2).

**`Access-Control-Allow-Origin`** : l'en-tête de réponse par lequel l'API dit quelle origine a le droit de lire la réponse. Il doit figurer sur toutes les réponses, erreurs comprises : sans lui, le navigateur cache à la page le corps d'une erreur de l'API. Ici : `http://localhost:5173`, vérifié en C# sur des réponses 200, 201, 400 et 404.

**`Access-Control-Allow-Methods`** : l'en-tête de la réponse à une pré-vérification, qui liste les méthodes HTTP permises. Ici : il contient `GET` et `POST`. Quand `POST` en a été retiré (casse volontaire, [verification.md](verification.md), section 12.2), le test de la pré-vérification a échoué, alors que le test d'un vrai `POST` a réussi : l'API ne contrôle pas la méthode d'une vraie requête, c'est le navigateur qui bloque.

**`Access-Control-Allow-Headers`** : l'en-tête de la réponse à une pré-vérification, qui liste les en-têtes de requête permis. Ici : `Content-Type`, parce que l'interface envoie du JSON.

**En-têtes exposés** : par défaut, une page ne peut lire que quelques en-têtes d'une réponse venue d'une autre origine ; l'API doit nommer les autres pour qu'une page les lise. Ici : l'interface n'en lit aucun ; elle ouvre la page du lot ou de la station avec le code saisi, donc le `Location` des routes `POST` n'est pas lu (non vérifié dans un navigateur).

**Proxy de développement** : le serveur de développement relaie lui-même les appels de l'interface vers l'API, pour que le navigateur ne parle qu'à une origine. Ici : écarté, non essayé (voir ADR 0007).

**Vite** : l'outil qui sert l'interface en développement (`npm run dev`, port 5173 fixé avec `strictPort`) et qui la construit (`npm run build`, dossier `dist/`). Ici : version 8.3.5.

**Routeur (React Router)** : la bibliothèque qui associe une adresse à un écran. Ici : `/batches`, `/batches/:batchCode`, `/farms`, `/stations` et `/stations/:stationCode` ; les filtres et la page sont dans l'adresse (`?status=…&page=2`), donc F5 et la flèche « retour » gardent l'écran (observé).

**Tailwind CSS (classes utilitaires)** : le style s'écrit avec de petites classes dans le code des composants (`px-3`, `text-ink`). Ici : les couleurs sont des variables de thème, définies une seule fois dans `web/src/index.css`.

**Linter (Oxlint)** : un outil qui lit le code sans l'exécuter et signale des fautes probables. Ici : 0 avertissement ; il a signalé un `setState` appelé de façon synchrone dans un effet de `useApi`, corrigé.

**Vitest et jsdom** : Vitest lance les tests de l'interface ; jsdom simule un navigateur dans Node, ce qui permet de tester des composants React sans ouvrir Edge. Ici : 339 tests au lot 12c, avec un faux `fetch` à la place de l'API.

**Annulation d'un appel (`AbortController`)** : un moyen de dire à `fetch` d'abandonner une requête devenue inutile. Ici : `useApi` annule l'appel quand l'écran ou la page change ; l'API peut alors écrire « Opération annulée par l'utilisateur » dans son journal (voir verification.md, section 11.3).

**Mode strict de React (`StrictMode`)** : en développement seulement, React exécute chaque effet deux fois pour révéler des défauts. Ici : observé dans l'onglet « Réseau » d'Edge : un premier appel annulé (0 octet, quelques millisecondes), puis le vrai.

**Mode « mobile » des outils de développement** : dans Edge, F12 puis l'icône « téléphone et tablette » simulent la largeur d'un petit écran. Ici : 468 pixels. Ce n'est pas un vrai téléphone.

## Organisation

**ADR (Architecture Decision Record)** : un court document qui garde la trace d'une décision, de ses alternatives et de ses conséquences. Dans `docs/adr/`.

**CI/CD** : deux pratiques automatiques. La CI (intégration continue) construit le projet et lance les tests à chaque modification : elle est en place dans ce projet avec GitHub Actions (lot 6). Le CD (livraison ou déploiement continu) met ensuite la nouvelle version en service : il est hors périmètre de ce projet.

**Workflow (GitHub Actions)** : un fichier qui dit à GitHub ce qu'il doit exécuter tout seul, et quand. Ici : `.github/workflows/ci.yml`, lancé à chaque push et à chaque pull request.

**Tâche (job) et étape (step)** : une tâche est une suite d'étapes exécutées l'une après l'autre sur la même machine ; une étape est une commande ou une action. Les tâches d'un workflow tournent chacune sur leur machine, en parallèle, sauf si on les enchaîne. Ici : deux tâches, `backend` (installer `sqlcmd`, construire la base, compiler, tester) et `frontend` (installer, lint, build, tester).

**Runner** : la machine virtuelle que GitHub prête pour exécuter une tâche. Elle est neuve à chaque exécution et disparaît ensuite. Ici : `ubuntu-24.04` (Linux), fixé au lieu de `ubuntu-latest`, qui désigne « la dernière version » et change avec le temps.

**Pull request (PR) et brouillon** : une demande de fusionner une branche dans une autre (ici dans `main`). GitHub y montre les changements et lance la CI. Une pull request en brouillon (« draft ») signale qu'elle n'est pas prête : GitHub refuse de la fusionner. Ici : une branche et une pull request par lot (la n° 12 pour le lot 6).

**Conteneur et conteneur de service** : un conteneur est un petit environnement isolé, démarré à partir d'une image (un programme et tout ce dont il a besoin) ; il disparaît à la fin sans rien laisser sur la machine. Un conteneur de service est un conteneur que GitHub démarre à côté de la tâche. Ici : SQL Server 2025 (`mcr.microsoft.com/mssql/server`, version fixée depuis le lot 15) ; il est neuf à chaque exécution, donc la base `TraceabilityTest` est reconstruite par les scripts à chaque fois.

**Docker Compose et pile** : Docker Compose lance plusieurs conteneurs ensemble à partir d'un seul fichier ; la pile est cet ensemble de conteneurs. Ici : `compose.yaml` décrit 6 services (`sql`, `db-init`, `keycloak`, `keycloak-init`, `api` et `web`) et `docker compose up -d` les démarre. `db-init` et `keycloak-init` sont des conteneurs d'initialisation : ils préparent la base et Keycloak, puis s'arrêtent (`Exited (0)`).

**Volume (Docker)** : un espace de stockage que Docker garde même quand le conteneur est supprimé. Sans volume, ce qu'un conteneur a écrit disparaît avec lui. Ici : la pile n'en a aucun, donc `docker compose down` efface la base, les comptes et ce qui a été saisi. Les scripts SQL et le fichier du realm sont seulement montés dans les conteneurs, en lecture seule (`:ro`).

**Contrôle de santé (healthcheck)** : une commande que Docker relance à intervalles réguliers dans un conteneur pour savoir si le service répond ; l'état devient « healthy » quand elle réussit. Ici : SQL Server est testé par un `SELECT 1` toutes les 5 secondes, et `db-init` attend qu'il soit « healthy » avant de lancer les scripts. À ne pas confondre avec le point de santé d'une API (une route comme `/health`, que l'application expose elle-même).

**Secret de dépôt** : une valeur confidentielle enregistrée dans les réglages de GitHub. La CI peut la lire, mais elle n'est ni dans le code ni visible dans les journaux (GitHub l'affiche `***`). Ici : `MSSQL_SA_PASSWORD`.

**Protection de branche (ruleset)** : des règles que GitHub applique à une branche. Ici : le ruleset `protect-main` interdit de supprimer `main` ou de réécrire son historique de force, impose une pull request et exige que les vérifications soient vertes pour fusionner (voir l'ADR 0010). C'est un réglage de GitHub, pas un fichier du dépôt.

**Vérification requise (required status check)** : une tâche de la CI dont la réussite est obligatoire pour fusionner. Ici : `backend` et `frontend`. Avec un test en échec, GitHub affiche « Merging is blocked due to failing merge requirements » (voir verification.md, section 14.12).

**Étiquette et digest d'une image** : une étiquette (tag) est un nom pratique donné à une version d'une image, mais son contenu peut changer avec le temps ; le digest est l'empreinte (SHA-256) qui identifie une version précise. Ici : `2025-latest` est une étiquette qui se déplace ; le digest de l'image de la CI est noté dans verification.md, section 14.5. Depuis le lot 15, les images sont fixées par étiquette précise et digest (`étiquette@sha256:…`) : l'étiquette dit à une personne de quelle version il s'agit, le digest garantit que le contenu ne change pas.

**Chaîne d'approvisionnement logicielle (supply chain)** : tout ce qui entre dans l'application sans qu'on l'ait écrit : bibliothèques NuGet et npm, images Docker, actions GitHub. Une faille ou un paquet piégé dans l'un d'eux arrive dans le projet avec lui. Ici : les versions sont fixées (étiquette et digest pour les images, empreinte de commit pour les actions) et Dependabot signale les mises à jour (lot 15).

**Dependabot** : un service de GitHub qui surveille les dépendances. Il fait deux choses distinctes : les *mises à jour de version* (une pull request par dépendance en retard, selon `.github/dependabot.yml`) et les *mises à jour de sécurité* (une pull request seulement quand une faille connue a un correctif). Un *délai* (cooldown) lui fait attendre quelques jours après la sortie d'une version avant de la proposer. Ici : mises à jour de version chaque semaine, délai de 7 jours, 3 pull requests au plus par entrée, mises à jour de sécurité activées (lot 15).

**CodeQL (analyse de code)** : l'outil de GitHub qui lit le code source à la recherche de défauts de sécurité connus, par exemple une requête SQL construite avec une saisie. Il ne regarde pas les bibliothèques : c'est le travail de Dependabot. « Aucune alerte » veut dire que ses requêtes n'ont rien trouvé, pas que le code est sans faille. Ici : réglage par défaut, pour C#, JavaScript/TypeScript et les fichiers de la CI (lot 15).

**Moindre privilège (utilisateur non administrateur dans un conteneur)** : un programme n'a que les droits dont il a besoin. Dans un conteneur, il tourne en administrateur par défaut : si une faille permet de le détourner, la personne qui s'en sert a ces droits. Ici : le conteneur de l'interface web tourne sous l'utilisateur `node` (lot 15), celui de l'API sous `app`. Même principe pour la base depuis le lot 16a : l'API se connecte avec `traceability_api`, qui ne peut qu'exécuter les procédures.

**Login, utilisateur de base et rôle de base (SQL Server)** : un login est un compte de l'instance SQL Server, il permet de se connecter ; un utilisateur de base est ce compte dans une base précise, il porte les droits ; un rôle de base regroupe des droits donnés à plusieurs utilisateurs. Ici : le login `traceability_api` (script `023`), l'utilisateur du même nom et le rôle `trace_api` dans la base (`024`). Sur l'instance locale, qui n'accepte que l'authentification Windows, le login ne peut pas être créé : l'utilisateur est alors créé « sans login » (personne ne peut se connecter avec) et sert aux essais.

**GRANT, DENY et chaînage de propriété** : `GRANT` donne un droit, `DENY` le refuse même si un autre droit l'accorde. Le chaînage de propriété fait qu'une procédure stockée accède aux tables avec les droits de son propriétaire : l'appelant n'a besoin que du droit de l'exécuter. Ici : `GRANT EXECUTE ON SCHEMA::trace` donne l'exécution des procédures, `DENY UPDATE, DELETE` protège les trois journaux, et le compte n'a aucun droit direct sur les tables.

**`EXECUTE AS` (jouer un autre utilisateur)** : une commande de SQL Server qui exécute les instructions suivantes avec les droits d'un autre utilisateur, jusqu'à `REVERT`. Elle demande un administrateur. Ici : `025` joue `traceability_api` pour montrer ce qu'il peut et ne peut pas faire.

**Administrateur du serveur (`sysadmin`)** : le rôle de SQL Server qu'aucun droit de base ne limite. Ici : `sa`. Les droits du lot 16a protègent contre l'API, pas contre lui ; ses actes laissent une trace depuis le lot 16b (voir « SQL Server Audit »).

**SQL Server Audit (audit de serveur et spécification d'audit)** : la fonction de SQL Server qui enregistre des événements dans un fichier. L'audit de serveur dit où l'écrire ; la spécification d'audit dit quels événements surveiller (des actes sur une table, des changements de droits ou de structure). Il enregistre, il n'empêche rien. Ici : `026` à `028` (lot 16b) ; en production, le fichier est écrit hors de portée de l'administrateur de la base.

**Déclencheur (trigger)** : du code qu'SQL Server exécute automatiquement quand une table est modifiée ; il peut refuser la modification. Ici : essayé au lot 16b sur une base jetable : il bloque l'`UPDATE`, mais `sa` peut le désactiver (l'audit voit le geste). Non retenu.

**Table ledger en ajout seul (`APPEND_ONLY`)** : une table dont SQL Server refuse de modifier ou de supprimer les lignes, même à un administrateur. Ici : essayée au lot 16b sur une base jetable : `sa` ne peut ni modifier ni supprimer une ligne, mais peut supprimer la base. Non retenue (une table existante ne se convertit pas).

**Double authentification (2FA) et codes de récupération** : en plus du mot de passe, un second élément : un code qui change toutes les 30 secondes dans une application sur le téléphone. Les codes de récupération sont des codes à usage unique, à garder à part du téléphone, qui servent si le téléphone est perdu. Ici : activée sur le compte GitHub (lot 15) ; c'est un réglage du compte, pas du dépôt.

**Analyse des secrets et protection à l'envoi (secret scanning, push protection)** : GitHub cherche dans le dépôt des textes qui ressemblent à des clés ou à des mots de passe connus, et la protection à l'envoi bloque un `git push` qui en contient. Elle reconnaît surtout des formats de clés connus : elle ne remplace pas la règle de ne jamais écrire de secret dans un fichier. Ici : active depuis avant le lot 15 (voir verification.md, section 27.6).

**Licence MIT** : elle permet à tout le monde d'utiliser, copier, modifier et redistribuer le code, à condition de garder la mention de copyright et le texte de la licence ; le code est fourni sans garantie, et ses auteurs ne sont pas responsables de son usage. Ici : fichier `LICENSE`, `Copyright (c) 2026 Mohamed Bakkar` (lot 15).

**`.dockerignore`** : la liste des fichiers qu'on n'envoie pas à Docker quand il construit une image. Elle évite qu'un fichier secret comme `.env` finisse dans une image, où quiconque la reçoit pourrait le lire. Ici : `.env*` est exclu (lot 15) ; l'exclusion n'est pas testée.

## Identification

**Authentification et autorisation** : l'authentification vérifie qui est la personne (elle prouve son identité) ; l'autorisation décide ce qu'elle a le droit de faire. Ici : jusqu'au lot 9, l'API ne fait ni l'une ni l'autre ; le lot 10a ajoute le serveur qui prouve l'identité, et depuis le lot 10b l'API vérifie le jeton (authentification) et applique les rôles `reader` et `writer` (autorisation) ; depuis le lot 10c, l'interface web connecte l'utilisateur chez Keycloak.

**OAuth 2.0** : un cadre standard où l'utilisateur obtient un jeton auprès d'un serveur d'identification, puis le présente à l'API, qui l'accepte sans jamais voir le mot de passe. Ici : Keycloak fournit ce cadre, notre code n'a pas à le réécrire (voir l'ADR 0012).

**OpenID Connect** : une couche posée sur OAuth 2.0 qui sert à savoir qui est l'utilisateur (identité), là où OAuth 2.0 seul décrit surtout ce qu'il peut faire. Ici : Keycloak parle OpenID Connect ; le chemin du jeton est `/realms/traceability/protocol/openid-connect/token`.

**Serveur d'identification (Keycloak)** : le programme qui connaît les comptes, vérifie les mots de passe et délivre les jetons. Il est séparé de l'API. Ici : Keycloak 26.6.2, lancé à la main dans Docker ou sous Windows, en mode développement.

**Realm** : l'espace de Keycloak qui regroupe des comptes, des rôles et des clients, isolé des autres realms. Ici : le realm `traceability`, décrit par `identity/traceability-realm.json`.

**Client (au sens OAuth)** : un programme autorisé à demander des jetons au serveur d'identification. Ce n'est pas un client de la ferme. Ici : `traceability-trial`, un client d'essai à la main ; `traceability-web`, le client de l'interface web (lot 10c), qui est un client public.

**Flux code d'autorisation** : la façon courante de connecter un utilisateur dans une page web : la page l'envoie chez le serveur d'identification, qui lui demande son mot de passe, puis le renvoie à la page avec un code à usage unique que la page échange contre un jeton. Le mot de passe ne passe jamais par la page. Ici : c'est ce que fait l'interface web depuis le lot 10c, avec PKCE (voir l'ADR 0014).

**PKCE** (se prononce « pixie ») : une protection de ce flux pour un client qui ne peut garder aucun secret. La page invente un secret jetable, en envoie l'empreinte (`code_challenge`) au début, puis le secret lui-même (`code_verifier`) en échangeant le code : le serveur vérifie qu'ils correspondent, donc un code volé ne sert à rien sans le secret. Ici : la méthode `S256` (empreinte SHA-256), exigée par le client `traceability-web`.

**Flux « mot de passe » (password grant)** : une façon d'obtenir un jeton auprès de Keycloak en lui envoyant directement l'identifiant et le mot de passe d'un compte, sans page de connexion. Pratique pour un essai ou un test ; pour une application réelle, les recommandations actuelles d'OAuth le déconseillent, parce que l'application voit le mot de passe : l'interface utilise le flux code d'autorisation avec PKCE. Ici : le client `traceability-trial`, utilisé par `Get-Trial` et par les tests de la pile.

**Client public** : un client OAuth qui ne peut garder aucun secret, parce que tout son code est lu par le navigateur. Il n'a donc pas de mot de passe à lui ; c'est PKCE qui le protège. Ici : `traceability-web`.

**Adresse de redirection (redirect URI)** : l'adresse où le serveur d'identification renvoie le navigateur après la connexion. Keycloak refuse toute adresse qui n'est pas dans la liste du client. Ici : `http://localhost:5173/auth/callback` pour `traceability-web`.

**Jeton de rafraîchissement (refresh token)** : un second jeton, plus durable, qui sert seulement à demander un nouveau jeton d'accès sans redemander le mot de passe. Ici : l'interface renouvelle son jeton d'accès toutes les 4 minutes environ par un appel à `/token` ; que cet appel utilise un jeton de rafraîchissement est déduit, pas lu ([verification.md](verification.md) 20.3).

**Rôle** : un nom qui résume des droits, attribué à des comptes. Ici : `reader` (consulter), `writer` (saisir des mouvements), `supervisor` (consulter et corriger, sans saisir) et `auditor` (consulter seulement, avec les noms des auteurs). Dans le jeton, ils sont listés dans `realm_access.roles`.

**Jeton d'accès (JWT)** : une chaîne que le serveur délivre après la connexion et que l'API reçoit à chaque appel. Elle a trois parties séparées par des points ; celle du milieu est du JSON codé en base64url (et donc lisible : un jeton brut ne se colle jamais dans un message). Ici : durée de 300 secondes (`exp` moins `iat`), `iss` pour l'émetteur, `aud` pour le public visé, `azp` pour le client demandeur. Depuis le lot 10b, l'API en vérifie la signature, `iss`, `exp` et `aud`.

**Claim (revendication)** : une information écrite dans le jeton (qui l'a émis, pour qui, jusqu'à quand, quels rôles). Ici : `iss`, `aud`, `azp`, `exp`, `iat` et `realm_access`, qui contient la liste `roles`.

**Émetteur (`iss`) et public visé (`aud`)** : `iss` est l'adresse du realm qui a émis le jeton, `aud` le nom de l'application pour laquelle il est émis. L'API refuse un jeton dont l'un des deux ne correspond pas à ses réglages. Ici : `iss` vaut `http://localhost:8180/realms/traceability` (un jeton demandé à `http://127.0.0.1:8180` a un autre `iss` et est refusé) et `aud` doit contenir `traceability-api`.

**Mappeur d'audience** : un réglage du client Keycloak qui ajoute un nom dans le champ `aud` des jetons. Ici : celui de `traceability-trial` ajoute `traceability-api` ; sans lui, `aud` vaut `account`.

**Jeton « Bearer »** : la façon d'envoyer le jeton à l'API, dans l'en-tête `Authorization: Bearer ` suivi du jeton. Ici : Swagger UI l'envoie après le bouton Authorize.

**401 et 403** : 401 veut dire « pas identifié » (pas de jeton, jeton invalide, expiré ou pour un autre public visé) ; 403 veut dire « identifié, mais pas le droit ». Ici : un `reader` qui fait un `POST` reçoit 403, un appel sans jeton reçoit 401.

**Règle d'autorisation (policy)** : un nom qui regroupe une condition d'accès, posé sur une route avec `[Authorize(Policy = …)]`. Ici : `CanRead` (rôle `reader`, `writer`, `supervisor` ou `auditor`) sur les 5 routes `GET`, `CanWrite` (rôle `writer`) sur les 5 routes `POST` qui créent ou saisissent, `CanCorrect` (rôle `supervisor`) sur les 3 routes `POST` de correction (`replace`, `cancel` et `correct`). `CanSeeAuthors` (rôle `auditor` ou `supervisor`) n'est la règle d'aucune route : le contrôleur l'évalue pour choisir entre le nom et `null`.

**Masquer un champ selon le rôle** : l'API renvoie un champ à `null` pour certains rôles au lieu de refuser la route. Ici : `authorName` n'est donné qu'à `auditor` et `supervisor` ; `reader` et `writer` reçoivent `null`, et l'interface cache alors les colonnes d'auteur. `authorId` n'est jamais renvoyé.

**Mode développement (`start-dev`)** : un démarrage de Keycloak pratique pour essayer (HTTP, base intégrée H2, réglages permissifs) mais que Keycloak déconseille en production, ce qu'il écrit lui-même dans son journal. Ici : le seul mode essayé.

**JDK** : le kit de développement Java ; Keycloak est un programme Java et demande un JDK pour tourner. Ici : sous Windows, un JDK 21 extrait d'une archive `.zip` à côté du Java 24, sans modifier le PATH ; `JAVA_HOME` n'est posé que dans la fenêtre qui lance Keycloak.
