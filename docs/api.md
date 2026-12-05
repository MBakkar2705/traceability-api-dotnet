# API et interface web

L'API expose 13 routes : 6 pour les fermes et les stations (lot 3b), 4 pour les lots et leurs mouvements (lot 3c), 2 pour corriger un mouvement (lot 12a) et 1 pour corriger la fiche d'un lot (lot 12b). Chaque route appelle une procédure stockée ; les règles métier sont dans la base, l'API ne fait que les transmettre ([fonctionnel.md](fonctionnel.md), [procedures.md](procedures.md)). En développement, Swagger UI décrit les routes, leurs réponses et leurs `errorCode` (adresse : [Démarrage, section 2.6](demarrage.md#26-lancer-lapi)). L'interface web, décrite à la fin de ce document, est un client de cette API.

## 1. Les 13 routes

| Route | Procédure | Droit |
|---|---|---|
| `POST /farms` | `CreateFarm` | écriture |
| `GET /farms?pageNumber=1&pageSize=20` | `ListFarms` | lecture |
| `POST /stations` | `CreateStation` | écriture |
| `GET /stations?pageNumber=1&pageSize=20` | `ListStations` | lecture |
| `GET /stations/{stationCode}` | `GetStation` | lecture |
| `POST /stations/{stationCode}/capabilities` | `AddStationCapability` | écriture |
| `POST /batches` | `CreateBatch` | écriture |
| `GET /batches?status=...&farmCode=...&pageNumber=1&pageSize=20` | `ListBatches` | lecture |
| `GET /batches/{batchCode}` | `GetBatch` | lecture |
| `POST /batches/{batchCode}/movements` | `AddMovement` | écriture |
| `POST /batches/{batchCode}/movements/{movementId}/replace` | `ReplaceMovement` | correction |
| `POST /batches/{batchCode}/movements/{movementId}/cancel` | `CancelMovement` | correction |
| `POST /batches/{batchCode}/correct` | `CorrectBatch` | correction |

## 2. Authentification et rôles

Chaque route demande un jeton d'accès de Keycloak (`Authorization: Bearer ...`). Sans jeton ou avec un jeton invalide, l'API répond 401 ; avec un rôle insuffisant, 403. Dans Swagger UI, le bouton Authorize permet de coller un jeton.

| Rôle | Ce qu'il peut faire |
|---|---|
| `reader` | lire (lecture) |
| `writer` | lire, créer des fermes, des stations, des lots et saisir des mouvements (écriture) |
| `supervisor` | lire et corriger (correction) ; il ne saisit pas : saisir et corriger sont deux métiers différents (lot 12a) |
| `auditor` | tout lire, y compris les noms des auteurs ; il ne change rien (lot 12b) |

