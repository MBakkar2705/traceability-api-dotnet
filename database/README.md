# Scripts SQL

Ce dossier contient les scripts T-SQL du projet, numérotés dans l'ordre où ils ont été écrits. Ce catalogue dit ce que fait chacun et sur quelle base on peut le lancer. Pour savoir **dans quel ordre** les lancer, voir [Démarrage, section 2.3](../docs/demarrage.md#23-construire-une-base-dans-ssms). La pile Docker Compose lance elle-même ceux dont elle a besoin (`docker/db-init.sh`). Les trois bases (`TraceabilityDev`, `TraceabilityTest`, `TraceabilityAcceptance`) sont décrites dans [Démarrage, section 2.2](../docs/demarrage.md#22-les-trois-bases).

## Lire les tableaux

- **Base** : « au choix » veut dire que le script agit sur la base nommée par la ligne `:setvar DbName ...` en haut du fichier (la changer sans enregistrer le changement). Un nom fixe veut dire que le script refuse de tourner sur une autre base et ne fait rien.
- **SQLCMD** : « oui » veut dire que le script utilise des variables (`:setvar`) : il se lance en mode SQLCMD dans SSMS (menu Requête > Mode SQLCMD) ou avec `sqlcmd`.
- **Rejouable** : « oui » veut dire qu'on peut le relancer sans dommage.

## 1. Créer une base

| Script | Rôle | Base | SQLCMD | Rejouable |
|---|---|---|---|---|
| `001_create_database.sql` | Crée la base. | au choix | oui | oui |
| `002_create_schema_and_tables.sql` | Crée le schéma `trace` et ses 7 tables. | au choix | oui | non : il échoue si le schéma existe déjà |
| `004_create_reference_procedures.sql` | Crée les 3 procédures des données de référence (fermes, stations). | au choix | oui | oui |
| `005_create_batch_procedures.sql` | Crée les 7 procédures des lots (création, mouvements, corrections, lecture, liste). | au choix | oui | oui |
| `011_create_list_procedures.sql` | Crée les 3 procédures de lecture des références (`ListFarms`, `ListStations`, `GetStation`). | au choix | oui | oui |
| `017_optimize_list_batches.sql` | Crée l'index `IX_Batch_FarmId` et remplace `ListBatches` par sa version optimisée ([ADR 0008](../docs/adr/0008-listbatches-page-avant-jointure-total-recompile.md)). | au choix | oui | oui |

Contrat des 13 procédures : [procedures.md](../docs/procedures.md).

## 2. Remplir une base

