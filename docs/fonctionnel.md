# Documentation fonctionnelle

Ce document décrit ce que le système doit faire, pas ce qu'il fait déjà. L'avancement est dans le [README](../README.md).

## 1. Objectif

Le système enregistre le parcours des lots de tomates, de la ferme jusqu'à l'expédition.
Il doit permettre de répondre à quatre questions pour n'importe quel lot :

- D'où vient-il ? (la ferme)
- Où est-il passé ? (les stations, dans l'ordre)
- Dans quel état est-il ? (son statut)
- Quelle quantité reste-t-il à chaque étape ? (en kg)

## 2. Périmètre

Il s'agit d'un scénario simplifié et inventé, créé pour apprendre. Il ne représente aucun système réel.

Inclus :

- Des fermes, des stations, des lots et des mouvements.
- Un parcours de lot en quatre étapes (voir section 4).
- Des règles métier appliquées par la base de données (procédures stockées).
- Une API pour enregistrer et consulter.
- Une interface web en React : lecture, écriture et correction.
- La correction des mouvements et de la fiche d'un lot par un rôle de supervision (voir section 5, règles 8 et 11).

Ce qui est hors périmètre est dans le [README](../README.md), section « Hors périmètre et pistes d'évolution » ; les pistes d'évolution sont détaillées dans [pistes.md](pistes.md).

## 3. Ce qu'on trace

| Notion | Table | À quoi ça sert |
|---|---|---|
| Ferme | `trace.Farm` | Le lieu de production. Un lot vient toujours d'une ferme. |
| Lot | `trace.Batch` | Une quantité de tomates récoltées ensemble. C'est l'objet qu'on suit. |
| Station | `trace.Station` | Un lieu de traitement, identifié par un code (par exemple `SITE-01`). |
| Fonction d'une station | `trace.StationCapability` | La liste de ce qu'une station a le droit de faire (réception, tri, emballage, expédition). Une station peut avoir plusieurs fonctions. |
| Mouvement | `trace.Movement` | Une ligne de journal : « tel lot est passé par telle station, à telle heure, avec telle quantité, saisi par tel utilisateur ». |
| Correction d'un mouvement | `trace.MovementCorrection` | Une ligne qui remplace les valeurs d'un mouvement ou l'annule, avec son motif et son auteur. Le mouvement d'origine reste tel qu'il a été saisi. |
| Correction de la fiche d'un lot | `trace.BatchCorrection` | Une ligne qui garde l'ancienne et la nouvelle valeur du code, de la ferme, de la variété et du jour de récolte d'un lot, avec son motif et son auteur. Le lot porte toujours les valeurs actuelles. |

Le lot garde son état actuel (statut et dernière quantité connue). Le mouvement garde l'historique : on le lit pour reconstituer tout le parcours. Les corrections gardent ce qui a été changé après coup.

## 4. Cycle de vie d'un lot

Un lot passe par quatre statuts, dans cet ordre :

`RECEIVED` → `SORTED` → `PACKED` → `SHIPPED`

Chaque étape correspond à un type de mouvement :

| Statut du lot | Type de mouvement |
|---|---|
| `RECEIVED` | `RECEPTION` |
| `SORTED` | `SORTING` |
| `PACKED` | `PACKING` |
| `SHIPPED` | `SHIPMENT` |

À chaque étape, on ajoute un mouvement. Le statut du lot passe à l'étape suivante.

Une station n'accepte un type de mouvement que si cette fonction figure dans `trace.StationCapability`. Une même station peut avoir une fonction (emballage seul) ou plusieurs (réception et tri sur le même site).

## 5. Règles métier

Ces règles seront appliquées dans la base de données (procédures stockées et contraintes), pas seulement dans l'API.

1. **Ordre des statuts** : un lot ne saute pas d'étape. Il ne peut pas passer de `RECEIVED` à `PACKED`.
2. **Quantité** : elle est toujours supérieure à 0 et ne peut pas augmenter d'une étape à l'autre. Elle peut baisser (le tri écarte des tomates), jamais monter. La même règle vaut pour une quantité corrigée : elle reste entre celle de l'étape précédente et celle de l'étape suivante (règle 8).
3. **Journal** : un mouvement n'est jamais modifié ni supprimé. Pour corriger, on ajoute une ligne de correction à part (règle 8 pour un mouvement, règle 11 pour la fiche d'un lot) ; le mouvement d'origine reste dans le journal.
4. **Fin de parcours** : un lot `SHIPPED` n'a plus de nouveau mouvement, mais il reste consultable avec tout son parcours. Aucun lot n'est supprimé, pour pouvoir y revenir en cas de réclamation.
5. **Unicité** : le code d'un lot, d'une ferme et d'une station est unique. Un code de lot remplacé par une correction reste réservé à ce lot : aucun autre lot ne peut le prendre (règle 11).
6. **Fonction de la station** : un mouvement n'est accepté que si la station a la fonction correspondante. Cette règle est garantie par la base elle-même (clé étrangère).
7. **Auteur** : chaque mouvement enregistre qui l'a saisi, l'identifiant du compte et son nom d'utilisateur, pris dans le jeton de connexion et jamais dans la demande. Le nom est celui du moment de la saisie. Les mouvements d'avant cette règle n'ont pas d'auteur connu : ils portent un auteur de remplacement, que l'interface affiche « Données initiales ». Le nom n'est montré qu'à certains rôles (règle 9).
8. **Corrections** : seul un utilisateur qui a le rôle `supervisor` peut corriger un mouvement. Il peut **remplacer** ses valeurs (station, quantité, heure ; le type du mouvement ne change pas) ou **l'annuler** (le mouvement n'a pas eu lieu). Un motif est obligatoire : erreur de saisie, erreur de mesure ou autre ; le commentaire (500 caractères au plus) est obligatoire pour « autre ». La valeur valable d'un mouvement est celle de sa dernière correction.
   - La quantité corrigée reste entre celle de l'étape valable précédente et celle de l'étape valable suivante ; l'égalité est acceptée. La réception peut donc être augmentée, tant qu'elle n'est pas inférieure à l'étape suivante ; la dernière étape n'a pas de limite basse, sauf d'être supérieure à 0.
   - La station doit avoir la fonction du mouvement. Des valeurs identiques aux valeurs actuelles sont refusées.
   - L'heure corrigée suit la règle 12.
   - Seul le dernier mouvement valable peut être annulé, jamais la réception (un lot a toujours sa réception). Un mouvement annulé ne peut plus être corrigé ni annulé.
   - Le statut et la quantité du lot suivent les valeurs valables : annuler l'expédition d'un lot `SHIPPED` le ramène à `PACKED` (c'est le seul cas où un lot expédié bouge, la règle 4 vaut pour l'ajout de mouvements).
   - Chaque correction enregistre son auteur (comme la règle 7) et sa date. Tous les rôles qui lisent voient l'historique des corrections ; le nom de leur auteur n'est montré qu'à `auditor` et `supervisor` (règle 9).
