# ADR 0020 : droits d'accès à la base : un compte limité pour l'API (EXECUTE sur le schéma, DENY sur les journaux), mot de passe jetable en CI

Statut : **Accepté** (2026-11-29)

## Contexte

Jusqu'au lot 15, l'API se connectait à SQL Server avec `sa`, le compte administrateur du serveur : rien, dans la base, ne l'empêchait de modifier ou de supprimer une ligne des journaux (`Movement`, `MovementCorrection`, `BatchCorrection`), de supprimer une table ou d'en créer une. La règle de l'[ADR 0016](0016-correction-des-mouvements.md) (le journal `Movement` n'est jamais modifié, une correction est une ligne de plus) n'était tenue que par le code de l'API. Dans une base réelle, un compte d'application a les droits du strict nécessaire ; le projet ne le faisait pas.

## Décision

- **Un compte SQL dédié, `traceability_api`**, créé par `database/023_create_api_login.sql` (login, mot de passe lu dans `API_DB_PASSWORD`) et `database/024_create_api_user.sql` (utilisateur de base, rôle `trace_api`, droits). L'API de la pile Docker Compose se connecte avec lui et non plus avec `sa`.
- **`GRANT EXECUTE ON SCHEMA::trace`** : le compte exécute les 13 procédures stockées, et celles qui seront ajoutées au schéma, et rien d'autre. Les procédures écrivent avec les droits de leur propriétaire (chaînage de propriété) : le compte n'a aucun droit direct sur les tables.
- **`DENY UPDATE, DELETE` explicite sur les trois tables de journal.** Le refus l'emporte sur tout droit accordé plus tard, par exemple par l'appartenance à un rôle.
- **Des garde-fous dans 023** : refus d'une instance qui n'accepte que l'authentification Windows, refus d'un mot de passe de moins de 12 caractères ou qui commence par `$` (variable non remplacée).
- **Un script de contrôle, `database/025_check_permissions.sql`**, rejoué par la CI : 9 vérifications sous `EXECUTE AS USER`, dont les refus de `SELECT`, `INSERT`, `UPDATE`, `DELETE` directs et de `CREATE TABLE`.
- **En CI, un mot de passe jetable** tiré à chaque exécution, masqué par `::add-mask::` et transmis par `GITHUB_ENV` : aucun nouveau secret GitHub.
- **Les tests d'intégration** utilisent le compte limité pour l'API (`ConnectionStrings__Test`) et `sa` pour leurs accès SQL directs de préparation et de nettoyage (`ConnectionStrings__TestAdmin`, repli sur `Test` quand elle n'est pas définie : le poste local est inchangé).
- **Limite assumée** : un administrateur du serveur (`sysadmin`, dont `sa`) n'est pas restreint. La trace de ses actes est le lot 16b (audit SQL Server).

## Alternatives écartées

- **Garder `sa` pour l'API.** Écarté : un compte qui peut tout faire annule l'intérêt des procédures stockées et des journaux.
- **`GRANT EXECUTE` procédure par procédure.** Écartée, non essayée : chaque procédure ajoutée demanderait un droit de plus, et un oubli ferait échouer l'appel. Le prix du droit sur le schéma est en Conséquences.
- **Droits directs sur les tables** (`SELECT`, rôles fixes `db_datareader` et `db_datawriter`). Écartés, non essayés : le chaînage de propriété rend ces droits inutiles, et ils ouvriraient l'accès direct aux tables que les procédures encadrent.
- **Aucun `DENY`, seulement l'absence de droits sur les journaux.** Écarté : l'absence de droit tient tant que personne n'en accorde un, le refus explicite tient aussi après. Le scénario d'un droit accordé plus tard n'est pas essayé.
- **Un mot de passe stocké comme secret GitHub, ou écrit dans `ci.yml`.** Écartés, non essayés : un secret de plus à gérer et à renouveler, ou une valeur dans le dépôt. Le mot de passe jetable n'existe que le temps de l'exécution.
- **Tous les tests avec le compte limité.** Écarté : leurs préparations et nettoyages écrivent directement dans les tables, ce que le compte ne peut pas faire.
- **Mettre l'audit dans ce lot.** Écarté : la faisabilité est essayée ([verification.md](../verification.md), section 29, R11), mais l'audit a ses propres décisions (emplacement du fichier, conservation, qui le lit) : lot 16b.

## Conséquences

Positives :

- Les tables de journal ne peuvent plus être modifiées ni supprimées par l'API, même par une erreur de code : les refus (erreur 229 pour un droit d'objet, 262 pour `CREATE TABLE`) sont éprouvés en local sur trois bases, sur la base de la pile, et rejoués par la CI.
- Le compte, ses droits et ses refus sont décrits par des scripts versionnés (023 à 025), pas par des réglages faits à la main.
- Aucun secret nouveau côté GitHub, et un mot de passe masqué dans les journaux de la CI lus.

Négatives :

- **Le droit sur le schéma couvre les procédures futures** : toute nouvelle procédure du schéma `trace` est exécutable par l'API sans autre étape. Elle doit donc être relue comme du code exposé, y compris ce qu'elle écrit avec les droits de son propriétaire.
- Un administrateur n'est pas limité (`sa` modifie `Movement`, essai R11). Rien dans ce lot n'en garde la trace ; l'audit est essayé seulement pour sa faisabilité.
- Le compte n'existe que dans la pile Docker et la CI : l'instance SQL Server locale n'accepte que l'authentification Windows, 023 y est refusé (R1), les droits s'y vérifient avec un utilisateur sans login.
- `sa` reste nécessaire à `db-init` et aux tests (accès directs).
- Non prouvé : une CI qui échoue sur un droit retiré, 023 avec une variable réellement absente, `AUDIT_CHANGE_GROUP`, la protection du fichier d'audit, la cause des arrêts de `sql` au premier lancement ([verification.md](../verification.md), section 29, 29.3).

## Notes

- 2026-11-28 (lot 16a) : décisions prises pendant le lot, sur les commits `c3751bb`, `fc25413` et `501ac01`. Constat et points non prouvés : [verification.md](../verification.md), section 29.
- 2026-11-30 (lot 16b) : le corps de cet ADR ne cite pas les déclencheurs ni les tables ledger, proposés et écartés au lot 16a, et n'en donne pas les raisons (oubli). Raisons du 16a : un administrateur contourne les déclencheurs et ils compliquent le nettoyage des tests ; une table existante ne se convertit pas en ledger (recréer et recopier), les `DELETE` des tests cesseraient de fonctionner, et la documentation lue visait SQL Server 2022. Les deux options ont été essayées au lot 16b : [ADR 0021](0021-audit-sql-server.md) et [verification.md](../verification.md), section 30. La limite « un administrateur n'est pas restreint » reste vraie : l'audit en garde la trace, il ne l'empêche pas.