| Script | Rôle | Base | SQLCMD | Rejouable |
|---|---|---|---|---|
| `022_demo_data.sql` | Charge le jeu de démonstration : 2 fermes, 4 stations, 20 lots et un exemple de chaque sorte de correction, en appelant les procédures. | au choix | oui | non : il ne fait rien si une ferme existe déjà |
| `007_generate_volume_data.sql` | Génère des données inventées en grand nombre (jusqu'à 1 000 000 de lots) pour mesurer les recherches. | `TraceabilityDev` | non | reprenable : il continue où il s'est arrêté, et refuse une base qui n'est ni vide ni au début de ce jeu |
| `008_check_volume_data.sql` | Contrôle les données de 007, en lecture seule. | `TraceabilityDev` | non | oui |
| `901_trial_data_lot12a.sql` | Crée le petit jeu d'essai du lot 12a (1 ferme, 3 stations, 2 lots) pour essayer l'interface à la main. | `TraceabilityTest` | non | une fois par préfixe de codes |
| `902_trial_data_lot12b.sql` | Crée le petit jeu d'essai du lot 12b (2 fermes, 3 stations, 2 lots). | `TraceabilityTest` | non | une fois par préfixe de codes |

## 3. Contrôler

| Script | Rôle | Base | SQLCMD | Rejouable |
|---|---|---|---|---|
| `003_check_schema.sql` | Inspecte le schéma créé par 002, puis tente des écritures interdites que la base doit refuser (tout est annulé à la fin). | au choix | oui | oui, sauf après 006, qui laisse des lignes en base |
| `006_check_procedures.sql` | Teste les 10 procédures de 004 et 005. | `TraceabilityTest` | non | oui : il efface d'abord ses propres lignes (codes `ZZ-`) et laisse les nouvelles |
| `012_check_list_procedures.sql` | Teste les 3 procédures de 011. | `TraceabilityTest` | non | oui : il efface d'abord ses propres lignes (codes `ZY-`) et laisse les nouvelles |
| `025_check_permissions.sql` | Essaie 9 actes avec le compte de l'API : 2 doivent être acceptés, 7 refusés. | au choix | oui | oui : rien ne reste en base |
| `028_check_audit.sql` | Joue 11 actes que l'audit doit enregistrer, puis les cherche dans les fichiers d'audit. | au choix | oui | oui : rien ne reste en base ; avec `RemoveAudit` à `YES`, il supprime ensuite l'audit créé par 026 |

Les résultats observés de ces contrôles sont dans [verification.md](../docs/verification.md).

## 4. Faire évoluer une base déjà créée

Une base neuve n'en a pas besoin : 002 crée déjà ces colonnes et ces tables.

| Script | Rôle | Base | SQLCMD | Rejouable |
|---|---|---|---|---|
| `018_add_movement_author.sql` | Ajoute l'auteur de chaque mouvement (lot 11). Par défaut c'est un essai à blanc : tout est annulé à la fin ; pour garder le changement, mettre `@keep` à `YES` (sans enregistrer). | `TraceabilityDev` ou `TraceabilityTest` | oui | oui |
| `019_add_movement_correction.sql` | Ajoute la table des corrections de mouvements (lot 12a). Ensuite, rejouer 005 puis 017. | `TraceabilityDev` ou `TraceabilityTest` | oui | oui |
| `020_add_batch_correction.sql` | Ajoute la table des corrections de fiche de lot (lot 12b). Ensuite, rejouer 005 puis 017. | `TraceabilityDev` ou `TraceabilityTest` | oui | oui |
| `021_find_unordered_movements.sql` | Compte et liste les mouvements dont l'heure est désordonnée ou dans le futur (lot 12c). Lecture seule : il ne corrige rien ([ADR 0018](../docs/adr/0018-heure-des-mouvements.md)). | au choix | oui | oui |

## 5. Compte limité et audit

| Script | Rôle | Base | SQLCMD | Rejouable |
|---|---|---|---|---|
| `023_create_api_login.sql` | Crée le compte SQL de l'API, `traceability_api`. Le mot de passe est lu dans la variable d'environnement `API_DB_PASSWORD`, jamais écrit dans le script. | l'instance, pas une base | `sqlcmd` | oui : si le compte existe, rien ne change |
| `024_create_api_user.sql` | Donne à l'API ses droits : le rôle `trace_api` (exécuter les procédures du schéma `trace`, rien d'autre), un refus explicite de `UPDATE` et `DELETE` sur les 3 tables du journal, et l'utilisateur `traceability_api`. | au choix | oui | oui |
| `026_create_audit.sql` | Crée l'audit SQL Server du projet : les écritures sur le journal, les changements d'utilisateurs, de droits et de structure ([ADR 0021](../docs/adr/0021-audit-sql-server.md)). | au choix | oui | oui |
| `027_read_audit.sql` | Lit les fichiers d'audit et montre les dernières lignes (100 par défaut). Lecture seule. | les fichiers d'audit | oui | oui |

## 6. Mesurer les recherches (lots 2b et 5)

Tous ces scripts tournent sur `TraceabilityDev` seulement, sans mode SQLCMD. Les mesures s'appuient sur le jeu complet de 1 000 000 de lots (007 puis 008). Les hypothèses, les mesures et les décisions sont dans [mesures.md](../docs/mesures.md).

| Script | Rôle | Rejouable |
|---|---|---|
| `009_measure_searches.sql` | Mesure `GetBatch` et `ListBatches`, avant et après chaque index. Lecture seule. | oui |
| `010_create_indexes.sql` | Crée les index supplémentaires du lot 2b, un par un. | oui : un index n'est créé que s'il n'existe pas |
| `013_measure_lot5.sql` | Mesure le total et la dernière page de `ListBatches`. Lecture seule. À lancer bloc par bloc, pas en entier. | oui |
| `014_measure_lot5_trials.sql` | Essais G1 et G2 sur la dernière page de `ListBatches`. Lecture seule. | oui |
| `015_measure_lot5_t2.sql` | Essai T2 : le total de `ListBatches`, avant et après un index d'essai. Lecture seule. | oui |
| `016_measure_lot5_costs.sql` | Coûts du changement du lot 5. L'essai W1 écrit (500 appels de `CreateBatch`, cinq fois) mais annule tout ; seuls les compteurs d'identité avancent. Les autres essais sont en lecture seule. | oui |

## 7. Repartir de zéro

| Script | Rôle | Base | SQLCMD |
|---|---|---|---|
| `900_reset_dev_database.sql` | **Supprime la base** et toutes ses données, sans sauvegarde. Il ne fait rien tant que `@confirm` n'est pas mis à `YES` (sans enregistrer ce changement). | `TraceabilityDev`, `TraceabilityTest` ou `TraceabilityAcceptance` seulement | oui |
