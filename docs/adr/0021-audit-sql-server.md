# ADR 0021 : audit SQL Server : enregistrer les actes de l'administrateur du serveur (fichier d'audit, lecture par script)

Statut : **Accepté** (2026-11-30)

## Contexte

Le lot 16a limite le compte de l'API : `GRANT EXECUTE` sur le schéma `trace`, `DENY UPDATE, DELETE` sur les trois journaux ([ADR 0020](0020-compte-limite-pour-l-api.md)). Un administrateur du serveur (`sysadmin`, dont `sa`) n'est pas soumis à ces vérifications : ses `UPDATE` sur les journaux sont acceptés. Pour un projet dont la valeur est l'intégrité de ses journaux, la question est de savoir ce qui reste de ses actes. La fonction standard de SQL Server pour cela est *SQL Server Audit* : l'audit n'empêche rien, il enregistre.

## Décision

- **Un audit de serveur, `TraceabilityAudit`, écrit dans un fichier** (`/var/opt/mssql/log/`, fichiers de 10 Mo, nombre de fichiers non plafonné, `ON_FAILURE = CONTINUE` : un fichier qui ne s'écrit pas n'arrête pas la base). Les scripts sont versionnés : `database/026_create_audit.sql` (création, rejouable : ce qui existe est gardé), `027_read_audit.sql` (lecture avec `sys.fn_get_audit_file`), `028_check_audit.sql` (contrôle).
- **Le périmètre audité.** Spécification de base : `INSERT`, `UPDATE` et `DELETE` sur `Movement`, `MovementCorrection` et `BatchCorrection` (pour tous les comptes, `public`), et les changements d'utilisateurs, de droits, de rôles et d'objets de la base. Spécification de serveur : changements d'audit (`AUDIT_CHANGE_GROUP`), de rôles de serveur et de droits de serveur. Le premier geste d'un administrateur qui veut toucher à un journal est de lever la protection : l'audit enregistre aussi cette étape.
- **Rien n'est filtré.** Les écritures de l'API par les procédures (`INSERT` au nom de `traceability_api`) sont gardées avec les autres : l'auditeur voit tout le flux.
- **Tout est conservé, sans effacement automatique.** La durée de conservation est une décision de l'organisation, appliquée en archivant les fichiers vers un autre système.
- **Dans la pile Docker Compose**, `db-init` crée l'audit en dernier, après les données de démonstration : chaque ligne lue vient d'un acte réel, pas de la préparation de la démonstration. Le fichier est dans le conteneur `sql` : `docker compose down` l'efface avec la base, comme décidé au lot 14.
- **La lecture** se fait avec `027`. Dans la démonstration, `sa` lit l'audit qui le surveille. En production, le fichier est écrit vers une destination que l'administrateur de la base ne gère pas (un autre serveur, un système de collecte), et la lecture est confiée à un compte d'auditeur doté d'un droit de lecture dédié.
- **La CI rejoue le contrôle** : `026` puis `028` sur `TraceabilityTest`. `028` joue 11 actes (actes de `sa` sur les journaux, utilisateur de test, `GRANT` et `REVOKE`, table sonde, `UPDATE` et `DELETE` refusés au compte de l'API), lit le fichier, cherche chaque acte par le texte de son instruction et échoue si l'un manque. En CI, il supprime l'audit à la fin pour que `dotnet test` ne le remplisse pas.

## Alternatives écartées

- **Un périmètre réduit aux actes directs sur les trois journaux.** Écarté : il ne verrait pas la levée du `DENY` ni le changement de structure, qui précèdent l'acte.
- **Déclencheurs sur les journaux.** Écartés au lot 16a sur raisonnement (un administrateur les contourne, ils compliquent le nettoyage des tests), puis essayés au lot 16b : un déclencheur bloque l'`UPDATE` (erreur 3609, y compris sous `sa`) tant qu'il est actif ; `sa` le désactive (`DISABLE TRIGGER`), fait son `UPDATE` et le réactive. L'audit enregistre la désactivation et la réactivation, pas l'`UPDATE` entre les deux dans l'essai (la spécification de la base d'essai ne couvrait que la structure).
- **Tables ledger en ajout seul (`APPEND_ONLY`).** Écartées au lot 16a (une table existante ne se convertit pas : il faut recréer les tables et recopier les données, les `DELETE` des tests cesseraient de fonctionner, et la documentation lue visait SQL Server 2022), puis essayées au lot 16b sur l'image `2025-CU10` : `sa` ne peut ni modifier ni supprimer une ligne (erreur 37359), mais son `DROP DATABASE` réussit. Les lignes sont protégées, pas la base entière. La conversion d'une table existante n'est pas essayée.
- **Fichier dans un volume Docker dédié, ou dans un dossier du PC.** Écartés : le volume reste sur la même machine et contredit la remise à zéro du lot 14 ; le dossier du PC dépend de Windows et de Docker Desktop. Ni l'un ni l'autre ne met le fichier hors de portée de l'administrateur de la base : cela relève de la destination en production.
- **Plafonner le nombre de fichiers.** Écarté : des lignes disparaîtraient sans décision.
- **Filtrer les écritures de l'API.** Écarté : un audit se lit pour ce qu'il montre ; les écritures de l'API sont celles qu'un auditeur rapproche du journal.
- **Pas de rejeu en CI.** Écarté, par cohérence avec `025` : sans lui, l'audit pourrait se casser sans que personne le voie.