9. **Rôles** : `reader` lit ; `writer` lit et saisit des mouvements ; `supervisor` lit et corrige (mouvements et fiche d'un lot), et ne saisit pas de mouvement ; `auditor` lit seulement. Les noms des auteurs (des mouvements et des corrections) ne sont montrés qu'à `auditor` et `supervisor` : pour `reader` et `writer`, ils sont absents de la réponse de l'API et l'interface n'affiche pas les colonnes d'auteur. Avant le lot 12b, tous les rôles qui lisent voyaient ces noms ; c'est un changement ([ADR 0017](adr/0017-correction-de-la-fiche-du-lot.md)). L'identifiant d'un auteur n'est jamais renvoyé.
10. **Destinataire d'un lot expédié** : quand une correction (d'un mouvement ou de la fiche) est faite sur un lot qui était expédié, l'interface web affiche un message en français à copier, que le `supervisor` transmet lui-même. Le système n'envoie rien, et ne garde aucune trace de la transmission. Un appel direct à l'API ne donne pas ce message.
11. **Correction de la fiche d'un lot** : seul un utilisateur qui a le rôle `supervisor` peut corriger la fiche d'un lot : son code, sa ferme, sa variété et son jour de récolte. Les quatre valeurs sont toujours données ; au moins une doit changer, un changement de casse seul comptant comme un changement. Un motif est obligatoire : erreur de saisie ou autre (« erreur de mesure » est refusée, elle parle d'une quantité) ; le commentaire (500 caractères au plus) est obligatoire pour « autre ».
   - Le statut et la quantité du lot ne changent jamais. Un lot expédié peut être corrigé.
   - Le jour de récolte n'est pas après le jour de la réception (le même jour est accepté). La règle vaut aussi à la création du lot et quand on déplace la réception par une correction de mouvement.
   - Le nouveau code n'est ni le code actuel d'un autre lot, ni un ancien code d'un autre lot. Un lot peut reprendre un code qu'il a eu.
   - L'ancien code reste réservé, pour qu'une étiquette imprimée avec lui mène toujours au bon lot. Lire un lot par son ancien code donne le lot, sous son code actuel. Écrire avec l'ancien code (ajouter, remplacer ou annuler un mouvement, corriger la fiche) est refusé, et le message donne le code actuel.
   - Chaque correction enregistre son auteur et sa date. Tous les rôles qui lisent voient l'historique des corrections de la fiche.
12. **Heure des mouvements** : une heure ne peut pas dépasser de plus de 5 minutes l'horloge de SQL Server, lue au moment du contrôle (erreur 50310). Elle doit aussi être strictement après celle de l'étape valable précédente et, pour une correction, strictement avant celle de l'étape valable suivante (erreur 50311) ; une heure égale est refusée. Les étapes valables sont les mouvements non annulés, avec leur dernière correction, dans l'ordre d'enregistrement.
   - Le futur est contrôlé avant l'ordre. Sur un lot `SHIPPED`, le refus d'un nouveau mouvement (règle 4) passe avant les deux.
   - Le futur est contrôlé à la création du lot (heure de réception), à l'ajout d'un mouvement et au remplacement ; l'ordre, à l'ajout et au remplacement. Un remplacement ne contrôle l'heure que si elle change : un vieux désordre n'empêche pas de corriger la station ou la quantité. L'annulation ne contrôle rien.
   - Une heure passée est acceptée (saisie tardive) : l'heure dit quand le mouvement a eu lieu, pas quand il a été saisi.
   - Les heures sont en UTC. Les 5 minutes sont un choix de conception, pas une exigence du métier.
   - Les mouvements d'avant cette règle ne sont ni corrigés ni signalés par l'API.

## 6. Exemple de bout en bout

Données inventées.

Stations et leurs fonctions :

| Station | Fonctions |
|---|---|
| `SITE-01` | `RECEPTION`, `SORTING` |
| `PCK-01` | `PACKING` |
| `SHP-01` | `SHIPMENT` |

Ferme `F01` « Ferme Nord », région Souss-Massa. Lot `LOT-2026-0001`, variété cerise, récolté le 2026-10-14, 500.00 kg.

| # | Heure (UTC) | Mouvement | Station | Quantité | Statut du lot après |
|---|---|---|---|---|---|
| 1 | 2026-10-14 06:30 | `RECEPTION` | `SITE-01` | 500.00 kg | `RECEIVED` |
| 2 | 2026-10-14 09:15 | `SORTING` | `SITE-01` | 470.00 kg | `SORTED` |
| 3 | 2026-10-14 13:40 | `PACKING` | `PCK-01` | 465.00 kg | `PACKED` |
| 4 | 2026-10-14 17:05 | `SHIPMENT` | `SHP-01` | 465.00 kg | `SHIPPED` |

Quatre demandes qui seraient refusées :

- Un `SHIPMENT` juste après le `RECEPTION` : une étape est sautée (règle 1).
- Un `SORTING` à 520.00 kg alors que le lot en a 500.00 : la quantité augmente (règle 2).
- Un `PACKING` à la station `SITE-01` : cette station n'a pas la fonction `PACKING` (règle 6).
- Un `SORTING` à 06:30, la même heure que le `RECEPTION` : l'heure n'est pas après celle de l'étape précédente (règle 12).

## 7. Ce que l'API fera

- Créer et lister les fermes et les stations.
- Déclarer les fonctions d'une station.
- Consulter une station avec ses fonctions.
- Enregistrer la réception d'un lot (création du lot et de son premier mouvement).
- Enregistrer le mouvement suivant d'un lot.
- Consulter un lot avec tout son parcours, dans l'ordre, chaque mouvement avec le nom de son auteur (pour `auditor` et `supervisor` seulement), ses valeurs valables et, s'il a été corrigé, ses valeurs d'origine ; l'historique des corrections des mouvements et celui des corrections de la fiche sont dans la même réponse. Un ancien code d'un lot corrigé trouve le lot.
- Remplacer les valeurs d'un mouvement ou l'annuler (rôle `supervisor`).
- Corriger la fiche d'un lot : code, ferme, variété, jour de récolte (rôle `supervisor`).
- Lister les lots par statut ou par ferme.

## 8. Choix retenus

Validés le 2026-10-18.

- À la création, un lot reçoit directement son premier mouvement `RECEPTION` et son statut `RECEIVED`.
- Dans un mouvement, la quantité est celle constatée à cette étape. Dans le lot, c'est la dernière quantité connue.
- Une station peut avoir une ou plusieurs fonctions, listées dans `trace.StationCapability`.

Validés pour le lot 12a (correction des mouvements), voir [ADR 0016](adr/0016-correction-des-mouvements.md) :

- Une correction est une ligne à part, jamais une modification du journal ; on remplace ou on annule, on ne supprime pas.
- Les corrections sont faites par un rôle `supervisor`, qui ne saisit pas de mouvement.
- Le message pour le destinataire d'un lot expédié est affiché par l'interface web seulement, copié et transmis à la main.

Validés pour le lot 12b (correction de la fiche), voir [ADR 0017](adr/0017-correction-de-la-fiche-du-lot.md) :

- La fiche se corrige par une ligne de plus, jamais en effaçant l'ancienne valeur.
- Un ancien code reste réservé au lot qui l'a eu : on le lit, on n'écrit pas avec.
- Les noms des auteurs ne sont montrés qu'à `auditor` et `supervisor`, un nouveau rôle de lecture.

Validés pour le lot 12c (heure des mouvements), voir [ADR 0018](adr/0018-heure-des-mouvements.md) :

- Une heure plus de 5 minutes dans le futur, ou pas après l'étape précédente, est refusée par la base elle-même (procédures stockées), pas seulement par l'API.
- Une heure passée reste acceptée (saisie tardive).
- Un remplacement ne contrôle l'heure que si elle change.
- Les anciennes données ne sont pas touchées.

## 9. Limites et évolutions possibles

### Retours de marchandise

Le système ne gère pas les retours de marchandise. `SHIPPED` reste la fin du parcours.

Ce choix est volontaire : nous ne connaissons pas assez le métier ni la façon dont ces cas sont traités dans la réalité (que devient un lot retourné, qui décide, comment la quantité est comptée). Plutôt que d'inventer des règles, nous préférons ne pas les modéliser.

Ce qu'on sait déjà :

- **Retour total** : techniquement simple. Il faudrait un statut `RETURNED` et un type de mouvement `RETURN`, sans nouvelle table. Les règles qui suivent le retour restent à connaître.
- **Retour partiel** : le modèle actuel ne peut pas le représenter. Un lot n'a qu'un statut et qu'une quantité, donc on ne peut pas dire qu'une partie est expédiée et l'autre retournée. Il faudrait pouvoir scinder un lot, ce qui est aussi hors périmètre.

Un lot expédié reste consultable avec tout son parcours (règle 4), ce qui permet de le retrouver en cas de réclamation.

### Corrections

Depuis le lot 12a, une faute de saisie sur un mouvement se corrige (règle 8), et depuis le lot 12b la fiche d'un lot aussi (règle 11). Ce qui reste hors périmètre :

- **L'heure des mouvements** : contrôlée depuis le lot 12c (règle 12) ; ce qui reste ouvert est dans la section ci-dessous.
- **Le destinataire** : seule l'interface web prévient, par un message à copier ; un appel direct à l'API ne donne rien, aucun courriel n'est envoyé, et rien n'enregistre qu'un message a été transmis, ni l'état du lot au moment de la correction.
- **La visibilité du nom de l'auteur** : tranchée au lot 12b (règle 9). Ce qui reste ouvert : la confirmer avec les responsables des données si les utilisateurs sont réels.
- **Un espace au début ou à la fin de la variété** est enregistré tel quel (observé à l'essai du lot 12b, [verification.md](verification.md), section 23).
- **Corriger un mouvement qui n'est pas le dernier** : on peut remplacer ses valeurs, pas l'annuler.

### Heure des mouvements

Depuis le lot 12c, l'heure est contrôlée (règle 12). Ce qui reste ouvert :

- **Les 5 minutes** : c'est un choix de conception. À l'essai, +4 minutes sont acceptées et +6 refusées en SQL, +2 acceptées et +10 refusées par l'API ; la limite exacte n'a pas été essayée. Le métier réel dira si 5 minutes conviennent.
- **Les anciennes données** : si des mouvements d'avant le lot 12c sont dans le désordre, rien ne les corrige ni ne les signale. `database/021_find_unordered_movements.sql` les compte et les liste en lecture seule ; lancé sur `TraceabilityDev`, il n'a trouvé aucun mouvement hors ordre (3 min 12 s pour 3 250 000 mouvements).
- **Deux appels simultanés** sur le même lot, et **un ordinateur dont l'horloge est en avance** de plus de 5 minutes sur SQL Server : non essayés (voir [verification.md](verification.md), section 24.3).
- **La saisie tardive** : l'heure ne permet pas de savoir quand un mouvement a été saisi.