Les routes de lecture acceptent les quatre rôles, car le jeton d'un `writer` ne contient pas le rôle `reader` (observé au lot 10a). Les noms des auteurs (`authorName`) ne sont envoyés qu'à `auditor` et à `supervisor` ; pour `reader` et `writer`, ils valent `null`. Les comptes de la démonstration, un par rôle, sont dans [Démarrage](demarrage.md#24-keycloak-dans-docker).

## 3. Réponses

- **Listes** : `items`, `totalCount`, `pageNumber` et `pageSize` ; sans paramètre, la page est la 1 de 20.
- **Routes `POST`** : toutes répondent 201.
  - `POST /farms` renvoie la ferme dans le corps, sans `Location` (aucune route ne lit une seule ferme).
  - `POST /stations` renvoie la station dans le corps, avec `Location` vers elle.
  - Les autres (fonction d'une station, lot, mouvement, corrections) n'ont pas de corps, avec `Location` vers la station ou le lot. `correct` pointe vers le lot sous son nouveau code.
- **`GET /batches/{batchCode}`** renvoie un seul objet : le lot, la liste `movements` dans l'ordre d'enregistrement, la liste `corrections` et la liste `sheetCorrections` (les corrections de la fiche, lot 12b). Depuis le lot 12a, chaque mouvement porte les valeurs valables, les valeurs d'origine, `isCancelled` et `correctionCount` ; un mouvement annulé reste dans la liste.
- **Ancien code** : le code du lot peut être un ancien code ; la réponse porte alors le code actuel dans `batchCode`. Écrire avec un ancien code répond 404 (erreur 50104).

## 4. Corps des corrections

| Route | Corps |
|---|---|
| `replace` | `stationCode`, `quantityKg`, `occurredAt` (en UTC, avec `Z`), `reasonCode`, `reasonComment` |
| `cancel` | `reasonCode`, `reasonComment` |
| `correct` | `newBatchCode`, `farmCode`, `variety`, `harvestDate`, `reasonCode`, `reasonComment` |

Motifs pour `replace` et `cancel` : `DATA_ENTRY_ERROR`, `MEASUREMENT_ERROR`, `OTHER` (le commentaire est alors obligatoire). Pour `correct` : `DATA_ENTRY_ERROR` ou `OTHER` seulement.

## 5. Erreurs

Les erreurs sont au format Problem Details, avec un champ `errorCode` qui reprend le numéro de l'erreur de la procédure (la liste est dans [procedures.md](procedures.md)). Le code HTTP se déduit du numéro :

| Numéro | Code HTTP | Exemple |
|---|---|---|
| 501xx | 404 | ferme, station ou lot introuvable |
| 502xx | 409 | code déjà utilisé (ferme 50200, station 50201, lot 50202) |
| 503xx | 422 | règle métier refusée, par exemple une heure à plus de 5 minutes dans le futur (50310) ou qui n'est pas après celle du mouvement précédent (50311) |
| 504xx | 400 | donnée invalide |
| autre | 500 | erreur inattendue (message générique) |

## 6. Formats

- Les champs sont en camelCase.
- La date de récolte s'écrit `2026-10-14`.
- Une quantité est un nombre, avec au plus 2 décimales et au plus 99 999 999,99.
- Une heure est toujours en UTC : elle doit se terminer par `Z` ou porter un décalage, sinon l'API répond 400 sur `occurredAt`. Les heures renvoyées se terminent par `Z`.
- L'API refuse (400) un texte plus long que sa colonne (noms, région, variété, type de mouvement, statut) et une quantité que la colonne ne peut pas stocker.

## 7. À savoir sur `GET /batches`

`GET /batches` calcule le total à chaque appel. Sur le million de lots de la base de développement, la dernière page peut être lente. Les mesures sont dans [mesures.md](mesures.md), section 9.6, et ce qui n'est pas prouvé dans [verification.md](verification.md), sections [11.3](verification.md#113-ce-qui-nest-pas-essayé) et [13.3](verification.md#133-ce-qui-nest-pas-essayé).

Les routes `POST` écrivent dans la base que l'API lit : pour des essais à la main, préférer une base de test.

## 8. L'interface web

L'interface appelle l'API sur `https://localhost:7080` (réglages : [Démarrage](demarrage.md#27-lancer-linterface-web)). Les filtres et la page sont dans l'adresse : recharger la page ou revenir en arrière garde l'écran. Les noms de fermes et de stations s'affichent tels qu'ils sont dans la base (en anglais pour les données inventées).

### 8.1 Les écrans de lecture (lot 4a)

Les listes affichent 15 lignes par page.

| Adresse | Écran |
|---|---|
| `/batches?status=...&farmCode=...&page=...` | liste des lots, avec filtres par statut et par ferme (l'accueil `/` y mène) |
| `/batches/{batchCode}` | un lot et son parcours, les heures en UTC |
| `/farms?page=...` | liste des fermes |
| `/stations?page=...` | liste des stations |
| `/stations/{stationCode}` | une station et ses fonctions |

### 8.2 Les écrans d'écriture (lot 4b)

Chaque liste a un lien vers la page de création. Les erreurs de l'API s'affichent en français, un seul envoi part à la fois, et les heures se saisissent et s'envoient en UTC.

| Adresse | Écran |
|---|---|
| `/new-farm` | créer une ferme (code, nom, région) ; le message de succès reste sur la page et le formulaire est vidé |
| `/new-station` | créer une station (code, nom) ; ouvre la page de la station |
| `/new-batch` | créer un lot (code, ferme, variété, date de récolte, quantité, station et heure de réception en UTC) ; ouvre la page du lot |
| `/stations/{stationCode}` | en plus : ajouter une fonction (Réception, Tri, Emballage, Expédition) |
| `/batches/{batchCode}` | en plus : ajouter un mouvement (le formulaire propose l'étape suivante et la quantité actuelle) ; un lot expédié n'a plus de formulaire |

Ce qui change sur la page d'un lot selon le rôle :

- **`supervisor` (lot 12a)** : le formulaire d'ajout est remplacé par « Corriger un mouvement » (remplacer les valeurs d'un mouvement, ou annuler le dernier, avec un motif). Après la correction d'un lot qui était expédié, un message en français à copier pour le destinataire s'affiche.
- **`supervisor` (lot 12b)** : la section « Corriger la fiche » (code, ferme, variété, jour de récolte, deux motifs).
- **Tous les rôles qui lisent** : les mouvements corrigés montrent « saisie : ... », les mouvements annulés sont barrés, l'historique des corrections et la section « Corrections de la fiche » s'affichent.
- **`reader` et `writer`** : les colonnes d'auteur disparaissent, car l'API n'envoie aucun nom.

Ces écrans écrivent dans la base que l'API utilise. Pour les essayer sans toucher à `TraceabilityDev`, voir [verification.md](verification.md), section [12.4](verification.md#124-rejouer-la-vérification).

### 8.3 La connexion (lot 10c)

Tant que personne n'est connecté, l'interface affiche l'écran « Connexion » (un bouton « Se connecter ») et n'appelle pas l'API. Le bouton envoie l'utilisateur à Keycloak (flux code d'autorisation avec PKCE, client `traceability-web`) ; au retour sur `/auth/callback`, l'interface va à l'accueil, et son nom et « Se déconnecter » apparaissent en haut.

- Le jeton n'est gardé qu'en mémoire : recharger la page déconnecte (Keycloak garde sa session, donc « Se connecter » reconnecte sans mot de passe). Il est renouvelé automatiquement avant son expiration (5 minutes).
- Sans le rôle `writer`, les boutons et formulaires d'écriture sont cachés et les pages de création affichent un message ; l'API refuse de toute façon l'écriture (403).
- Un compte sans rôle de lecture reçoit 403 de l'API : l'interface affiche « Vous n'avez pas le droit de faire cela. » à la place des listes.
- Si Keycloak est arrêté, l'écran « Connexion » le dit.

Constat, limites et hypothèses : [verification.md](verification.md), section 20, et [ADR 0014](adr/0014-connexion-dans-l-interface-web-pkce-et-jeton-en-memoire.md).