## Conséquences

Positives :

- Les actes de `sa` sur les journaux (même sans ligne modifiée), les changements d'utilisateurs, de droits, de rôles, de structure, et les gestes de serveur essayés (`VIEW SERVER STATE`, rôle `processadmin`) laissent une ligne avec le texte de l'instruction ([verification.md](../verification.md), section 30).
- Les refus d'`UPDATE` et de `DELETE` faits au compte de l'API sont enregistrés (`succeeded` à 0).
- Les gestes qui réduisent ou arrêtent la surveillance (arrêt, modification, suppression de la spécification de base ; arrêt de celle du serveur) laissent une ligne avec leur texte, et les fichiers déjà écrits restent lisibles après la suppression de l'audit.
- L'audit se crée tout seul avec la pile, se rejoue sans effet, et son contrôle est rejoué par la CI.

À gérer en production (décisions d'organisation, avec leurs solutions connues) :

- **Destination du fichier** : écrire hors de portée de l'administrateur de la base, avec une durée de conservation fixée par l'organisation. Dans la démonstration, le fichier est dans le conteneur et disparaît au `down`.
- **Lecture** : un compte d'auditeur distinct, avec un droit de lecture dédié (non essayé).
- **Volume** : une ligne par écriture dans un journal, au nom de l'API : il suit celui des journaux et se dimensionne avec la conservation.
- **Fin de la trace** : la suppression de la spécification de serveur et celle de l'audit ne laissent que des lignes `AUDIT SESSION CHANGED`, sans texte. Un système de collecte hors de portée garde les lignes reçues et voit le flux s'arrêter.
- **Lectures** : un refus de `SELECT` n'est pas enregistré, la spécification ne couvrant que `INSERT`, `UPDATE` et `DELETE`.

Non prouvé : la suppression du fichier directement dans le système du conteneur (l'audit de SQL Server ne la voit pas), le droit de lecture dédié, l'envoi du fichier hors du serveur, le chemin d'une instance Windows, les groupes de structure sur un autre schéma que `trace`, et le comportement de la CI avant son premier passage. Détail : [verification.md](../verification.md), section 30.3.

## Notes

- 2026-11-30 (lot 16b) : décisions prises pendant le lot, sur les commits `49e2c1f`, `7c83577` et `f2904da`. Constat et points non prouvés : [verification.md](../verification.md), section 30.
